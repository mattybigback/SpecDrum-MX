"""Make dist/, the files to give out: each program with its manual, the kits and
the songs.

    python tools/build_dist.py                      # both programs
    python tools/build_dist.py --target cpc         # only AmDrum MX's folder
    python tools/build_dist.py --clean              # delete dist/, and don't build

    dist/
      SpecDrumMX/           for the ZX Spectrum
        SpecDrumMX.tzx      the program, with the built-in song and kit
        Manual.pdf          the user manual, from docs/spectrum/MANUAL.md
        CREDITS.txt         who made the kit's samples (from README.md)
        kits/  songs/       every tape in kits/ and songs/, as .tzx
        SD/                 copy the contents to one folder on the card
          SpecDrumMX.tap    the program (esxDOS can't load a .tzx)
          MXSD.BIN          the SD browser: works only with this SpecDrumMX.tap
          KITS/  SONGS/     the same kits and songs, as .MXK and .MXS
          CREDITS.txt
      AmDrumMX/             for the Amstrad CPC
        AmDrumMX.dsk        a disc of the program, every kit and every song
        AmDrumMX.cdt        a tape of the program, with the built-in song and kit
        Manual.pdf          the user manual, from docs/cpc/MANUAL.md
        CREDITS.txt
        kits/  songs/       the same kits and songs, each a tape, as .cdt

The programs are built first. Each one's folder is then deleted and made again,
so keep nothing of your own in it. Last, build/ is deleted, or with --target that
program's folder in it: build.py makes it again. If anything is wrong with a tape
or a manual, the script stops before it touches dist/, and leaves build/.
"""
from __future__ import annotations

import argparse
import re
import shutil
import sys
from pathlib import Path

import build
import build_common
import build_cpc
import build_manual_pdf
import build_spectrum
import cdt
import dsk
import formats
from build_common import KITS, SONGS

DIST = build_common.ROOT / "dist"
README = build_common.ROOT / "README.md"
CREDITS_HEADING = "## Acknowledgements\n"
SPECTRUM_FILE_STEM = "SpecDrumMX"
CPC_FILE_STEM = "AmDrumMX"
FOLDERS = {build_spectrum.TARGET: SPECTRUM_FILE_STEM, build_cpc.TARGET: CPC_FILE_STEM}
# esxDOS 0.8.8 and 0.8.9 show 8.3 names, and AMSDOS has no others
DATA_FILE_STEM = re.compile(r"[A-Z0-9_-]{1,8}")
KIT_EXTENSION, SONG_EXTENSION = ".MXK", ".MXS"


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


def read_items(folder: Path, item_class: type) -> dict[str, formats.Kit | formats.Song]:
    """The kit or song on every tape in ``folder`` and its subfolders, by the
    tape's name without .tzx."""
    items: dict[str, formats.Kit | formats.Song] = {}
    tapes = sorted(folder.rglob("*.tzx"))
    if not tapes:
        raise DistributionError(f"no .tzx files in {folder}")
    for tape in tapes:
        if not DATA_FILE_STEM.fullmatch(tape.stem.upper()):
            raise DistributionError(f"{tape}: the name must be 1 to 8 letters, digits, - or _")
        if tape.stem.upper() in (name.upper() for name in items):
            raise DistributionError(f"{tape}: another tape in {folder} has the same name")
        items[tape.stem] = read_item(tape, item_class)
    return items


def credits_text(readme: str, program: str) -> str:
    """README.md's acknowledgements as plain text, links written out."""
    if CREDITS_HEADING not in readme:
        raise DistributionError("README.md has no Acknowledgements section")
    section = readme.split(CREDITS_HEADING, 1)[1].split("\n## ", 1)[0]
    section = section.replace(", [kits/Default/SDMX.tzx](kits/Default/SDMX.tzx)", "")
    section = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", r"\1 (\2)", section.replace("**", ""))
    return f"{program}: acknowledgements\n\n" + section.strip() + "\n"


def spectrum_files(program_tap: bytes, browser: bytes, manual_pdf: bytes,
                   kits: Path = KITS, songs: Path = SONGS,
                   readme: Path = README) -> dict[str, bytes]:
    """Every file in dist/SpecDrumMX/, by its path there."""
    credits_file = credits_text(readme.read_text(encoding="utf-8"), "SpecDrum MX").encode("utf-8")
    files = {
        f"{SPECTRUM_FILE_STEM}.tzx": formats.write_tzx(formats.read_tap(program_tap)),
        "Manual.pdf": manual_pdf,
        "CREDITS.txt": credits_file,
        f"SD/{SPECTRUM_FILE_STEM}.tap": program_tap,
        "SD/MXSD.BIN": browser,
        "SD/CREDITS.txt": credits_file,
    }
    for name, kit in read_items(kits, formats.Kit).items():
        files[f"kits/{name}.tzx"] = formats.write_tzx(kit.to_blocks())
        files[f"SD/KITS/{name.upper()}{KIT_EXTENSION}"] = kit.to_file()
    for name, song in read_items(songs, formats.Song).items():
        files[f"songs/{name}.tzx"] = formats.write_tzx(song.to_blocks(formats.SONG_BASE))
        files[f"SD/SONGS/{name.upper()}{SONG_EXTENSION}"] = song.to_file()
    return files


def cpc_files(program: bytes, manual_pdf: bytes, kits: Path = KITS, songs: Path = SONGS,
              readme: Path = README) -> dict[str, bytes]:
    """Every file in dist/AmDrumMX/, by its path there. ``program`` is the
    machine code."""
    built_in = build_cpc.built_in_files()
    disc_data = dict(built_in)
    files = {
        f"{CPC_FILE_STEM}.cdt": build_cpc.program_tape(program, built_in),
        "Manual.pdf": manual_pdf,
        "CREDITS.txt": credits_text(readme.read_text(encoding="utf-8"),
                                    "AmDrum MX").encode("utf-8"),
    }
    for folder, tapes, item_class, extension in (
            ("kits", kits, formats.Kit, KIT_EXTENSION),
            ("songs", songs, formats.Song, SONG_EXTENSION)):
        for name, item in read_items(tapes, item_class).items():
            file_name = name.upper() + extension
            disc_data[file_name] = item.to_file()
            files[f"{folder}/{name}.cdt"] = cdt.binary_tape(file_name, item.to_file(), 0, 0)
    try:
        files[f"{CPC_FILE_STEM}.dsk"] = dsk.disc_image(build_cpc.disc_files(program, disc_data))
    except ValueError as error:
        raise DistributionError(f"{CPC_FILE_STEM}.dsk: {error}") from error
    return files


def write_distribution(files: dict[str, bytes], directory: Path) -> None:
    """Replace ``directory`` with ``files``."""
    if directory.exists():
        shutil.rmtree(directory)
    for name, contents in files.items():
        path = directory / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(contents)


def built_files(target: str) -> dict[str, bytes]:
    """Build ``target``: every file of its folder in dist/."""
    if target == build_spectrum.TARGET:
        build_spectrum.assemble()
        return spectrum_files((build_spectrum.BUILD / "specdrum.tap").read_bytes(),
                              (build_spectrum.BUILD / "MXSD.BIN").read_bytes(),
                              build_manual_pdf.pdf_bytes(build_manual_pdf.MANUALS[target]))
    build_cpc.assemble()
    return cpc_files((build_cpc.BUILD / "AMDRUM.RAW").read_bytes(),
                     build_manual_pdf.pdf_bytes(build_manual_pdf.MANUALS[target]))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    build.add_target_option(parser)
    parser.add_argument("--clean", action="store_true",
                        help="delete dist/, or one target's folder in it, instead of making it")
    arguments = parser.parse_args()
    if arguments.clean:
        build.clean(DIST, FOLDERS, arguments.target)
        return
    targets = build.chosen_targets(arguments.target)
    try:
        distribution = {target: built_files(target) for target in targets}
    except (DistributionError, build_manual_pdf.ManualError) as error:
        sys.exit(f"dist/ not changed: {error}")
    for target, files in distribution.items():
        write_distribution(files, DIST / FOLDERS[target])
        print(f"dist/{FOLDERS[target]}/:")
        for name, contents in sorted(files.items()):
            print(f"{len(contents):7,}  {name}")
    build.clean_build(arguments.target)


if __name__ == "__main__":
    main()
