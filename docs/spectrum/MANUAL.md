# SpecDrum MX user manual

New to MX? Start with [Loading](#loading) and
[Make your first beat](#make-your-first-beat). For a key reminder, see the
help lines at the bottom of the screen.

## What SpecDrum MX is

SpecDrum MX is new software for the Cheetah SpecDrum, the drum machine
interface for the ZX Spectrum from 1985. It gives you

- a step grid for programming patterns
- cut, copy and paste within a pattern
- undo and redo in the pattern and song editors
- editing and recording while a pattern plays
- a help line showing the keys for each page
- drum previews on keys `1`–`8` on every page.

MX reads the original SpecDrum's song, kit and voice tapes and saves in the
same formats. To load an MX song tape in Cheetah's SpecDrum software, choose
an unused song number. The original rejects very short songs, including
empty ones.

MX runs on the 48K Spectrum and on the 128K, +2, +2A and +3. It holds
**one song at a time**, up to 2,048 bytes.

## Loading

1. Plug the SpecDrum into the Spectrum's expansion port, with the power off.
   Connect its audio output to your TV, amplifier or mixer.
2. Cue the program tape, or mount `SpecDrumMX.tzx` in an emulator. On a
   48K, type `LOAD ""` and press `ENTER`. On a 128K, +2, +2A or +3,
   choose **Tape Loader** from the menu. Start playback on a cassette
   player.

With a DivMMC you can load it from an SD card instead: see
[SD card page](#sd-card-page).

The main page opens with the SDMX kit and Jungle (`JUNGL`) loaded. Press
`D` to hear it and press `D` again to stop. On a 48K you can stop the tape
as soon as the main page appears.

## Make your first beat

1. On the main page, press `CS+0` (CAPS SHIFT and `0`) and answer `Y` if
   asked to replace the current song. Save it first if you want to keep it.
   Type a name, such as `Beat`, and press `ENTER`.
2. Press `E` to open the song page. On the `+` box, press `A`, type `1`,
   and press `ENTER` then `Y`. This adds a song step and opens pattern 1,
   a bar of sixteen sixteenth-note steps.
3. With the SDMX kit, press `1` to select the kick, then `Q` to put it on
   the first step. Press `2` to select the snare, then `T` for the fifth
   step. Press `P` for the second half of the bar and repeat those hits
   with `1`, `Q`, `2`, `T`. After releasing a drum key, wait about a
   quarter of a second before pressing a grid key.
4. Press `D` to hear the pattern loop, then `D` to stop. Press `SPACE` to
   return to the song page. To play the bar four times, press `R`, type
   `4` and press `ENTER`. Press `SPACE` to return to the main page and
   `D` to hear the song.
5. Save the song from the [tape page](#tape-page) or
   [SD card page](#sd-card-page). Save the kit separately if you changed
   any drums or their names.

## Example songs

These example songs use the built-in SDMX kit. The distribution includes
them as tapes in `songs/` and as `.MXS` files in `SD/SONGS/`.

| Tape | BPM | Rhythm |
|---|---:|---|
| [jungle.tzx](../../songs/jungle.tzx) | 172 | Jungle breakbeat with 13 patterns. Preloaded in the default build as `JUNGL`. |
| [amen.tzx](../../songs/amen.tzx) | 130 | Three-pattern breakbeat, shown as `Amen` in MX. |
| [shuffle.tzx](../../songs/shuffle.tzx) | 104 | Swung eighths on a `1/8T` grid. The hi-hat skips the middle triplet slot, and the fills use all three positions. |
| [house120.tzx](../../songs/house120.tzx) | 120 | Four-on-the-floor kick, backbeat claps and offbeat hats. It also works with the 909 kit. |
| [rock80.tzx](../../songs/rock80.tzx) | 80 | Slow rock backbeat with continuous sixteenth-note hi-hats, syncopated kicks and tom fills. |
| [rock110.tzx](../../songs/rock110.tzx) | 110 | Thirty-six bars of rock with a cowbell riff, choruses that clap on every beat, a halftime section, a sparse breakdown, and an eight-bar build. |
| [bossa.tzx](../../songs/bossa.tzx) | 108 | Sixteen bars with a snare cross-rhythm, a four-bar cowbell feature in patterns 4 and 5, and a sparse breakdown in pattern 6. |
| [hiphop92.tzx](../../songs/hiphop92.tzx) | 92 | Hip-hop beat with claps on 2 and 4, syncopated kicks, and an open-hat accent in the variation. |
| [hhshuf.tzx](../../songs/hhshuf.tzx) | 88 | Shuffled hip-hop with 2:1 sixteenth-note swing on a `1/16T` grid, backbeat claps, and triplet tom fills. |
| [prog7.tzx](../../songs/prog7.tzx) | 126 | Prog rock alternating 7/4 and 4/4 every bar. Patterns 1 and 4 group seven beats as 3+2+2, pattern 2 answers in 4/4, and patterns 3 and 5 fill in 4/4. |

From the main page, press `J` then `L` to load a song tape, or `F` then `L`
to browse for its `.MXS` file on an SD card. Save any song you want to keep
before loading an example. Press `D` to play the loaded song.

## Program structure

A **song step** tells MX which pattern to play and how many times to repeat
it. A **grid step** is a column of drum hits within a pattern. Several song
steps can play the same pattern, so a change to it is heard in every one.

The **File page** manages the song's pattern slots in memory. Use **Tape**
or **SD card** to load or save files. The diagram shows how to move between
pages. While stopped, `SPACE` takes you back the way you came.

![Program structure. J, F and E open Tape, SD Card and Song from the main page. E opens Pattern and F opens File from Song. F opens File from Pattern and K starts recording. SPACE goes back while stopped.](manual/structure.svg)

## Keys

`CS` is CAPS SHIFT and `SS` is SYMBOL SHIFT. `CS+0` means hold CAPS SHIFT
and press 0. `BREAK` is `CS+SPACE`.

These keys are shared across the pages:

| Key | Does |
|---|---|
| `1`–`8` | play a drum. Press several together to hear them together. |
| `D` | start or stop playback. In the SD browser it does nothing. |
| `SPACE` | back to the page you came from while stopped |
| `L` / `ENTER` | slower / faster, while the music plays |
| `O` / `P` | previous / next step, page or slot. Hold to repeat. |
| `BREAK` | also goes back while stopped, or cancels a prompt |

While the music plays, only the drums, `L`, `ENTER` and `D` work,
except on the pattern page, where you can edit while the pattern plays
(see [Editing while it plays](#editing-while-it-plays)).

### The help line

The bottom two lines of the screen are the **help line**. They show the
keys for what you are doing now. Messages such as `No room` appear
there too, and stay until you press a key.

### Typing a number or a name

When a key asks for a number or a name, a flashing `?` appears where the
value goes, and the help line shows the keys:

| Key | Does |
|---|---|
| digits, letters, `SPACE` in names | type. Hold `CS` for capitals. In a name, `SS+M` types `.` and `SS+J` types `-`. |
| `CS+0` | rub out the last character |
| `ENTER` | accept |
| `BREAK` | cancel: nothing changes |

After a digit, a `_` shows that another digit may follow, and a `.` that the
number is full. A number out of range is refused, and the `?` comes back.
As in the original program, typing `0` first also cancels.

**Yes or no:** a question ending in `Y/N` waits for one key. `Y` means yes;
any other key means no.

## Main page

![The main page with Jungle loaded](manual/screen_main.png)

- **SONG** shows the name or `(EMPTY)`.
- **TEMPO** is in beats per minute. **STEPS** counts the entries in
  the song list, **PATTERNS** the filed patterns and **FREE** the bytes
  left for the song.
- **`KIT`:** the names of the 8 drums of the kit.
- **Header:** the machine (`48K` or `128K`), and `PLAY` while a song plays
  or `SYNC` when SYNCRO is on.

| Key | Does |
|---|---|
| `D` | play the song from the start, or stop it. It also stops at the end. The tempo you leave it at with `L` and `ENTER` stays as the song's tempo. |
| `T` | the song's tempo, 1–999 BPM |
| `N` | name the song (up to 5 characters) |
| `E` | edit the song, or answer `Create a song? Y/N` if memory is empty |
| `S` | turn SYNCRO on or off (see below) |
| `J` | the [tape page](#tape-page) |
| `F` | the [SD card page](#sd-card-page) |
| `C` | clean up the song, after `Clean up the song? Y/N` (see below) |
| `R` | rename a drum: press its number (`1`–`8`), then type a name of up to 7 characters |
| `CS+0` | start a new song, after `New song: lose this one? Y/N`, and name it (see below) |

**SYNCRO.** With SYNCRO off, the Spectrum sets the tempo and sends one MIC
pulse per timing division, which another SpecDrum can follow. A timing
division is the song's smallest clock unit. A grid step can span several
divisions. With SYNCRO on, press `D` to follow pulses at the EAR socket.
Each incoming pulse advances one division and sets the pace in place of the
tempo keys. If there are no pulses, MX waits until they arrive or you press
`D` again. Drum previews still play at once.

**New song.** `CS+0` empties the song in memory, so save it first if you
want to keep it. MX then makes a new song and asks for its name; `ENTER` or
`BREAK` there leaves it as `Song.`. The kit isn't changed. Press `E` to start
adding steps.

**Clean up.** `C` makes a finished song smaller. It erases every pattern
that no step of the song plays, renumbers the rest 1, 2, 3… and lowers the
song's resolution where possible. The song sounds the same, but the erased
patterns are gone and it can't be undone. Don't use it while you still have
spare patterns you want to keep.

**Drum names.** A name you give a drum with `R` also appears on the pattern
page, and is saved with the kit or the drum.

After playing a drum, wait about a quarter of a second after you let go of
its key: any other key pressed sooner is ignored.

![RCK36 loaded from tape, with 28 steps and 23 patterns](manual/screen_main_loaded.png)

![The main page asking for the tempo: a flashing ? in the TEMPO line, and the input keys on the help line](manual/screen_main_tempo_input.png)

Messages on the main page:

| Message | When |
|---|---|
| `This song is empty` | `D`, `N`, `T` or `C` with no song |
| `The song has no steps` | `D` on a song with nothing in its song list |
| `Song cleaned up` | after `C` |
| `No SD card` | `F` when there was no DivMMC with esxDOS when MX started |

## Tape page

Songs, song dumps, kits and voices on tape. Press `J` on the main page to
come here, and `SPACE` to go back.

![The tape page](manual/screen_tape.png)

**Save your work before loading.** Both `L` and `SS+L` replace the song
without asking. You can stop the search with `SPACE` and keep the current
song until a matching header arrives. Once it arrives, a failed load leaves
memory empty. A checksum warning means MX kept the data.

`FILTER` is the name that `L` looks for. `(ANY)` takes the next song.

| Key | Does |
|---|---|
| `D` | play the song from the start or stop it |
| `L` | load the next song matching the filter |
| `S` | save the song |
| `SS+L` | load the first song of a dump, ignoring the filter. The tape stops before the next song. |
| `K` | load a kit |
| `SS+K` | save the kit |
| `V` | load a voice: asks which drum (1–8) it replaces |
| `SS+V` | save a voice: asks which drum (1–8) |
| `N` | the name filter (up to 5 characters). `ENTER` with nothing typed sets it back to any song. |
| `SPACE` | back to the main page |

**Loading.** Cue the song, kit or voice tape and start it when the help line
says `Play the tape`. For `L`, the filter must match the saved song name,
including capitals. Leave it at `(ANY)` to take the next song.

**Saving a song.** From the main page, press `J` then `S`. The help line
says `Start the tape recording, then` / `any
key  BREAK CANCEL`. Start the recorder, then press a key: the save starts
when you let go of it, so the start of the recording isn't lost. While it
saves, the help line says `Saving`. Wait for `Song saved` before stopping
the recorder. Use `SS+K` to save the kit or `SS+V` to save just one drum.

`SPACE` stops the tape at any time. Afterwards the help line says what
happened:

| Message | Means |
|---|---|
| `Song loaded`, `Song saved` | the song was loaded or saved |
| `Kit loaded`, `Kit saved`, `Voice 5 loaded`, `Voice 2 saved` | a kit or voice was loaded or saved |
| `Checksum error: data kept` | the data loaded, but the tape had an error in it. Check what loaded. |
| `Tape error: load failed` | nothing could be loaded |
| `Tape stopped` | `SPACE` stopped the tape |
| `No room` | the song is larger than 2,048 bytes |
| `Damaged song: not loaded` | the song on the tape isn't a valid song |
| `Wrong group: use voice 5-6` | the voice on the tape is for another group of drums: load it into one of the voices named |
| `This song is empty` | `S` on an empty song |

## SD card page

With a DivMMC interface and esxDOS (0.9.0 is best; 0.8.8 and 0.8.9 also
work, see [below](#older-versions-of-esxdos)), MX loads and saves
songs, kits and single drums as files. Press `F` on the main page to come
here, and `SPACE` to go back.

![The SD card page](manual/screen_sd_card.png)

**Setting up the card.** Copy everything in the `SD` folder into one folder on
the card: any folder will do, such as `/AUDIO/SDMX`. `SpecDrumMX.tap` and
`MXSD.BIN` must stay together. `MXSD.BIN` is the file
browser, and it works only with the copy of MX it was made with, so replace
both together. To start MX, choose `SpecDrumMX.tap` in the DivMMC's NMI
browser. Or in BASIC, type `.cd /AUDIO/SDMX`, `.tapein SpecDrumMX.tap` and
`LOAD ""`. (esxDOS 0.8.8 and 0.8.9 show a short name, such as
`SPECDR~1.TAP`: use that.) MX looks for `MXSD.BIN` in the folder that was current when it
started.

Most of the keys are the same as on the tape page. Loading and saving both
open the file browser, which shows folders and one kind of file:

| Key | Shows |
|---|---|
| `L` or `S` | songs (`.MXS`) |
| `K` or `SS+K` | kits (`.MXK`) |
| `V` or `SS+V` | drums (`.MXD`): asks which drum (1–8), then shows those that fit it |

`D` starts or stops the song on the SD card page. In the browser, `ENTER`
loads and `S` saves, whichever key opened it. To save a song from the main
page, press `F`, then `S` to open the song browser. Open the destination
folder, press `S` again, type a filename and press `ENTER`. The filename
and the five-character song name inside the file can be different.

![The SD browser open for songs](manual/screen_sd_browser.png)

| Key | Does |
|---|---|
| `O` / `P` | move up / down |
| `ENTER` | open the folder, or load the file. `/..` is the folder above. |
| `S` | save the song, the kit or the selected drum here. Type up to 8 characters and let MX add the extension. |
| `SPACE` | back to the SD card page |

**Save your work before loading:** a song or a kit replaces the one in
memory without asking. MX remembers the folder until you change it.

A drum fits any voice of the same length: 1, 5 and 6 are short, and 2, 3, 4, 7
and 8 are long. The file holds the drum's name, so you can call the file
what you like. The original program can't read these files: use tape to give
it your songs and kits.

| Message | Means |
|---|---|
| `No SD card` | MX found no esxDOS when it started |
| `MXSD.BIN missing or wrong` | the file isn't in the folder MX was started from, or belongs to another copy of MX |
| `That file exists` | press a key, then type another name: MX never replaces a file |
| `SD card error` | the card couldn't be read, or it is full. A save that fails leaves the song and kit as they were, and deletes what it had written. A song load that fails part of the way leaves no song in memory. |
| `SD card error: partly loaded` | some of the kit or drum had already loaded. Load it again. |
| `SD card error. Delete NAME.MXS` | the save failed, and its unfinished file is still on the card |
| `Damaged file: not loaded` | the file isn't a valid song, kit or drum |
| `No room` | the song is larger than 2,048 bytes |

### Sharing files with AmDrum MX

The CPC version uses the same `.MXS` songs, `.MXK` kits and `.MXD` drums.
When sharing a song that uses a custom kit, send both files. A CPC disc
needs them as binaries with AMSDOS headers. To bring them back to the
Spectrum SD card, extract the file data without the headers or disc padding.

### Older versions of esxDOS

MX does the same on esxDOS 0.8.8, 0.8.9 and 0.9.0, but the older two have
limits of their own:

| Version | What to know |
|---|---|
| 0.8.8 and 0.8.9 | File names are shown in the short form, such as `ASONGW~1.MXS`. 0.9.0 shows long names. |
| 0.8.8 and 0.8.9 | Don't fill the card. 0.8.8 can damage the card's top folder when the card is full (its makers fixed that in 0.8.9), and 0.8.9 can still write in the wrong place after the card has been full. |
| 0.8.8 | On a 128K, typed commands such as `.cd` and `.tapein` may not work at first. Start MX from the NMI browser, or give an esxDOS BASIC command first. |
| 0.8.8 | Attaching a `.tap` file can make the Spectrum unstable (also fixed in 0.8.9). |

If you can, update to 0.9.0. Follow the instructions that come with it: the
`SYS` folder on the card and the version in the DivMMC must match.

## Song page

A song is a list of steps. Each step plays one pattern a number of times.
The song page shows the steps as a row of boxes: the pattern number over
its repeats. For example, pattern 3 over `x4` plays pattern 3 four times
before the song moves on.

![Jungle's steps 5 to 10 with step 8 selected](manual/screen_song.png)

The selected box is inverse. `<` and `>` show that there are more steps
that way. After the last step is an empty `+` box, for adding a step at the
end. Below the boxes, MX shows the selected pattern's grid step length,
total number of grid steps and beats per bar.

| Key | Does |
|---|---|
| `O` / `P` | select the step to the left / right |
| `E` | edit the selected step's pattern on the pattern page |
| `N` | the pattern the step plays (1–64). On the `+` box, add a step. |
| `R` | how many times the step repeats (1–255) |
| `A` | add a step after the selected one: asks for its pattern |
| `CS+A` | add a step before the selected one: asks for its pattern |
| `CS+0` | delete the selected step. Its pattern stays available. |
| `Z` | undo the last edit (up to 3, until you leave the page) |
| `SS+Z` | redo the last edit undone |
| `D` | play the song from the selected step (from step 1 on the `+` box) or stop it |
| `F` | the file page |
| `SPACE` | back to the main page |

Giving a step a pattern that doesn't exist asks `Pattern n is empty.
Create it? Y/N`. `Y` creates the pattern, with the step length, length and
beats per bar of the step before, and opens it on the pattern page.
For the first step it takes the format of the first filed pattern. With
no patterns filed, the new pattern has sixteen 1/16 steps in 4/4.

## Pattern page

A grid of the 8 drums by 8 steps, like a drum machine's step buttons.

![Jungle pattern 1, page 1 of 2, with HIHAT C selected](manual/screen_pattern.png)

![The pattern page, with its parts named](manual/pattern_display.svg)

- **The drums** are in three groups: drum 1, drums 2–4 and drums 5–8. MX
  plays up to one drum from each group at a time. For example, putting drum 3 on
  a step that has drum 2 replaces drum 2. Drum 1 and any drum from 5–8 can
  still play on that step.
- **The selected drum's** name is inverse. `1`–`8` select a drum and play
  it. If you tap several drums in quick succession, the highlight moves
  to the last one about a quarter of a second after you release the keys.
- **The steps.** `Q` `W` `E` `R` `T` `Y` `U` `I`, the keys under the grid,
  turn the selected drum on or off on the 8 steps of the page. A solid
  block is a hit; a dot is an empty step. `O` / `P` show the previous / next
  8 steps.
- **The markings** show where bars and beats fall: a bar line and the bar's
  number on the ruler where a bar starts, a beat tick and a dot where a
  beat starts. `M` hides them.
- **The header** shows the pattern number, the song, the pattern tempo and
  `PLAY` or `REC`; below it, the step length, the length in steps, the
  beats per bar and the page.

Each pattern has its own **step length**: a quarter note (a beat), an
eighth, a sixteenth or a thirty-second, straight or triplet (`1/8T`).
`G` changes the length and `H` switches between straight and triplet.
For a finer grid on just this pattern, press `G` until `1/8` changes
to `1/16`. You can now put a hit halfway between two eighth notes.
The hits keep their timing. If a finer grid needs more memory, the help
line shows the bytes left or explains why the change was refused.

![The pattern page with triplet steps and a pattern that ends part of the way through a step](manual/pattern_marks.svg)

- An **outline block** is an off-grid hit: the drum sounds inside the
  step, but not at its start. This happens when a pattern was made with a
  finer step length. Toggling the step off clears it; toggling it on
  writes the drum at the start of the step.
- When a pattern ends part of the way through a step, an **end mark**
  follows that step, and the steps after it are blank.

**Pattern tempo.** The pattern page plays at its own tempo, so you can try
a pattern faster or slower without changing the song. It starts at 125 BPM
and isn't saved with songs. `L` / `ENTER` change it while the pattern
plays. Press `J` to hear the pattern at the song's tempo, or `SS+J` to use
the pattern tempo for the song.

**Undo.** The song and pattern editors keep up to three edits for the
current visit. If MX says `Too big to undo`, the edit has already been made.
Save a copy before a large edit you might want to reverse.

Hold `CS` or `SS` while the pattern is stopped, and the help line shows the
keys that go with it.

| Key | Does |
|---|---|
| `1`–`8` | select the drum and play it |
| `Q`–`I` | turn the selected drum on / off on steps 1–8 of the page |
| `O` / `P` | the previous / next 8 steps |
| `G` | step length: 1/4, 1/8, 1/16, 1/32 |
| `H` | straight / triplet |
| `M` | markings shown / hidden |
| `N` | set the pattern's length, from 2 up to 32 grid steps, depending on the grid. Shortening asks for confirmation if it would cut off hits. |
| `B` | set beats per bar (1–32). This moves the bar markings without resizing the pattern. |
| `A` | fill: asks for a drum (`1`–`8`), then `Q` every step, `W` every beat or `E` every bar |
| `S` | SHIFT: move the whole pattern one step to the left; the first step goes to the end |
| `SS+S` | shift only the selected drum one step to the left. Where it lands on another drum of its group (2–4 or 5–8), it replaces it; `Z` brings that back. |
| `CS+9` | insert a step: then `Q`–`I` for where (before that step of the page) |
| `CS+0` | delete a step: then `Q`–`I` for which |
| `C` | copy steps: then `Q`–`I` for the first (or `A` for all), then `Q`–`I` for the last |
| `X` | cut: the same, then the steps' hits are cleared (the length stays) |
| `V` | paste: then `Q`–`I` for where the copy starts; it writes over the steps from there, and the pattern grows if it runs past the end |
| `Z` | undo the last edit (up to 3, until you leave the page) |
| `SS+Z` | redo the last edit undone |
| `J` | the pattern tempo = the song's tempo |
| `SS+J` | the song's tempo = the pattern tempo |
| `D` | play the pattern over and over with live editing, or stop it |
| `K` | realtime record on / off |
| `F` | the file page |
| `SPACE` | back to the page you came from |

### Editing while it plays

`D` plays the pattern over and over, and the page goes on working:

- `1`–`8` select a drum and play it, and `Q`–`I` turn it on or off on
  the page's steps. You hear the change the next time the loop comes
  round, and the grid shows it at once.
- The step that is playing is marked under the grid, when the steps are
  long enough for the mark to keep up (at very fast tempos it is left off).
- `L` / `ENTER` change the pattern tempo.
- Any other key of the page (`O` / `P`, `G`, `A`, `V`, `Z` and the rest)
  holds the music for a moment while it does its job (about 30 ms for
  `O` / `P`), then the music carries on exactly where it was. After an
  edit that changes the pattern's length or step length, it carries on
  from the start of the step it had reached, and the drums still sounding
  ring on.
- Everything you change while the music plays is **one undo step**, so `Z`
  takes it all back. Press `0` to close the undo step and start another
  without stopping.
- `D` stops. `K` switches to realtime recording at the current position.
  `F` opens the file page.

Under SYNCRO, or at a tempo too fast for live editing, the help line says
`NO LIVE EDITS`. `K` starts recording when the pattern tempo is slow enough.

### Realtime record

Play the drums in time while the pattern loops, and they are written on the
grid. Press `K` on the pattern page to start or join the pattern already
playing. `REC` shows in the header and the border turns red during the take.

![Jungle pattern 1 during a take, with REC in the header](manual/screen_pattern_record.png)

You'll hear a recorded hit the next time the loop comes round. The grid
refreshes when you turn a page, commit or end the take.

Recording uses the pattern tempo, ignores the EAR clock and sends no MIC
pulses. The SYNCRO setting is unchanged for playback.

| Key | Does |
|---|---|
| `1`–`8` | play the drum and write it on the nearest step |
| `9`, held | erase the last drum you played wherever the loop passes |
| `O` / `P` | previous / next grid page. Playback briefly pauses and resumes at the same position. |
| `L` / `ENTER` | slower / faster |
| `0` | close the undo step: what you recorded so far is one step, and recording goes on |
| `K` | stop recording and continue playback |
| `D` | stop recording and playback |

## File page

A song has 64 pattern slots. The file page shows them all: the numbers of
the patterns there are, and `--` for empty slots. Reach it with `F` from
the song page or the pattern page.

![Jungle's patterns 1 to 13 with slot 3 selected and its format below](manual/screen_file.png)

| Key | Does |
|---|---|
| `O` / `P` | the previous / next slot |
| `N` | select a slot by number (1–64) |
| `E` | open the selected pattern on the pattern page. On an empty slot it asks `Create it? Y/N`. |
| `C` | copy the selected pattern to another number. A pattern already there is replaced, after `Y/N`. |
| `CS+0` | erase the selected pattern, after `Y/N`. The song's steps that play it are removed. |
| `D` | loop the selected pattern at the pattern tempo or stop it. An empty slot shows a message. |
| `SPACE` | back |

Edits apply to the filed pattern as soon as you make them. To try a
variation, copy the pattern to an empty slot with `C`, select the copy
with `N` and press `E`. To use it in the song, assign that slot number
to a song step with `N` on the song page.

Copying over a slot affects every song step that plays it. Save the song
before copying over or erasing patterns you may want back. Those actions
clear the undo history. If you erase the pattern you were editing,
`SPACE` takes you straight back to the song.
