# SpecDrum MX and AmDrum MX

New programs for Cheetah's drum machine interfaces, built from one source tree:

| Program | For | Manual |
|---|---|---|
| **SpecDrum MX** (Matt eXtended) | the SpecDrum on the ZX Spectrum. Tested on the 48K and +2B, but should work on all models. | [docs/spectrum/MANUAL.md](docs/spectrum/MANUAL.md) |
| **AmDrum MX** | the AmDrum, or a Digiblaster, on the Amstrad CPC 464. Tested in emulators only. | [docs/cpc/MANUAL.md](docs/cpc/MANUAL.md) |

Both play the same [example songs](songs/) and [kits](kits/).

## Build from source

### Local toolchain

Install Python 3.11 or later and [sjasmplus](https://github.com/z00m128/sjasmplus)
with Lua support. The build uses sjasmplus 1.24.1. Put the assembler on
`PATH` or set `SJASMPLUS` to the path of its executable. The distribution also
needs the packages in [requirements.txt](requirements.txt), to make the PDF
manuals, and one of the Arial, Helvetica or Liberation Sans fonts for their
diagrams. Run these commands from the checkout root.

```sh
python -m pip install -r requirements.txt
python tools/build.py
python tools/build_dist.py
```

Each command handles both programs. Add `--target spectrum` or `--target cpc`
for one of them.

`build.py` assembles the programs with the SDMX kit and the song Jungle, and
writes listings and symbols beside them. Use `--songs` or `--kit` to build in
another TZX.

| Target | Source | Writes |
|---|---|---|
| `spectrum` | [`src/spectrum/main.asm`](src/spectrum/main.asm) | `build/spectrum/`: `specdrum.tap`, and `MXSD.BIN`, the SD browser |
| `cpc` | [`src/cpc/main.asm`](src/cpc/main.asm) | `build/cpc/`: `amdrum.dsk` (type `RUN"MX`) and `amdrum.cdt` (type `RUN"!`) |

`--run` starts an emulator on what was built, and needs a `--target`:

```sh
python tools/build.py --target spectrum --run --machine 48k
python tools/build.py --target cpc --run
```

The first needs [ZEsarUX](https://github.com/chernandezba/zesarux) on `PATH`, or
`ZESARUX` set to its executable. The second needs
[konCePCja](https://github.com/ikari-pl/konCePCja), or `KONCEPCJA`.

### Distribution

`build_dist.py` builds the programs and makes a folder for each in `dist/`:

- **`dist/SpecDrumMX/`:** the program, kits and songs as TZX files, `Manual.pdf`,
  and an `SD/` folder with the program TAP, SD browser, and `.MXK` and `.MXS`
  files. Copy the contents of `SD/` to one folder on the card and keep the
  program TAP and `MXSD.BIN` together.
- **`dist/AmDrumMX/`:** `AmDrumMX.dsk`, a disc of the program with every kit and
  song, `AmDrumMX.cdt`, a tape of the program, the kits and songs as CDT files,
  and `Manual.pdf`.

It then deletes `build/`, which held the files it was made from. Run `build.py`
if you need the listings and symbols.

`python tools/build_manual_pdf.py` makes only the manuals, as
`build/spectrum/Manual.pdf` and `build/cpc/Manual.pdf`.

### Cleaning up

`--clean` deletes what the scripts made instead of building:

```sh
python tools/build.py --clean
python tools/build_dist.py --clean
```

The first deletes `build/` and the second `dist/`, with everything in them, so
keep nothing of your own there. Add `--target` to delete only one program's
folder.

### Docker

The [Dockerfile](Dockerfile) provides Python, sjasmplus 1.24.1 with Lua
support and what the PDF manuals need. From the checkout root, run these
commands in PowerShell or a Linux shell with Docker in Linux container mode.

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

### Releases

Pushing a tag that starts with `v` runs the
[release workflow](.github/workflows/release.yml) in GitHub Actions. It builds
the distribution in the Docker image and makes a draft release with
`SpecDrumMX-<tag>.zip` and `AmDrumMX-<tag>.zip`. Check the draft on GitHub, then
publish it.

```sh
git tag <tag>
git push origin <tag>
```

## Assembly layout

Files include each other by their paths from `src/`.

- `src/common/` is assembled into both programs: `data/` holds songs, patterns
  and undo, `pages/` the editors and `ui/` text, input and the help line.
- `src/spectrum/` and `src/cpc/` hold each machine's own code, from its
  `main.asm`:
  - `platform/` has the memory map and the key macros `common/` uses. Startup is
    there too on the CPC, and in `boot/` on the Spectrum.
  - `engine/` has sample playback, timing, recording and live editing.
  - `pages/` and `ui/` have the machine's keys, the texts that name them, and
    the screen and keyboard routines.
  - `io/` has tape, and disc on the CPC. `src/spectrum/sd/` is the SD browser.

See [LICENSE](LICENSE) for the source license.

## Acknowledgements

These acknowledgements are for the samples in the SDMX drum kit, [kits/Default/SDMX.tzx](kits/Default/SDMX.tzx).

Special thanks to **John Gump** (herodotus) of [Real Music Media](https://www.realmusicmedia.com/) for generously releasing the [Open Source Drum Kit](https://www.kvraudio.com/forum/viewtopic.php?t=277132) into the [public domain](https://www.kvraudio.com/forum/viewtopic.php?t=277132#p3964976).

Additional thanks to the following contributors for generously releasing their samples under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/):

- **[Sam Gossner](https://freesound.org/people/sgossner/)** of [Versilian Studios](https://versilian-studios.com/) for the [acoustic cowbell sample](https://freesound.org/people/sgossner/sounds/375616/) from the VSCO 2 Community Edition.
- **[Joshua Scott](https://freesound.org/people/letztergeist/)** of RJC Studios for the [layered handclap sample](https://freesound.org/people/letztergeist/sounds/653385/) (GOOD CLAP.wav).

Their generosity and contributions to the music-making community have helped make this instrument possible.
