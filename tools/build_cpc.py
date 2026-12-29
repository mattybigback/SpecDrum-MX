"""Build AmDrum MX, the Amstrad CPC program (run tools/build.py).

build/cpc/ gets a disc image and a tape, amdrum.dsk and amdrum.cdt, with the
listing and the symbols. The disc holds the program (RUN"MX), and the kit and
the song it loads as it starts: the .MXK and .MXS files SpecDrum MX uses, with
AMSDOS headers. The tape holds the same three (RUN"! starts it).
"""
from __future__ import annotations

import subprocess
from pathlib import Path

import build_common
import cdt
import dsk
import formats
from build_common import DEFAULT_KIT, DEFAULT_SONG, find_tool

TARGET = "cpc"
BUILD = build_common.BUILD / TARGET
PROGRAM_NAME = "MX"
PROGRAM_ADDRESS = 0x0040
TAPE_ENTRY_ADDRESS = PROGRAM_ADDRESS + 3        # program_start_from_tape
# What boot.asm loads. The tape has them in this order.
KIT_NAME, SONG_NAME = "SDMX.MXK", "JUNGLE.MXS"


def built_in_files(song_tape: Path = DEFAULT_SONG,
                   kit_tape: Path = DEFAULT_KIT) -> dict[str, bytes]:
    """The kit and the song the program loads as it starts, by file name."""
    kit = formats.Kit.from_blocks(*formats.read_tape(str(kit_tape))[:2])
    song = formats.Song.from_blocks(*formats.read_tape(str(song_tape))[:2])
    return {KIT_NAME: kit.to_file(), SONG_NAME: song.to_file()}


def disc_files(program: bytes, data_files: dict[str, bytes]) -> list[dsk.File]:
    return ([dsk.binary_file(f"{PROGRAM_NAME}.BIN", program, PROGRAM_ADDRESS, PROGRAM_ADDRESS)]
            + [dsk.binary_file(name, contents) for name, contents in data_files.items()])


def program_tape(program: bytes, data_files: dict[str, bytes]) -> bytes:
    files = [cdt.binary_tape(PROGRAM_NAME, program, PROGRAM_ADDRESS, TAPE_ENTRY_ADDRESS)]
    files += [cdt.binary_tape(name, contents, 0, 0) for name, contents in data_files.items()]
    return cdt.joined_tapes(files)


def assemble(folder: Path = BUILD, song_tape: Path = DEFAULT_SONG,
             kit_tape: Path = DEFAULT_KIT) -> Path:
    """Returns the disc image, in ``folder`` with everything else beside it."""
    folder = folder.resolve()
    generated = folder / "gen"
    generated.mkdir(parents=True, exist_ok=True)
    build_common.generate_text(TARGET, generated)
    # songstore.asm includes the name of a song built in, which is none
    (generated / "song_name.asm").write_text("        db '     '\n")
    build_common.run_assembler(TARGET, folder, "amdrum")
    program = (folder / "AMDRUM.RAW").read_bytes()
    data_files = built_in_files(song_tape, kit_tape)
    disc = folder / "amdrum.dsk"
    dsk.write_disc(disc, disc_files(program, data_files))
    (folder / "amdrum.cdt").write_bytes(program_tape(program, data_files))
    print(f"build/cpc/amdrum.dsk, .cdt: {len(program)} bytes of program at {PROGRAM_ADDRESS:#06x}")
    return disc


def run(extra: list[str]) -> None:
    """Start konCePCja on the disc: a 464 with a disc drive and an AmDrum."""
    program = Path(find_tool("KONCEPCJA", ["koncepcja"],
                             "koncepcja/koncepcja.exe", "koncepcja/koncepcja"))
    command = [str(program), "-O", "system.model=0", "-O", "sound.amdrum=1",
               str(BUILD / "amdrum.dsk"), *extra]
    subprocess.Popen(command, cwd=program.parent)
