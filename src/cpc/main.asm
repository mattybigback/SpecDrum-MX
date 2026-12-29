; =============================================================================
; AmDrum MX - main assembly file
; Build with:  python tools/build.py --target cpc      (see README.md)
;
; Includes are paths from src/: common/ is what SpecDrum MX uses too, and cpc/
; is the CPC's own. The build's generated files are on the include path.
; =============================================================================

        DEVICE AMSTRADCPC6128
        SLDOPT COMMENT WPMEM, LOGPOINT, ASSERTION

        INCLUDE "cpc/platform/memmap.asm"
        INCLUDE "cpc/platform/key_macros.asm"
        INCLUDE "common/ui/text.asm"

        ORG CODE_START
code_begin:
        INCLUDE "cpc/platform/start.asm"

        ; the data layer
        INCLUDE "common/data/songstore.asm"
        INCLUDE "common/data/pattern.asm"
        INCLUDE "common/data/songlist.asm"
        INCLUDE "common/data/song.asm"
        INCLUDE "common/data/tempo.asm"
        INCLUDE "common/data/undo.asm"
        INCLUDE "common/data/grid.asm"
        INCLUDE "common/data/resolution.asm"

        ; the screen, keys and pages
        INCLUDE "text_dictionary.asm"
        INCLUDE "common/ui/print.asm"
        INCLUDE "cpc/ui/screen.asm"
        ALIGN 64                        ; glyphs.asm needs its first 48 bytes in one page
        INCLUDE "common/ui/glyphs.asm"
        INCLUDE "common/ui/keys.asm"
        INCLUDE "cpc/ui/keyboard.asm"
        INCLUDE "cpc/ui/keyboard_clock.asm"
        INCLUDE "common/ui/help.asm"
        INCLUDE "common/ui/input.asm"
        INCLUDE "common/ui/pages.asm"
        INCLUDE "common/ui/songdetails.asm"
        INCLUDE "common/pages/main.asm"
        INCLUDE "cpc/pages/song_pages.asm"
        INCLUDE "cpc/pages/pattern_page.asm"
        INCLUDE "cpc/io/firmware.asm"
        INCLUDE "cpc/io/files.asm"

        ; the engine's tables start on pages. The rest follows them, so that
        ; the program doesn't have to grow by a page at a time.
        INCLUDE "cpc/engine/engine.asm"
        INCLUDE "cpc/pages/main_page.asm"
        INCLUDE "cpc/io/disc_browser.asm"
        INCLUDE "cpc/engine/play.asm"
        INCLUDE "cpc/pages/storage_pages.asm"
program_end:
        ASSERT program_end <= SCRATCH_AREA

        ORG SCRATCH_AREA
        INCLUDE "cpc/platform/boot.asm"
boot_end:
        ; the song is loaded just below its place, above the boot code
        ASSERT boot_end <= SONG_STORE - SONG_FILE_HEADER_BYTES
        ; boot copies the recorder from here before it loads the song
        INCLUDE "cpc/engine/live_record.asm"
file_end:
        ASSERT file_end <= SONG_STORE_END

        SAVEBIN "AMDRUM.RAW", CODE_START, file_end - CODE_START
        DISPLAY "Program: ", /D, program_end - CODE_START, " bytes, ", /D, SCRATCH_AREA - program_end, " free"
