"""Build SpecDrum MX for the ZX Spectrum and AmDrum MX for the Amstrad CPC.

    python tools/build.py                       # both, into build/spectrum and build/cpc
    python tools/build.py --target spectrum     # only SpecDrum MX
    python tools/build.py --target cpc          # only AmDrum MX
    python tools/build.py --target spectrum --run --machine 48k     # then start ZEsarUX
    python tools/build.py --target cpc --run    # then start konCePCja: type RUN"MX
    python tools/build.py --kit kits/909KIT.tzx
    python tools/build.py --clean               # delete build/, and don't build
    python tools/build.py --clean --target cpc  # delete only build/cpc

build_spectrum.py and build_cpc.py say what each build makes, and
build_common.py how the assembler and emulators are found.
"""
from __future__ import annotations

import argparse
from pathlib import Path

import build_common
import build_cpc
import build_spectrum
from build_common import DEFAULT_KIT, DEFAULT_SONG

TARGETS = (build_spectrum.TARGET, build_cpc.TARGET)


def add_target_option(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--target", choices=(*TARGETS, "all"), default="all",
                        help="which program: spectrum (SpecDrum MX), cpc (AmDrum MX) "
                             "or all (the default)")


def chosen_targets(target: str) -> tuple[str, ...]:
    return TARGETS if target == "all" else (target,)


def clean(folder: Path, target_folders: dict[str, str], target: str) -> None:
    """Delete ``target``'s folder in ``folder``, or for "all" the whole of it, so
    that nothing an earlier layout left there stays."""
    build_common.delete_generated(folder if target == "all" else folder / target_folders[target])


def clean_build(target: str) -> None:
    """Delete what building ``target``, or "all", leaves in build/."""
    clean(build_common.BUILD, {name: name for name in TARGETS}, target)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    add_target_option(parser)
    parser.add_argument("--clean", action="store_true",
                        help="delete build/, or one target's folder in it, instead of building")
    parser.add_argument("--run", action="store_true",
                        help="start the target's emulator afterwards (needs one --target)")
    parser.add_argument("--machine", default="128k",
                        help="ZEsarUX machine id for --run: 48k, 128k, P2A41, P341 ...")
    parser.add_argument("--songs", type=Path, default=DEFAULT_SONG,
                        help="the program starts with the first song on this tape")
    parser.add_argument("--kit", type=Path, default=DEFAULT_KIT,
                        help="the program starts with the kit on this tape")
    parser.add_argument("emulator_arguments", nargs="*", help="extra arguments for --run")
    arguments = parser.parse_args()
    if arguments.clean:
        if arguments.run:
            parser.error("--clean only deletes: run the build again without it for --run")
        clean_build(arguments.target)
        return
    targets = chosen_targets(arguments.target)
    if arguments.run and len(targets) != 1:
        parser.error("--run needs --target spectrum or --target cpc")
    if build_spectrum.TARGET in targets:
        build_spectrum.assemble(arguments.songs, arguments.kit)
    if build_cpc.TARGET in targets:
        build_cpc.assemble(song_tape=arguments.songs, kit_tape=arguments.kit)
    if arguments.run and targets == (build_spectrum.TARGET,):
        build_spectrum.run(arguments.machine, arguments.emulator_arguments)
    elif arguments.run:
        build_cpc.run(arguments.emulator_arguments)


if __name__ == "__main__":
    main()
