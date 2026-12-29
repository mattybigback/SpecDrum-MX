# AmDrum MX user manual

New to MX? Start with [Loading](#loading) and
[Make your first beat](#make-your-first-beat). For a key reminder, see the
help lines at the bottom of the screen.

## What AmDrum MX is

AmDrum MX is new software for the Cheetah AmDrum, the drum machine interface
for the Amstrad CPC from 1986. It can also play through a Digiblaster, the
sound converter for the printer port. It gives you

- a step grid for programming patterns
- cut, copy and paste within a pattern
- undo and redo in the pattern and song editors
- editing and recording while the pattern plays
- a help line showing the keys for each page
- drum previews on keys `1`–`8` on every page.

AmDrum MX and SpecDrum MX use the same song, kit and drum data. A song saved
on either machine plays at the same tempo on the other. See
[Sharing files with SpecDrum MX](#sharing-files-with-specdrum-mx).

MX is for the CPC 464, with tape or a disc drive, and is designed for a green
monitor: nothing on the screen depends on colour. It holds **one song at a
time**, up to 2,048 bytes.

It has been tested in emulators, not yet on a real CPC.

### Songs from Cheetah's AmDrum program

MX can't load the files of Cheetah's own AmDrum program. If you type a song in
from there, two things differ, because MX plays at the SpecDrum's speed:

- **Tempo:** at the same tempo setting it plays about 3% faster. A song at 125
  BPM plays at about 129. Set the tempo 3% lower to match.
- **Pitch:** drums sound about half a semitone higher.

## Loading

1. Plug the AmDrum into the CPC's expansion port, or the Digiblaster into the
   printer port, with the power off. Connect its audio output to your TV,
   amplifier or mixer.
2. Load the program from disc or tape, as below.
3. For a Digiblaster, press `O` on the main page: MX starts with its output set
   to the AmDrum.

**From disc.** Put the program disc in drive A and type `RUN"MX`, then press
`RETURN`. In an emulator, mount `AmDrumMX.dsk`.

**From tape.** Rewind the program tape. In an emulator, mount
`AmDrumMX.cdt`. If the CPC has a disc drive, type `|TAPE` and press
`RETURN` first (`|` is `SHIFT+@`). Then type `RUN"!`, press `RETURN` and
start the tape.

The program loads first, then the SDMX kit and the song Jungle, while the
screen says `Loading...`. From tape that takes about five minutes. The program
starts on the main page. If it says `No kit loaded` or `No song loaded`, load
one from the [tape page](#tape-page) or the [disc page](#disc-page).
Once the kit and song are loaded, press `SPACE` to hear Jungle and press it
again to stop.

## Make your first beat

1. On the main page, press `DEL` and answer `Y` if asked to replace the
   current song. Save it first if you want to keep it. Type a name, such
   as `Beat`, and press `RETURN`.
2. Press `E` to open the song page. On the `+` box, press `A`, type `1`,
   and press `RETURN` then `Y`. This adds a song step and opens pattern 1,
   a bar of sixteen sixteenth-note steps.
3. With the SDMX kit, press `1` to select the kick, then `Q` to put it on
   the first step. Press `2` to select the snare, then `T` for the fifth
   step. Press `→` for the second half of the bar and repeat those hits
   with `1`, `Q`, `2`, `T`. After releasing a drum key, wait about a
   quarter of a second before pressing a grid key.
4. Press `SPACE` to hear the pattern loop, then `SPACE` to stop. Press
   `ESC` to return to the song page. To play the bar four times, press
   `R`, type `4` and press `RETURN`. Press `ESC` to return to the main
   page and `SPACE` to hear the song.
5. Save the song from the [tape page](#tape-page) or
   [disc page](#disc-page). Save the kit separately if you changed any
   drums or their names.

## Example songs

These example songs use the built-in SDMX kit. They are all on the disc with
the program, and the distribution also has each one as a tape in `songs/`.

| Disc file | Tape | BPM | Rhythm |
|---|---|---:|---|
| `JUNGLE` | `jungle.cdt` | 172 | Jungle breakbeat with 13 patterns. Loads with the program, as `JUNGL`. |
| `AMEN` | `amen.cdt` | 130 | Three-pattern breakbeat, shown as `Amen` in MX. |
| `SHUFFLE` | `shuffle.cdt` | 104 | Swung eighths on a `1/8T` grid. The hi-hat skips the middle triplet slot, and the fills use all three positions. |
| `HOUSE120` | `house120.cdt` | 120 | Four-on-the-floor kick, backbeat claps and offbeat hats. It also works with the 909 kit. |
| `ROCK80` | `rock80.cdt` | 80 | Slow rock backbeat with continuous sixteenth-note hi-hats, syncopated kicks and tom fills. |
| `ROCK110` | `rock110.cdt` | 110 | Thirty-six bars of rock with a cowbell riff, choruses that clap on every beat, a halftime section, a sparse breakdown, and an eight-bar build. |
| `BOSSA` | `bossa.cdt` | 108 | Sixteen bars with a snare cross-rhythm, a four-bar cowbell feature in patterns 4 and 5, and a sparse breakdown in pattern 6. |
| `HIPHOP92` | `hiphop92.cdt` | 92 | Hip-hop beat with claps on 2 and 4, syncopated kicks, and an open-hat accent in the variation. |
| `HHSHUF` | `hhshuf.cdt` | 88 | Shuffled hip-hop with 2:1 sixteenth-note swing on a `1/16T` grid, backbeat claps, and triplet tom fills. |
| `PROG7` | `prog7.cdt` | 126 | Prog rock alternating 7/4 and 4/4 every bar. Patterns 1 and 4 group seven beats as 3+2+2, pattern 2 answers in 4/4, and patterns 3 and 5 fill in 4/4. |

From the main page, press `F` then `L` to choose a song from the disc, or `J`
then `L` to load a song tape. Save any song you want to keep before loading
an example. Press `SPACE` to play the loaded song.

The disc also has two more kits, `707KIT` and `909KIT`. Press `F` then `K` to
choose one.

## Program structure

A **song step** tells MX which pattern to play and how many times to repeat
it. A **grid step** is a column of drum hits within a pattern. Several song
steps can play the same pattern, so a change to it is heard in every one.

The **File page** manages the song's pattern slots in memory. Use **Tape**
or **Disc** to load or save files. The diagram shows how to move between
pages. While stopped, `ESC` takes you back the way you came.

![Program structure. J, F and E open Tape, Disc and Song from the main page. E opens Pattern and F opens File from Song. F opens File from Pattern and K starts recording. ESC goes back.](manual/structure.svg)

## Keys

`SHIFT+DEL` means hold `SHIFT` and press `DEL`. MX doesn't use `CTRL`, `COPY`,
`CLR` or `TAB`. The keypad's `ENTER` does what `RETURN` does.

These keys are shared across the pages:

| Key | Does |
|---|---|
| `1`–`8`, or `f1`–`f8` on the keypad | play a drum. Press several together to hear them together. |
| `SPACE` | start or stop playback. In the disc browser it does nothing. |
| `ESC` | back to the page you came from, or cancel a prompt |
| `RETURN` | edit or open, as `E` does, on every page but the pattern page |
| `←` / `→` | previous / next step, page or slot. Hold to repeat. |
| `↓` / `↑` | slower / faster, while the music plays |

While a song plays, only the drums, `↓`, `↑` and `SPACE` work. On the pattern
page you can edit while the pattern plays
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
| digits, letters, `SPACE`, `.` and `-` in names | type. Hold `SHIFT` for capitals. |
| `DEL` | rub out the last character |
| `RETURN` | accept |
| `ESC` | cancel: nothing changes |

After a digit, a `_` shows that another digit may follow, and a `.` that the
number is full. A number out of range is refused, and the `?` comes back.
Typing `0` first also cancels.

**Yes or no:** a question ending in `Y/N` waits for one key. `Y` means yes;
any other key means no.

## Main page

![The main page with Jungle loaded](manual/screen_main.png)

- **SONG** shows the name or `(EMPTY)`.
- **TEMPO** is in beats per minute. **STEPS** counts the entries in
  the song list, **PATTERNS** the filed patterns and **FREE** the bytes
  left for the song.
- **OUTPUT** is where the sound goes: `AMDRUM` or `DIGIBLASTER`.
- **`KIT`:** the names of the 8 drums of the kit.
- **Header:** `PLAY` while a song plays.

| Key | Does |
|---|---|
| `SPACE` | play the song from the start, or stop it. It also stops at the end. The tempo you leave it at with `↓` and `↑` stays as the song's tempo. |
| `T` | the song's tempo, 1–999 BPM |
| `N` | name the song (up to 5 characters) |
| `E` or `RETURN` | edit the song, or answer `Create a song? Y/N` if memory is empty |
| `O` | the output: AmDrum or Digiblaster |
| `J` | the [tape page](#tape-page) |
| `F` | the [disc page](#disc-page) |
| `C` | clean up the song, after `Clean up the song? Y/N` (see below) |
| `R` | rename a drum: press its number (`1`–`8`), then type a name of up to 7 characters |
| `DEL` | start a new song, after `New song: lose this one? Y/N`, and name it (see below) |

**Output.** Choose the one you have plugged in. With the wrong one chosen you
hear nothing. MX goes back to the AmDrum each time it is loaded.

**New song.** `DEL` empties the song in memory, so save it first if you
want to keep it. MX then makes a new song and asks for its name; `RETURN` or
`ESC` there leaves it as `Song.`. The kit isn't changed. Press `E` to start
adding steps.

**Clean up.** `C` makes a finished song smaller. It erases every pattern
that no step of the song plays, renumbers the rest 1, 2, 3… and lowers the
song's resolution where possible. The song sounds the same, but the erased
patterns are gone and it can't be undone. Don't use it while you still have
spare patterns you want to keep.

**Drum names.** A name you give a drum with `R` also appears on the pattern
page, and is saved with the kit or the drum.

After playing a drum, wait about a quarter of a second after you let go of
its key: any other key tapped sooner is missed.

![RCK36 loaded from disc, with 28 steps and 23 patterns](manual/screen_main_loaded.png)

![The main page asking for the tempo: a flashing ? in the TEMPO line, and the input keys on the help line](manual/screen_main_tempo_input.png)

Messages on the main page:

| Message | When |
|---|---|
| `This song is empty` | `SPACE`, `N`, `T` or `C` with no song |
| `The song has no steps` | `SPACE` on a song with nothing in its song list |
| `Song cleaned up` | after `C` |

## Tape page

Songs, song dumps, kits and voices on tape. Press `J` on the main page to
come here, and `ESC` to go back.

![The tape page](manual/screen_tape.png)

**Save your work before loading.** Both `L` and `SHIFT+L` replace the song
without asking. MX keeps the song in memory until a matching song file
passes the header and size checks. If you stop with `ESC` after the new
song starts loading into memory, MX leaves the song empty.

`FILTER` is the name that `L` looks for. `(ANY)` takes the next song.

| Key | Does |
|---|---|
| `SPACE` | play the song from the start or stop it |
| `L` | load the next single-song file matching the filter |
| `S` | save the song as its own tape file |
| `SHIFT+L` | load the first song in the next song file, ignoring the filter. Use this for a dump that holds several songs in one file. |
| `K` | load a kit |
| `SHIFT+K` | save the kit |
| `V` | load a voice: asks which drum (1–8) it replaces |
| `SHIFT+V` | save a voice: asks which drum (1–8) |
| `N` | the name filter (up to 5 characters). `RETURN` with nothing typed sets it back to any song. |
| `ESC` | back to the main page |

**Loading.** Cue the song, kit or voice tape and start it when the help line
says `Play the tape`. MX skips files of other kinds. For `L`, the filter
matches the five-character song name inside the file, including capitals.
Leave it at `(ANY)` to accept any song name.

**Saving a song.** From the main page, press `J` then `S`. The help line
says `Start the tape recording, then` / `any
key  ESC CANCEL`. Start the recorder, then press a key: the save starts
when you let go of it, so the start of the recording isn't lost. While it
saves, the help line says `Saving`. Wait for `Song saved` before stopping
the recorder. Use `SHIFT+K` to save the kit or `SHIFT+V` to save just one
drum. A kit takes about four minutes.

**Stopping.** `ESC` stops the tape. The CPC looks at the key only while the tape
is running, so hold it until the tape stops.

**Read errors.** If part of a tape can't be read, the CPC goes on waiting for
that part. Wind the tape back a little and play it again, or press `ESC` to give
up.

A voice fits any drum of the same length: 1, 5 and 6 are short, and 2, 3, 4, 7
and 8 are long.

Afterwards the help line says what happened:

| Message | Means |
|---|---|
| `Song loaded`, `Song saved` | the song was loaded or saved |
| `Kit loaded`, `Kit saved`, `Voice 5 loaded`, `Voice 2 saved` | a kit or voice was loaded or saved |
| `Tape stopped` | `ESC` stopped the tape. If that was part of the way through a kit or a voice, load it again: some of its sound has already changed. |
| `Tape error` | the tape couldn't be read or written |
| `No room` | the song is larger than 2,048 bytes |
| `Damaged song: not loaded` | the song on the tape isn't a valid song |
| `Wrong length: use voice 1 or 5-6` | the voice on the tape is for drums of the other length: load it into one of those named |
| `This song is empty` | `S` with no song |

## Disc page

With a disc drive, MX loads and saves songs, kits and single drums as files on
ordinary AMSDOS discs. Press `F` on the main page to come here, and `ESC` to go
back. It works however you loaded MX.

![The disc page](manual/screen_disc.png)

Most of the keys are the same as on the tape page. Loading and saving both
open the file browser, which shows one kind of file:

| Key | Shows |
|---|---|
| `L` or `S` | songs (`.MXS`) |
| `K` or `SHIFT+K` | kits (`.MXK`) |
| `V` or `SHIFT+V` | drums (`.MXD`): asks which drum (1–8), then shows those that fit it |

`SPACE` starts or stops the song on the disc page. In the browser, `RETURN`
loads and `S` saves, whichever key opened it. To save a song from the main
page, press `F`, then `S` to open the song browser. Press `S` again, type
a filename and press `RETURN`. The filename and the five-character song
name inside the file can be different.

![The disc browser open for songs](manual/screen_disc_browser.png)

| Key | Does |
|---|---|
| `↑` / `↓` | move up / down. The list goes on past the bottom of the screen if there are more files. |
| `RETURN` | load the file |
| `S` | save the song, the kit or the selected drum here. Type up to 8 characters and let MX add the extension. |
| `ESC` | back to the disc page |

**Save your work before loading:** a song or a kit replaces the one in
memory without asking.

To use another disc, change it on the disc page, before you open the browser.

A drum fits any voice of the same length: 1, 5 and 6 are short, and 2, 3, 4, 7
and 8 are long. The file holds the drum's name, so you can call the file
what you like.

The screen is drawn again after every load and save, and a line of dots may
show in the meantime: the CPC uses part of the screen's memory while it loads.

| Message | Means |
|---|---|
| `Song loaded`, `Kit saved` and so on | the file was loaded or saved |
| `No disc drive` | there was no disc drive when MX started |
| `Nothing to save` | there is no song in memory |
| `That file exists` | press a key, then type another name: MX never replaces a file |
| `Disc error` | the disc couldn't be read or written, or it is full, or there is none in the drive. After a song load that fails part of the way, no song is left in memory. |
| `Disc error: partly loaded` | some of the kit or drum had already loaded. Load it again. |
| `Damaged file: not loaded` | the file isn't a valid song, kit or drum |
| `No room` | the song is larger than 2,048 bytes |

### Sharing files with SpecDrum MX

Use the loose MX files to move data between the two versions. `.MXS` holds
a song, `.MXK` holds the kit, and `.MXD` holds one drum. Take the song and
kit together if the song uses a custom kit.

For an Amstrad disc image, import the files as binaries with AMSDOS headers.
In the other direction, extract the binary payloads without the AMSDOS
headers or disc padding and copy them to the Spectrum SD card. AmDrum MX
also reads the same data in CPC tape files on a `.cdt` image. Use a
conversion tool to transfer data carried on a Spectrum `.tzx` tape.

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
| `←` / `→` | select the step to the left / right |
| `E` or `RETURN` | edit the selected step's pattern on the pattern page |
| `N` | the pattern the step plays (1–64). On the `+` box, add a step. |
| `R` | how many times the step repeats (1–255) |
| `A` | add a step after the selected one: asks for its pattern |
| `SHIFT+A` or `SHIFT+DEL` | add a step before the selected one: asks for its pattern |
| `DEL` | delete the selected step. Its pattern stays available. |
| `Z` | undo the last edit (up to 3, until you leave the page) |
| `SHIFT+Z` | redo the last edit undone |
| `SPACE` | play the song from the selected step (from step 1 on the `+` box) or stop it |
| `F` | the file page |
| `ESC` | back to the main page |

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
  it, and `↑` / `↓` select the one above or below without playing it. If you
  tap several drums in quick succession, the highlight moves to the last one
  about a quarter of a second after you release the keys.
- **The steps.** `Q` `W` `E` `R` `T` `Y` `U` `I`, the keys under the grid,
  turn the selected drum on or off on the 8 steps of the page. A solid
  block is a hit; a dot is an empty step. `←` / `→` show the previous / next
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
and isn't saved with songs. `↓` / `↑` change it while the pattern
plays. Press `J` to hear the pattern at the song's tempo, or `SHIFT+J` to
use the pattern tempo for the song.

**Undo.** The song and pattern editors keep up to three edits for the
current visit. If MX says `Too big to undo`, the edit has already been made.
Save a copy before a large edit you might want to reverse.

Hold `SHIFT` while the pattern is stopped, and the help line shows the
keys that go with it.

| Key | Does |
|---|---|
| `1`–`8` | select the drum and play it |
| `↑` / `↓` | select the drum above / below, while stopped |
| `Q`–`I` | turn the selected drum on / off on steps 1–8 of the page |
| `←` / `→` | the previous / next 8 steps |
| `G` | step length: 1/4, 1/8, 1/16, 1/32 |
| `H` | straight / triplet |
| `M` | markings shown / hidden |
| `N` | set the pattern's length, from 2 up to 32 grid steps, depending on the grid. Shortening asks for confirmation if it would cut off hits. |
| `B` | set beats per bar (1–32). This moves the bar markings without resizing the pattern. |
| `A` | fill: asks for a drum (`1`–`8`), then `Q` every step, `W` every beat or `E` every bar |
| `S` | shift: move the whole pattern one step to the left; the first step goes to the end |
| `SHIFT+S` | shift only the selected drum one step to the left. Where it lands on another drum of its group (2–4 or 5–8), it replaces it; `Z` brings that back. |
| `SHIFT+DEL` | insert a step: then `Q`–`I` for where (before that step of the page) |
| `DEL` | delete a step: then `Q`–`I` for which |
| `C` | copy steps: then `Q`–`I` for the first (or `A` for all), then `Q`–`I` for the last |
| `X` | cut: the same, then the steps' hits are cleared (the length stays) |
| `V` | paste: then `Q`–`I` for where the copy starts; it writes over the steps from there, and the pattern grows if it runs past the end |
| `Z` | undo the last edit (up to 3, until you leave the page) |
| `SHIFT+Z` | redo the last edit undone |
| `J` | the pattern tempo = the song's tempo |
| `SHIFT+J` | the song's tempo = the pattern tempo |
| `SPACE` | play the pattern over and over with live editing, or stop it |
| `K` | realtime record on / off |
| `F` | the file page |
| `ESC` | back to the page you came from |

Here `E` is the key for step 3, so `RETURN` does nothing.

### Editing while it plays

`SPACE` plays the pattern over and over, and the page goes on working:

- `1`–`8` select a drum and play it, and `Q`–`I` turn it on or off on
  the page's steps. You hear the change the next time the loop comes
  round, and the grid shows it at once.
- The step that is playing is marked under the grid.
- `↓` / `↑` change the pattern tempo.
- Any other key of the page (`←` / `→`, `G`, `A`, `V`, `Z` and the rest)
  holds the music for a moment while it does its job, then the music carries
  on exactly where it was. After an edit that changes the pattern's length or
  step length, it carries on from the start of the step it had reached.
- Everything you change while the music plays is **one undo step**, so `Z`
  takes it all back. Press `0` to close the undo step and start another
  without stopping.
- `SPACE` stops. `K` switches to realtime recording at the current position.
  `F` opens the file page.

### Realtime record

Play the drums in time while the pattern loops, and they are written on the
grid. Press `K` on the pattern page to start or join the pattern already
playing. `REC` shows in the header during the take.

![Jungle pattern 1 during a take, with REC in the header](manual/screen_pattern_record.png)

You'll hear a recorded hit the next time the loop comes round. It shows on the
grid a moment after you play it.

Recording uses the pattern tempo. The step keys do nothing while you record.

| Key | Does |
|---|---|
| `1`–`8` | play the drum and write it on the nearest step |
| `9`, held | erase the last drum you played wherever the loop passes |
| `←` / `→` | previous / next grid page. Playback briefly pauses and resumes at the same position. |
| `↓` / `↑` | slower / faster |
| `0` | close the undo step: what you recorded so far is one step, and recording goes on |
| `K` | stop recording and continue playback |
| `SPACE` | stop recording and playback |

`9` and `0` on the keypad (`f9` and `f0`) work too.

## File page

A song has 64 pattern slots. The file page shows them all: the numbers of
the patterns there are, and `--` for empty slots. Reach it with `F` from
the song page or the pattern page.

![Jungle's patterns 1 to 13 with slot 3 selected and its format below](manual/screen_file.png)

| Key | Does |
|---|---|
| `←` / `→` | the previous / next slot |
| `↑` / `↓` | the slot a row above / below |
| `N` | select a slot by number (1–64) |
| `E` or `RETURN` | open the selected pattern on the pattern page. On an empty slot it asks `Create it? Y/N`. |
| `C` | copy the selected pattern to another number. A pattern already there is replaced, after `Y/N`. |
| `DEL` | erase the selected pattern, after `Y/N`. The song's steps that play it are removed. |
| `SPACE` | loop the selected pattern at the pattern tempo or stop it. An empty slot shows a message. |
| `ESC` | back |

Edits apply to the filed pattern as soon as you make them. To try a
variation, copy the pattern to an empty slot with `C`, select the copy
with `N` and press `E`. To use it in the song, assign that slot number
to a song step with `N` on the song page.

Copying over a slot affects every song step that plays it. Save the song
before copying over or erasing patterns you may want back. Those actions
clear the undo history. If you erase the pattern you were editing,
`ESC` takes you straight back to the song.
