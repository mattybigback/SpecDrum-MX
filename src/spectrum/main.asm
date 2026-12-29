; =============================================================================
; SpecDrum MX - main assembly file
; Build with:  python tools/build.py --target spectrum      (see README.md)
; =============================================================================

        DEVICE ZXSPECTRUM128            ; models 128K banks; 48K uses bank 5/2/0
        SLDOPT COMMENT WPMEM, LOGPOINT, ASSERTION

        INCLUDE "spectrum/platform/memmap.asm"
        INCLUDE "spectrum/platform/spectrum.asm"
        INCLUDE "spectrum/platform/key_macros.asm"
        INCLUDE "common/ui/text.asm"             ; the TEXT macro (no bytes)
        INCLUDE "spectrum/engine/slots.asm"      ; slot table macros (no bytes)

; -----------------------------------------------------------------------------
; Low code: boot, tape, the data layer, the UI framework and the pages
; (contended RAM is fine here)
; -----------------------------------------------------------------------------
        ORG CODE_START
code_begin:
entry:
        di
        ld sp, STACK_TOP
        call machine_detect             ; A = MACHINE_48 / MACHINE_128
        ld (machine_type), a
        call esxdos_probe
        call sd_browser_path_set
        ei
        ; fall through into boot_main
        INCLUDE "spectrum/boot/boot.asm"

machine_type:   db 0

        INCLUDE "spectrum/io/tape.asm"
        INCLUDE "spectrum/io/sdloader.asm"
        INCLUDE "spectrum/io/songio.asm"
        INCLUDE "spectrum/io/kitio.asm"
        INCLUDE "common/data/songstore.asm"
        INCLUDE "common/data/pattern.asm"
        INCLUDE "common/data/songlist.asm"
        INCLUDE "common/data/song.asm"
        INCLUDE "common/data/tempo.asm"
        INCLUDE "text_dictionary.asm"     ; text_dictionary, for print_string
        INCLUDE "common/ui/keys.asm"
        INCLUDE "spectrum/ui/keyboard.asm"
        INCLUDE "common/ui/input.asm"
        INCLUDE "common/ui/help.asm"
        INCLUDE "common/ui/pages.asm"
        INCLUDE "common/ui/songdetails.asm"
        INCLUDE "common/pages/main.asm"
        INCLUDE "spectrum/pages/main_page.asm"
        INCLUDE "spectrum/pages/storage_pages.asm"
        INCLUDE "common/pages/file.asm"
        INCLUDE "common/data/undo.asm"            ; not time-critical: below the engine
        INCLUDE "common/ui/selection.asm"
        INCLUDE "common/pages/songedit.asm"
        INCLUDE "spectrum/pages/song_pages.asm"
        INCLUDE "spectrum/pages/pattern_record.asm"
        INCLUDE "spectrum/engine/setup.asm"         ; runs before the first sample
ui_low_end:
        ASSERT ui_low_end <= ENGINE_BASE

; -----------------------------------------------------------------------------
; Engine: tables, loop and variables (uncontended)
; -----------------------------------------------------------------------------
        ORG ENGINE_BASE
        INCLUDE "spectrum/engine/tables.asm"
        INCLUDE "spectrum/engine/engine.asm"
engine_end:

; -----------------------------------------------------------------------------
; High code, straight after the engine (uncontended): UI and data routines
; that benefit from faster drawing or do not fit below $8000.
; -----------------------------------------------------------------------------
; The engine area (engine plus painter glyphs) would have to end at
; PLAY_BUFFER_START to leave room for a 128K play buffer. There is no play
; buffer, so an overrun is reported, not refused; a 128K build would make it
; an ASSERT. See docs/DESIGN_128K.md.
        IF engine_end > PLAY_BUFFER_START
        DISPLAY "Engine area: ", /D, engine_end - PLAY_BUFFER_START, " bytes past PLAY_BUFFER_START (a 128K build needs them)"
        ELSE
        DISPLAY "Engine area: ", /D, PLAY_BUFFER_START - engine_end, " bytes before PLAY_BUFFER_START"
        ENDIF
        INCLUDE "spectrum/ui/screen.asm"            ; fast: drawing while play is paused
        INCLUDE "common/ui/print.asm"
        INCLUDE "common/data/grid.asm"
        INCLUDE "common/data/resolution.asm"
        INCLUDE "spectrum/ui/grid.asm"
        INCLUDE "common/ui/pattern_format.asm"
        INCLUDE "common/pages/editor_pages.asm"
        INCLUDE "common/pages/pattern.asm"
        INCLUDE "spectrum/pages/pattern_page.asm"
ui_high_end:
        ASSERT ui_high_end <= SCRATCH_AREA

; These routines run before the first page opens. Undo and the clipboard
; can reuse their space as soon as entry returns from them.
        ORG SCRATCH_AREA
boot_code_begin:
        INCLUDE "spectrum/boot/detect.asm"
        INCLUDE "spectrum/io/esxdos.asm"
        SD_BROWSER_BOOT_PATH
boot_code_end:
        ASSERT boot_code_end <= LOADER_RAMTOP - 256

; -----------------------------------------------------------------------------
; Song store (song built in by tools/build_spectrum.py; see data/songstore.asm). The
; rest of the scratch area below it stays clear for the ROM loader's stack.
; -----------------------------------------------------------------------------
        ORG SONG_STORE
        INCBIN "songs.bin"
songs_end:
        ASSERT songs_end <= SONG_STORE_END

; Kit: 21,504 bytes, voice 1 pre-biased (see engine.asm)
        ORG KIT_BASE
        INCBIN "kit_samples.bin"
        ASSERT $ == KIT_END

; -----------------------------------------------------------------------------
; The SD browser's file, MXSD.BIN, for the folder MX is started from. It is assembled in the screen, where it runs, then
; the screen is cleared so the outputs below don't hold it.
; -----------------------------------------------------------------------------
        INCLUDE "spectrum/sd/browser.asm"
        LUA ALLPASS
          local function checksum(first, last)
            local low, high = 0, 0
            for address = first, last - 1 do
              low = (low + sj.get_byte(address)) % 256
              high = (high + low) % 256
            end
            return low, high
          end
          local function store(address, low, high)
            _pc("ORG " .. address)
            _pc("db " .. low .. ", " .. high)
          end
          store(_c("sd_program_checksum"), checksum(_c("code_begin"), _c("ui_high_end")))
          store(_c("sd_browser_checksum"), checksum(_c("sd_browser"), _c("sd_browser_end")))
        ENDLUA
        SAVEBIN "MXSD.BIN", sd_browser, sd_browser_end - sd_browser
        DISPLAY "SD file: ", /D, sd_browser_end - sd_browser, " bytes, ", /D, sd_browser_area_end - sd_browser_end, " of variables, ", /D, SD_BROWSER_AREA_BYTES - (sd_browser_area_end - sd_browser), " free"
        ORG SCREEN
        ds SD_BROWSER_AREA_BYTES, 0

; -----------------------------------------------------------------------------
; Outputs. tools/build_spectrum.py turns these into a TAP with a BASIC loader.
; -----------------------------------------------------------------------------
; The program block holds the resident code and the bootstrap in scratch.
; tools/build_spectrum.py adds the song and the kit as blocks of their own.
        SAVEBIN "specdrum.bin", code_begin, boot_code_end - code_begin
        SAVEBIN "kit.bin", KIT_BASE, KIT_SIZE
        SAVEBIN "mem48.bin", $4000, $C000      ; the RAM from $4000, as loaded
        SAVESNA "specdrum128.sna", entry
        DISPLAY "UI low:  ", /H, code_begin, "-", /H, ui_low_end - 1, " (", /D, ui_low_end - code_begin, " bytes, ", /D, ENGINE_BASE - ui_low_end, " free below the engine)"
        DISPLAY "Engine:  ", /H, ENGINE_BASE, "-", /H, engine_end - 1, " (", /D, engine_end - ENGINE_BASE, " bytes, loop ", /D, sf_end - sf_loop, ")"
        DISPLAY "UI high: ", /H, engine_end, "-", /H, ui_high_end - 1, " (", /D, ui_high_end - engine_end, " bytes, ", /D, SCRATCH_AREA - ui_high_end, " free below the scratch area)"
        DISPLAY "Free:    ", /D, ENGINE_BASE - ui_low_end + SCRATCH_AREA - ui_high_end, " bytes for code in all"
        DISPLAY "Scratch: ", /H, SCRATCH_AREA, "-", /H, SCRATCH_AREA + SCRATCH_AREA_SIZE - 1, " (", /D, SCRATCH_AREA_SIZE, " bytes, ", /D, boot_code_end - boot_code_begin, " used only at boot)"
        DISPLAY "Song:    ", /H, SONG_STORE, "-", /H, songs_end - 1, " (", /D, songs_end - SONG_STORE, " of ", /D, SONG_STORE_SIZE, " bytes)"
