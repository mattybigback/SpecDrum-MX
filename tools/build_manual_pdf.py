"""Make the user manuals as PDFs, from docs/<target>/MANUAL.md.

    python tools/build_manual_pdf.py                    # both: build/<target>/Manual.pdf
    python tools/build_manual_pdf.py --target cpc       # only AmDrum MX's
    python tools/build_manual_pdf.py --target cpc --output FILE

The PDF has a contents page with page numbers, bookmarks for every heading,
working cross-references and numbered pages. tools/build_dist.py puts each in
its program's folder in dist/.

The Markdown is turned into Typst markup and compiled by the typst package
(requirements.txt), so the same PDF comes out on Windows and Linux with no
browser or TeX. Anything in the Markdown that this script can't typeset stops
it, so nothing is left out of the PDF without saying so.

The diagrams' labels are SVG text, which needs one of DIAGRAM_FONTS installed.
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

try:
    import typst
    from markdown_it import MarkdownIt
    from markdown_it.token import Token
except ImportError as error:
    sys.exit(f"{error.name} is missing: python -m pip install -r requirements.txt")

import build
import build_common

MANUALS = {target: build_common.ROOT / "docs" / target / "MANUAL.md" for target in build.TARGETS}
PDF_NAME = "Manual.pdf"
DIAGRAM_FONTS = ("Arial", "Helvetica", "Liberation Sans")  # as the SVGs name them
SCREENSHOT_WIDTH = "10cm"

PREAMBLE = """\
#set document(title: TITLE, date: none)
#set page(paper: "a4", margin: (x: 20mm, y: 22mm),
  footer: context align(center, counter(page).display()))
#set text(font: "Libertinus Serif", size: 11pt, lang: "en")
#set par(justify: false)
#show heading: set block(above: 1.4em, below: 0.8em)
#show heading.where(level: 1): set text(size: 17pt)
#show link: set text(fill: rgb("#1a4f8b"))
#show raw: set text(size: 1.1em)
#set table(stroke: 0.5pt + luma(160), inset: 6pt)
#show table.cell.where(y: 0): set text(weight: "bold")
#set image(scaling: "pixelated")

#align(center, text(size: 24pt, weight: "bold", TITLE))
#v(6mm)
#show outline.entry.where(level: 1): set block(above: 0.9em)
#outline(title: [Contents], depth: 2, indent: 1.2em)
#pagebreak()
"""


class ManualError(Exception):
    """Something in the manual that can't go in the PDF."""


def quoted(text: str) -> str:
    """A Typst string: the manual's text goes in as strings, never as markup."""
    escaped = text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    return f'"{escaped}"'


def anchor(heading: str) -> str:
    """The anchor GitHub gives a heading, which the manual's links use."""
    return re.sub(r"[^\w\- ]", "", heading.lower()).replace(" ", "-")


def plain_text(inline: Token) -> str:
    return "".join(child.content for child in inline.children
                   if child.type in ("text", "code_inline", "image"))


class Converter:
    """Typst markup from the manual's Markdown tokens."""

    def __init__(self) -> None:
        self.anchors: dict[str, int] = {}

    def label(self, heading: str) -> str:
        slug = anchor(heading)
        repeat = self.anchors.get(slug, 0)
        self.anchors[slug] = repeat + 1
        return f"{slug}-{repeat}" if repeat else slug

    def image(self, token: Token) -> str:
        source = token.attrs["src"]
        # screenshots share one size; diagrams fill the line
        width = SCREENSHOT_WIDTH if source.endswith(".png") else "100%"
        return (f"#align(center, image({quoted(source)}, width: {width}, "
                f"alt: {quoted(token.content)}))")

    def inline(self, token: Token) -> str:
        output: list[str] = []
        links: list[bool] = []          # for each open link: whether it is one in the PDF
        for child in token.children:
            if child.type == "text":
                if child.content:
                    output.append(f"#{quoted(child.content)}")
            elif child.type == "code_inline":
                output.append(f"#raw({quoted(child.content)})")
            elif child.type == "softbreak":
                output.append('#" "')
            elif child.type == "hardbreak":
                output.append("#linebreak()")
            elif child.type == "strong_open":
                output.append("#strong[")
            elif child.type == "em_open":
                output.append("#emph[")
            elif child.type in ("strong_close", "em_close"):
                output.append("]")
            elif child.type == "link_open":
                target = child.attrs["href"]
                if target.startswith("#"):
                    output.append(f"#link(label({quoted(target[1:])}))[")
                elif "://" in target or target.startswith("mailto:"):
                    output.append(f"#link({quoted(target)})[")
                links.append(target.startswith(("#", "mailto:")) or "://" in target)
            elif child.type == "link_close":
                # a link to a file in the checkout is only its text
                if links.pop():
                    output.append("]")
            elif child.type == "image":
                output.append(self.image(child))
            else:
                raise ManualError(f"can't typeset {child.type} in: {token.content}")
        return "".join(output)

    def table(self, tokens: list[Token]) -> str:
        header: list[str] = []
        cells: list[str] = []
        alignments: list[str] = []
        widest: list[int] = []
        column = 0
        in_header = False
        for position, token in enumerate(tokens):
            if token.type in ("thead_open", "thead_close"):
                in_header = token.type == "thead_open"
            elif token.type == "tr_open":
                column = 0
            elif token.type in ("th_open", "td_open"):
                content = tokens[position + 1]
                if in_header:
                    style = token.attrs.get("style", "")
                    alignments.append("right" if "right" in style
                                      else "center" if "center" in style else "left")
                    widest.append(0)
                    header.append(f"[{self.inline(content)}]")
                else:
                    widest[column] = max(widest[column], len(plain_text(content)))
                    cells.append(f"[{self.inline(content)}]")
                column += 1
        # columns of prose share the width left by the short ones
        columns = ["1fr" if width > 30 else "auto" for width in widest]
        if "1fr" not in columns:
            columns[-1] = "1fr"
        return (f"#table(columns: ({', '.join(columns)},), "
                f"align: ({', '.join(alignments)},),\n"
                f"  table.header({', '.join(header)}),\n  "
                + ",\n  ".join(cells) + ",\n)\n")

    def blocks(self, tokens: list[Token]) -> str:
        output: list[str] = []
        position = 0
        lists: list[str] = []
        while position < len(tokens):
            token = tokens[position]
            if token.type == "heading_open":
                content = tokens[position + 1]
                level = int(token.tag[1]) - 1
                if level:               # level 0 is the document's title
                    output.append(f"#heading(level: {level})[{self.inline(content)}] "
                                  f"#label({quoted(self.label(plain_text(content)))})\n\n")
                position += 3
                continue
            if token.type == "table_open":
                end = next(index for index in range(position, len(tokens))
                           if tokens[index].type == "table_close")
                output.append(self.table(tokens[position:end]) + "\n")
                position = end + 1
                continue
            if token.type == "paragraph_open":
                output.append(self.inline(tokens[position + 1]))
                output.append("" if token.hidden else "\n\n")   # hidden: a tight list's item
                position += 3
                continue
            if token.type == "bullet_list_open":
                lists.append("list.item(")
            elif token.type == "ordered_list_open":
                lists.append("enum.item(")
            elif token.type in ("bullet_list_close", "ordered_list_close"):
                lists.pop()
                output.append("\n")
            elif token.type == "list_item_open":
                number = f"{token.info})[" if lists[-1] == "enum.item(" else None
                output.append(f"#enum.item({number}" if number else "#list.item[")
            elif token.type == "list_item_close":
                output.append("]\n")
            elif token.type in ("fence", "code_block"):
                output.append(f"#raw(block: true, {quoted(token.content.rstrip())})\n\n")
            else:
                raise ManualError(f"can't typeset {token.type} (line {token.map})")
            position += 1
        return "".join(output)


def typst_source(markdown: str) -> str:
    tokens = MarkdownIt("commonmark").enable("table").parse(markdown)
    if len(tokens) < 3 or tokens[0].type != "heading_open" or tokens[0].tag != "h1":
        raise ManualError("the manual must start with its title, a # heading")
    title = plain_text(tokens[1])
    return PREAMBLE.replace("TITLE", quoted(title)) + Converter().blocks(tokens)


def check_diagram_fonts() -> None:
    """Without a font for them, the diagrams' labels would silently vanish."""
    installed = set(typst.Fonts(include_embedded_fonts=False).families())
    if not installed.intersection(DIAGRAM_FONTS):
        raise ManualError(f"install one of these fonts: {', '.join(DIAGRAM_FONTS)} "
                          "(on Debian or Ubuntu, the fonts-liberation package)")


def pdf_bytes(manual: Path) -> bytes:
    """The PDF of ``manual``, whose images are relative to its folder."""
    check_diagram_fonts()
    source = typst_source(manual.read_text(encoding="utf-8"))
    compiler = typst.Compiler(root=str(manual.parent))
    # bytes are the document itself; a str would name a file
    try:
        return compiler.compile(input=source.encode("utf-8"), format="pdf")
    except typst.TypstError as error:
        raise ManualError(f"{manual}: {error.message}") from error


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    build.add_target_option(parser)
    parser.add_argument("--output", type=Path,
                        help="where to write the PDF of one --target "
                             "(default build/<target>/Manual.pdf)")
    arguments = parser.parse_args()
    targets = build.chosen_targets(arguments.target)
    if arguments.output and len(targets) != 1:
        parser.error("--output needs --target spectrum or --target cpc")
    for target in targets:
        output = arguments.output or build_common.BUILD / target / PDF_NAME
        try:
            contents = pdf_bytes(MANUALS[target])
        except ManualError as error:
            sys.exit(str(error))
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_bytes(contents)
        print(f"{len(contents):9,}  {output}")


if __name__ == "__main__":
    main()
