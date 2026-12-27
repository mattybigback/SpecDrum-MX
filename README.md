# SpecDrum MX

SpecDrum MX is a Z80 assembly drum machine program for the Cheetah SpecDrum
on the ZX Spectrum. It runs on the 48K, 128K, +2, +2A and +3. The
[user manual](docs/MANUAL.md) covers the controls, tape and SD card use, and
the [example songs](songs/).

## Build from source

### Local toolchain

Install Python 3.11 or later and [sjasmplus](https://github.com/z00m128/sjasmplus)
with Lua support. The build uses sjasmplus 1.24.1. Put the assembler on
`PATH` or set `SJASMPLUS` to the path of its executable. The distribution also
needs the packages in [requirements.txt](requirements.txt), to make the PDF
manual, and one of the Arial, Helvetica or Liberation Sans fonts for its
diagrams. Run these commands from the checkout root.

```sh
python -m pip install -r requirements.txt
python tools/build.py
python tools/build_dist.py
```

The first command assembles [`src/main.asm`](src/main.asm), preloads Jungle
and the SDMX kit, and writes `build/specdrum.tap`, `build/MXSD.BIN`, and
assembler listings and symbols. Use `--songs` or `--kit` to preload another
TZX. With [ZEsarUX](https://github.com/chernandezba/zesarux) on `PATH` or
`ZESARUX` set to its executable, `python tools/build.py --run --machine 48k`
also boots the built tape with SpecDrum audio enabled.

The distribution command builds MX and recreates `dist/`. It packages the
program, kits and songs as TZX files, the [user manual](docs/MANUAL.md) as
`Manual.pdf` with a contents page and bookmarks, plus an `SD/` folder with the program
TAP, SD browser, and `.MXK` and `.MXS` files. Copy the contents of `SD/`
to one folder on the card and keep the program TAP and `MXSD.BIN` together.
`python tools/build_manual_pdf.py` makes only the manual, as `build/Manual.pdf`.

### Docker

The [Dockerfile](Dockerfile) provides Python, sjasmplus 1.24.1 with Lua
support and what the PDF manual needs. From the root of the SpecDrum MX checkout, run these commands in
PowerShell or a Linux shell with Docker in Linux container mode.

```sh
docker build -t specdrum-mx-build .
docker run --rm --mount "type=bind,source=${PWD},target=/specdrum" specdrum-mx-build
```

The bind mount puts the build files in `build/` in your checkout. To package
the distribution into `dist/`, run the same image with the distribution command.

```sh
docker run --rm --mount "type=bind,source=${PWD},target=/specdrum" specdrum-mx-build python3 tools/build_dist.py
```

On Linux, add `--user "$(id -u):$(id -g)"` to `docker run` to own the
generated files.

## Assembly layout

- `src/boot/` and `src/platform/` contain startup, machine detection, and the memory map.
- `src/engine/` contains sample playback, timing, recording and live editing.
- `src/data/` contains songs, patterns and undo.
- `src/pages/` and `src/ui/` contain the editors and screen routines.
- `src/io/` and `src/sd/` contain tape and SD card support.

See [LICENSE](LICENSE) for the source license.

## Acknowledgements

These acknowledgements are for the samples in the SDMX drum kit, [kits/Default/SDMX.tzx](kits/Default/SDMX.tzx).

Special thanks to **John Gump** (herodotus) of [Real Music Media](https://www.realmusicmedia.com/) for generously releasing the [Open Source Drum Kit](https://www.kvraudio.com/forum/viewtopic.php?t=277132) into the [public domain](https://www.kvraudio.com/forum/viewtopic.php?t=277132#p3964976).

Additional thanks to the following contributors for generously releasing their samples under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/):

- **[Sam Gossner](https://freesound.org/people/sgossner/)** of [Versilian Studios](https://versilian-studios.com/) for the [acoustic cowbell sample](https://freesound.org/people/sgossner/sounds/375616/) from the VSCO 2 Community Edition.
- **[Joshua Scott](https://freesound.org/people/letztergeist/)** of RJC Studios for the [layered handclap sample](https://freesound.org/people/letztergeist/sounds/653385/) (GOOD CLAP.wav).

Their generosity and contributions to the music-making community have helped make this instrument possible.
