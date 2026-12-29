"""The UI text dictionary: the reference for how MX stores its strings.

Every string the pages print through print_string is written in the source
as a TEXT macro, `TEXT "SONG     "`, so it stays readable there. Before
assembling, the build runs this module over every TEXT string of the target's
sources, src/common/ and its own folder:

- `build_dictionary` picks the words: substrings that appear often enough
  to save bytes, up to TEXT_TOKEN_COUNT of them, sorted by how often the
  strings use them;
- `encode_text` stores a string in the fewest bytes, each word used as one
  token code (TEXT_TOKEN_FIRST + the word's index, $8F-$FF) and every other
  character as itself;
- `decode_text` is what print_string prints for the bytes.

The build writes two files into build/<target>/gen/: text_dictionary.asm (the words,
`text_dictionary`, each word stored with bit 7 set on its last character,
which print_string walks to find a token's word) and text_encodings.lua
(each TEXT string's encoded bytes, which the TEXT macro of src/common/ui/text.asm
looks up). So the assembler never encodes: this module is the only encoder.

Token codes start after the glyphs ($80-$8E), so a string can still hold a
glyph; print_characters, which prints names from tape, never decodes a
token (codes of $80 and up print as '?').

    python tools/text_dictionary.py      # each target's dictionary and the bytes it saves
"""
from __future__ import annotations

import hashlib
import json
import re
from dataclasses import dataclass
from pathlib import Path

TEXT_TOKEN_FIRST = 0x8F              # the first code after the glyphs ($80-$8E)
TEXT_TOKEN_LAST = 0xFF
TEXT_TOKEN_COUNT = TEXT_TOKEN_LAST - TEXT_TOKEN_FIRST + 1       # 113 words at most
WORD_END_BIT = 0x80                  # set on a word's last character in text_dictionary
PRINTABLE_FIRST, PRINTABLE_LAST = 0x20, 0x7E     # what a TEXT string may hold
WORD_LENGTH_LONGEST = 24             # longer substrings are never worth a look

# A line whose instruction is TEXT: an optional label, then exactly one
# double-quoted literal, then an optional comment.
TEXT_LINE = re.compile(r"""^(?:[A-Za-z_.][\w.]*:?)?\s+TEXT\s+(?P<literal>"[^"\\]*")\s*(?:;.*)?$""")
TEXT_INSTRUCTION = re.compile(r"^(?:[A-Za-z_.][\w.]*:?)?\s+TEXT\b")


@dataclass(frozen=True)
class TextString:
    """One TEXT string of the source: where it is and what it says."""
    path: Path
    line_number: int
    literal: str                     # as written, quotes included: the encodings' key

    @property
    def text(self) -> str:
        return self.literal[1:-1]


class TextSourceError(ValueError):
    """A TEXT line the build can't take."""


def text_strings_in(*source_folders: Path) -> list[TextString]:
    """Every TEXT string in ``source_folders`` (each one's .asm files, in path
    order). A TEXT line that isn't one double-quoted literal of printable
    ASCII without backslashes raises TextSourceError: the macro takes
    exactly that."""
    strings = []
    for path in (path for folder in source_folders for path in sorted(folder.rglob("*.asm"))):
        for line_number, line in enumerate(path.read_text(encoding="latin-1").splitlines(), start=1):
            if not TEXT_INSTRUCTION.match(line):
                continue
            match = TEXT_LINE.match(line)
            where = f"{path}:{line_number}"
            if not match:
                raise TextSourceError(f'{where}: TEXT takes one "..." string (no backslashes)')
            literal = match["literal"]
            text = literal[1:-1]
            if not text:
                raise TextSourceError(f"{where}: an empty TEXT string")
            bad = [c for c in text if not PRINTABLE_FIRST <= ord(c) <= PRINTABLE_LAST]
            if bad:
                raise TextSourceError(f"{where}: TEXT may hold only printable ASCII, not {bad[0]!r}")
            strings.append(TextString(path, line_number, literal))
    return strings


# ---------------------------------------------------------------------------
# Encoding and decoding
# ---------------------------------------------------------------------------

def encode_text(text: str, words: list[str]) -> bytes:
    """``text`` in the fewest bytes: each byte a character, or a token for
    one of ``words`` (TEXT_TOKEN_FIRST + its index). Of the shortest
    encodings, the one that takes the longest word first, left to right."""
    word_indexes = {word: index for index, word in enumerate(words)}
    word_lengths = sorted({len(word) for word in words}, reverse=True)
    length = len(text)
    # shortest[i]: the fewest bytes for text[i:]; choice[i]: the word (or
    # character) that starts it
    shortest = [0] * (length + 1)
    choice: list[str] = [""] * length
    for start in range(length - 1, -1, -1):
        best, best_piece = 1 + shortest[start + 1], text[start]
        for word_length in word_lengths:
            piece = text[start:start + word_length]
            if len(piece) == word_length and piece in word_indexes:
                cost = 1 + shortest[start + word_length]
                if cost < best:
                    best, best_piece = cost, piece
        shortest[start], choice[start] = best, best_piece
    encoded = bytearray()
    position = 0
    while position < length:
        piece = choice[position]
        encoded.append(TEXT_TOKEN_FIRST + word_indexes[piece] if len(piece) > 1 else ord(piece))
        position += len(piece)
    return bytes(encoded)


def decode_text(data: bytes, words: list[str]) -> str:
    """What print_string prints for ``data`` (text and tokens only)."""
    return "".join(words[code - TEXT_TOKEN_FIRST] if code >= TEXT_TOKEN_FIRST else chr(code)
                    for code in data)


def dictionary_bytes(words: list[str]) -> bytes:
    """text_dictionary: the words one after another, bit 7 set on the last
    character of each."""
    data = bytearray()
    for word in words:
        data += word.encode("ascii")
        data[-1] |= WORD_END_BIT
    return bytes(data)


# ---------------------------------------------------------------------------
# Choosing the words
# ---------------------------------------------------------------------------

def _count_without_overlap(starts: list[int], length: int) -> int:
    count, free_from = 0, -1
    for start in starts:
        if start >= free_from:
            count += 1
            free_from = start + length
    return count


def build_dictionary(texts: list[str]) -> list[str]:
    """The words for ``texts`` (one entry per string assembled, so a string
    used twice counts twice), sorted by use, most used first (print_string
    skips the words before a token's, so the common ones are found
    soonest). Deterministic: the same strings always give the same words.

    Two steps: a greedy choice (`greedy_words`), then a local search that
    drops a word or adds a substring the strings repeat, one at a time,
    while that makes the strings and the dictionary smaller together."""
    words = greedy_words(texts)
    candidates = sorted({text[start:end] for text in texts for start in range(len(text) - 1)
                         for end in range(start + 2,
                                          min(len(text), start + WORD_LENGTH_LONGEST) + 1)})
    candidates = [word for word in candidates if sum(text.count(word) for text in texts) >= 2]
    # Each string's encoded length. A word only changes the length of the
    # strings that hold it, so a trial encodes just those.
    lengths = [len(encode_text(text, words)) for text in texts]

    def try_words(trial: list[str], word: str, word_bytes: int) -> bool:
        """Take ``trial``, the words with ``word`` added or dropped, if the
        strings and dictionary are smaller; ``word_bytes`` is what it adds to
        the dictionary."""
        changed = {index: len(encode_text(text, trial))
                   for index, text in enumerate(texts) if word in text}
        if word_bytes + sum(length - lengths[index] for index, length in changed.items()) >= 0:
            return False
        for index, length in changed.items():
            lengths[index] = length
        return True

    improved = True
    while improved:
        improved = False
        for word in list(words):
            trial = [kept for kept in words if kept != word]
            if try_words(trial, word, -len(word)):
                words, improved = trial, True
        for word in candidates:
            if word in words or len(words) >= TEXT_TOKEN_COUNT:
                continue
            if try_words(words + [word], word, len(word)):
                words, improved = words + [word], True
    return sort_by_use(texts, words)


def stored_size(texts: list[str], words: list[str]) -> int:
    """The bytes ``texts`` take encoded with ``words``, the dictionary's
    included."""
    return (sum(len(encode_text(text, words)) for text in texts)
            + len(dictionary_bytes(words)))


def greedy_words(texts: list[str]) -> list[str]:
    """While there is a free token, take the substring that saves the most
    bytes (each use saves its length less 1; the dictionary costs its
    length) from the text no word has taken yet, and take it out of the
    text. Ties go to the longer, then the first in alphabetical order."""
    runs = [text for text in texts if text]      # text no word has taken
    chosen: list[str] = []
    while len(chosen) < TEXT_TOKEN_COUNT:
        starts: dict[str, list[tuple[int, int]]] = {}
        for run_index, run in enumerate(runs):
            for start in range(len(run) - 1):
                for end in range(start + 2, min(len(run), start + WORD_LENGTH_LONGEST) + 1):
                    starts.setdefault(run[start:end], []).append((run_index, start))
        best_word, best_saving = None, 0
        for word, places in starts.items():
            if len(places) * (len(word) - 1) - len(word) < best_saving:
                continue                         # can't beat the best even without overlaps
            uses = 0
            for run_index in {run_index for run_index, _ in places}:
                uses += _count_without_overlap(
                    [start for index, start in places if index == run_index], len(word))
            saving = uses * (len(word) - 1) - len(word)
            if saving > best_saving or (saving == best_saving and best_word is not None
                                        and (len(word), best_word) > (len(best_word), word)):
                best_word, best_saving = word, saving
        if best_word is None:
            break
        chosen.append(best_word)
        runs = [piece for run in runs for piece in run.split(best_word) if len(piece) > 1]
    return chosen


def sort_by_use(texts: list[str], words: list[str]) -> list[str]:
    """``words`` without those ``encode_text`` never uses for ``texts``,
    most used first (then alphabetical)."""
    uses = word_uses(texts, words)
    return sorted((word for word in words if uses[word]), key=lambda word: (-uses[word], word))


def word_uses(texts: list[str], words: list[str]) -> dict[str, int]:
    """How many times ``encode_text`` uses each of ``words`` for ``texts``."""
    uses = dict.fromkeys(words, 0)
    for text in texts:
        for code in encode_text(text, words):
            if code >= TEXT_TOKEN_FIRST:
                uses[words[code - TEXT_TOKEN_FIRST]] += 1
    return uses


# ---------------------------------------------------------------------------
# The generated files
# ---------------------------------------------------------------------------

def _lua_string(text: str) -> str:
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def dictionary_assembly(words: list[str]) -> str:
    """text_dictionary.asm: text_dictionary and TEXT_WORD_COUNT."""
    lines = ["; generated by tools/text_dictionary.py - do not edit",
             f"; {len(words)} words, sorted by use: token ${TEXT_TOKEN_FIRST:02X} is the first",
             f"TEXT_WORD_COUNT equ {len(words)}",
             "text_dictionary:"]
    for index, word in enumerate(words):
        encoded = dictionary_bytes([word])
        lines.append("        db " + ", ".join(f"${b:02X}" for b in encoded)
                     + f"    ; ${TEXT_TOKEN_FIRST + index:02X} {word!r}")
    lines.append("text_dictionary_end:")
    return "\n".join(lines) + "\n"


def encodings_lua(strings: list[TextString], words: list[str]) -> str:
    """text_encodings.lua: each TEXT literal's bytes, for the
    TEXT macro (src/common/ui/text.asm)."""
    lines = ["-- generated by tools/text_dictionary.py - do not edit",
             "text_encodings = {"]
    for literal in sorted({string.literal for string in strings}):
        encoded = encode_text(literal[1:-1], words)
        lines.append(f"  [{_lua_string(literal)}] = {{{', '.join(str(b) for b in encoded)}}},")
    lines.append("}")
    return "\n".join(lines) + "\n"


def write_generated(source_folders: list[Path], generated_directory: Path) -> list[str]:
    """Find the TEXT strings in ``source_folders``, build the dictionary and
    write text_dictionary.asm and text_encodings.lua into
    ``generated_directory``. The words are kept in text_words.json with a
    fingerprint of the strings and of this module, so the dictionary is
    built again only when one of them changes. Returns the words."""
    strings = text_strings_in(*source_folders)
    texts = [string.text for string in strings]
    fingerprint = hashlib.sha256(Path(__file__).read_bytes()
                                 + "\0".join(texts).encode()).hexdigest()
    words_file = generated_directory / "text_words.json"
    words = None
    if words_file.exists():
        saved = json.loads(words_file.read_text())
        if saved.get("fingerprint") == fingerprint:
            words = saved["words"]
    if words is None:
        words = build_dictionary(texts)
        generated_directory.mkdir(parents=True, exist_ok=True)
        words_file.write_text(json.dumps({"fingerprint": fingerprint, "words": words}, indent=1))
    (generated_directory / "text_dictionary.asm").write_text(dictionary_assembly(words))
    (generated_directory / "text_encodings.lua").write_text(encodings_lua(strings, words))
    return words


def words_from_build(generated_directory: Path) -> list[str]:
    """The words of the last build."""
    return json.loads((generated_directory / "text_words.json").read_text())["words"]


def print_savings(target: str, texts: list[str]) -> None:
    """The dictionary for ``texts`` and the bytes it saves."""
    words = build_dictionary(texts)
    plain = sum(len(text) for text in texts)
    encoded = sum(len(encode_text(text, words)) for text in texts)
    dictionary = len(dictionary_bytes(words))
    print(f"{target}: {len(texts)} strings, {plain} bytes of text: {encoded} encoded "
          f"+ {dictionary} of dictionary ({len(words)} words), "
          f"{plain - encoded - dictionary} saved")
    for index, word in enumerate(words):
        print(f"  ${TEXT_TOKEN_FIRST + index:02X} {word!r}")


def main() -> None:
    source = Path(__file__).resolve().parents[1] / "src"
    for target in ("spectrum", "cpc"):
        strings = text_strings_in(source / "common", source / target)
        print_savings(target, [string.text for string in strings])


if __name__ == "__main__":
    main()
