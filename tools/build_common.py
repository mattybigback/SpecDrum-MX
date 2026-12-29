"""What the builds of SpecDrum MX and AmDrum MX share: the folders, finding the
tools, the text dictionary and running the assembler.

A target is a machine: its name is that of its folder in src/, build/ and
docs/. src/common/ is assembled into every target.

sjasmplus and the emulators are looked up in .toolchain/ first, then on PATH.
SJASMPLUS, ZESARUX and KONCEPCJA name them outright, and SPECDRUM_TOOLCHAIN
selects the toolchain directory.
"""
from __future__ import annotations

import os
import shutil
import subprocess
import sys
from pathlib import Path

import text_dictionary

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "src"
BUILD = ROOT / "build"
TOOLCHAIN = Path(os.environ.get("SPECDRUM_TOOLCHAIN", ROOT / ".toolchain")).resolve()
KITS = ROOT / "kits"
SONGS = ROOT / "songs"
DEFAULT_KIT = KITS / "Default" / "SDMX.tzx"
DEFAULT_SONG = SONGS / "jungle.tzx"


def find_tool(environment_variable: str, names: list[str], *toolchain_patterns: str) -> str:
    """The path of a tool: from its environment variable, the toolchain
    directory or PATH."""
    if os.environ.get(environment_variable):
        return os.environ[environment_variable]
    for pattern in toolchain_patterns:
        for path in sorted(TOOLCHAIN.glob(pattern)):
            if path.is_file():
                return str(path)
    for name in names:
        found = shutil.which(name)
        if found:
            return found
    sys.exit(f"{names[0]} not found: install it or set {environment_variable} "
             "to its executable path")


def find_sjasmplus() -> str:
    return find_tool("SJASMPLUS", ["sjasmplus"], "sjasmplus/*/sjasmplus*", "sjasmplus")


def delete_generated(folder: Path) -> None:
    """Delete a folder that the scripts here make, with everything in it."""
    name = folder.relative_to(ROOT).as_posix() if folder.is_relative_to(ROOT) else str(folder)
    if not folder.exists():
        print(f"{name}/: nothing to delete")
        return
    try:
        shutil.rmtree(folder)
    except OSError as error:
        sys.exit(f"{name}/ not deleted completely (is a program using it?): {error}")
    print(f"{name}/ deleted")


def source_folders(target: str) -> list[Path]:
    """The folders whose files ``target`` is assembled from."""
    return [SOURCE / "common", SOURCE / target]


def generate_text(target: str, generated: Path) -> None:
    """Write text_dictionary.asm and text_encodings.lua from the target's TEXT
    strings (text_dictionary.py). Exits with a message if a TEXT line is one
    the macro can't take."""
    try:
        text_dictionary.write_generated(source_folders(target), generated)
    except text_dictionary.TextSourceError as error:
        sys.exit(str(error))


def run_assembler(target: str, folder: Path, name: str, *options: str) -> None:
    """Assemble src/<target>/main.asm in ``folder``, where its outputs go, with
    name.lst and name.sym. The sources include each other by their paths from
    src/, and what the build generates by name from folder/gen."""
    command = [find_sjasmplus(), "--nologo", "--msg=war", "--fullpath",
               f"--lst={folder / name}.lst", f"--sym={folder / name}.sym", *options,
               f"-I{folder / 'gen'}", f"-I{SOURCE}", (SOURCE / target / "main.asm").as_posix()]
    status = subprocess.run(command, cwd=folder, check=False).returncode
    if status:
        sys.exit(status)
