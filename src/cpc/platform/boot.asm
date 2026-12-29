; =============================================================================
; Starting up, run once from the undo area: start AMSDOS, set up the screen,
; load the kit and the song, and open the main page.
; =============================================================================

KL_ROM_WALK     equ $BCCB

BOOT_KEY_LINE_SPACE equ 5               ; SPACE stops playing
BOOT_KEY_MASK_SPACE equ $80

boot:
        ld (boot_started_from_tape),a
        ld de,CODE_START
        ld hl,FREE_MEMORY_END
        call KL_ROM_WALK                ; AMSDOS, its workspace at the top
        call screen_start
        call record_install
        ld a,DAC_AMDRUM
        call engine_select_dac
        ld d,BOOT_KEY_LINE_SPACE
        ld e,BOOT_KEY_MASK_SPACE
        call engine_set_stop_key
        call storage_start              ; |DISC is the default, with a drive
        ld a,(boot_started_from_tape)
        or a
        ld a,STORAGE_TAPE
        call nz,storage_select
        ld hl,boot_loading_message
        call print_string

        ld hl,boot_kit_name
        ld bc,(boot_kit_name_end - boot_kit_name) * 256 + FILE_KIT
        call boot_load_file
        jr z,.song
        ld hl,boot_no_kit_message
        call help_message

.song:  ld hl,boot_song_name
        ld bc,(boot_song_name_end - boot_song_name) * 256 + FILE_SONG
        call boot_load_file
        jr z,.open
        ld hl,boot_no_song_message
        call help_message

.open:  ld hl,page_main
        jp page_run

; boot_load_file: HL -> a name, B = its length, C = the kind: loads it. Z if it
; loaded.
boot_load_file:
        push bc
        ld c,b
        ld b,0
        ld de,FIRMWARE_NAME_BUFFER
        ldir
        pop bc
        push bc
        call file_open_to_load
        pop bc
        or a
        ret nz
        ld a,c
        call file_load
        push af
        call CAS_IN_ABANDON
        pop af
        or a
        ret

boot_kit_name:  db "SDMX.MXK"
boot_kit_name_end:
boot_song_name: db "JUNGLE.MXS"
boot_song_name_end:

boot_started_from_tape: db 0
boot_loading_message:
        db STR_AT, 11, 11
        TEXT "Loading..."
        db 0
boot_no_kit_message:
        TEXT " No kit loaded"
        db 0
boot_no_song_message:
        TEXT " No song loaded"
        db 0

        INCLUDE "cpc/ui/screen_setup.asm"
