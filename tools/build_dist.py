"""Make dist/, the files to give out: SpecDrum MX, the kits and the songs, for
tape and for an SD card, with the manual.

    python tools/build_dist.py

    dist/
      SpecDrumMX.tzx      the program, with the built-in song and kit
      Manual.pdf          the user manual, from docs/MANUAL.md
      CREDITS.txt         who made the kit's samples (from README.md)
      kits/  songs/       every tape in kits/ and songs/, as .tzx
      SD/                 copy the contents to one folder on the card
        SpecDrumMX.tap    the program (esxDOS can't load a .tzx)
        MXSD.BIN          the SD browser: works only with this SpecDrumMX.tap
        KITS/  SONGS/     the same kits and songs, as .MXK and .MXS
        CREDITS.txt

The program is built first. dist/ is then deleted and made again, so keep
nothing of your own in it. If anything is wrong with a tape or the manual, the
script stops before it touches dist/.
"""
from __future__ import annotations

import re
import shutil
import sys
from pathlib import Path

import build
import build_manual_pdf
import formats

DIST = build.ROOT / "dist"
KITS = build.ROOT / "kits"
SONGS = build.ROOT / "songs"
README = build.ROOT / "README.md"
CREDITS_HEADING = "## Acknowledgements\n"
PROGRAM_FILE_STEM = "SpecDrumMX"
SD_FILE_STEM = re.compile(r"[A-Z0-9_-]{1,8}")      # esxDOS 0.8.8 and 0.8.9 show 8.3 names


class DistributionError(Exception):
    """A tape or name that can't go in the distribution."""


def read_item(tape: Path, item_class: type) -> formats.Kit | formats.Song:
    """The kit or song that is alone on ``tape``."""
    kind = item_class.__name__.lower()
    try:
        blocks = formats.read_tape(str(tape))
        if len(blocks) != 2:
            raise ValueError(f"{len(blocks)} blocks, not 2")
        return item_class.from_blocks(*blocks)
    except (ValueError, IndexError, KeyError) as error:
        raise DistributionError(f"{tape} isn't a tape of one {kind}: {error}") from error


def item_files(folder: Path, item_class: type, tape_folder: str, sd_folder: str,
               sd_extension: str) -> dict[str, bytes]:
    """The tape and SD card files for every tape in ``folder`` and its
    subfolders, by path in dist/."""
    files: dict[str, bytes] = {}
    tapes = sorted(folder.rglob("*.tzx"))
    if not tapes:
        raise DistributionError(f"no .tzx files in {folder}")
    for tape in tapes:
        sd_stem = tape.stem.upper()
        if not SD_FILE_STEM.fullmatch(sd_stem):
            raise DistributionError(f"{tape}: the name must be 1 to 8 letters, digits, - or _")
        sd_path = f"SD/{sd_folder}/{sd_stem}{sd_extension}"
        if sd_path in files:
            raise DistributionError(f"{tape}: another tape in {folder} has the same name")
        item = read_item(tape, item_class)
        blocks = (item.to_blocks() if item_class is formats.Kit
                  else item.to_blocks(formats.SONG_BASE))
        files[f"{tape_folder}/{tape.stem}.tzx"] = formats.write_tzx(blocks)
        files[sd_path] = item.to_file()
    return files


def credits_text(readme: str) -> str:
    """README.md's acknowledgements as plain text, links written out."""
    if CREDITS_HEADING not in readme:
        raise DistributionError("README.md has no Acknowledgements section")
    section = readme.split(CREDITS_HEADING, 1)[1].split("\n## ", 1)[0]
    section = section.replace(", [kits/Default/SDMX.tzx](kits/Default/SDMX.tzx)", "")
    section = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", r"\1 (\2)", section.replace("**", ""))
    return "SpecDrum MX: acknowledgements\n\n" + section.strip() + "\n"


def distribution_files(program_tap: bytes, browser: bytes, manual_pdf: bytes,
                       kits: Path = KITS, songs: Path = SONGS,
                       readme: Path = README) -> dict[str, bytes]:
    """Every file in dist/, by its path there."""
    credits_file = credits_text(readme.read_text(encoding="utf-8")).encode("utf-8")
    return {
        f"{PROGRAM_FILE_STEM}.tzx": formats.write_tzx(formats.read_tap(program_tap)),
        "Manual.pdf": manual_pdf,
        "CREDITS.txt": credits_file,
        **item_files(kits, formats.Kit, "kits", "KITS", ".MXK"),
        **item_files(songs, formats.Song, "songs", "SONGS", ".MXS"),
        f"SD/{PROGRAM_FILE_STEM}.tap": program_tap,
        "SD/MXSD.BIN": browser,
        "SD/CREDITS.txt": credits_file,
    }


def write_distribution(files: dict[str, bytes], directory: Path = DIST) -> None:
    """Replace ``directory`` with ``files``."""
    if directory.exists():
        shutil.rmtree(directory)
    for name, contents in files.items():
        path = directory / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(contents)


def main() -> None:
    build.assemble()
    try:
        files = distribution_files((build.BUILD / "specdrum.tap").read_bytes(),
                                   (build.BUILD / "MXSD.BIN").read_bytes(),
                                   build_manual_pdf.pdf_bytes())
    except (DistributionError, build_manual_pdf.ManualError) as error:
        sys.exit(f"dist/ not changed: {error}")
    write_distribution(files)
    print("dist/:")
    for name, contents in files.items():
        print(f"{len(contents):7,}  {name}")


if __name__ == "__main__":
    main()
