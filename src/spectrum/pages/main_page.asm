; =============================================================================
; The Spectrum's half of the main page (common/pages/main.asm): what it says,
; its keys, and the lines of help that name keys
; =============================================================================

MAIN_MACHINE_COLUMN equ 22

; main_machine_draw: the machine, in the header.
main_machine_draw:
        ld hl,main_machine_48k
        ld a,(machine_type)
        or a                            ; MACHINE_48
        jr z,.machine
        ASSERT MACHINE_48 == 0
        ld hl,main_machine_128k
.machine:
        jp print_string

; J: the tape page.
main_tape_open:
        ld hl,page_tape
        jr main_storage_page_open

; F: the SD card page, if there was a card at boot.
main_sd_card_open:
        ld a,(esxdos_drive)
        or a
        ld hl,main_no_card_message
        jp z,help_message
        ld hl,page_sd_card
main_storage_page_open:
        jp page_open

main_keys:
        PAGE_KEY 'e', main_song_edit
        PAGE_KEY 'd', main_play
        PAGE_KEY 'n', main_name
        PAGE_KEY 't', main_tempo
        PAGE_KEY 's', main_syncro
        PAGE_KEY 'c', main_clean_up
        PAGE_KEY 'r', main_drum_rename
        PAGE_KEY 'j', main_tape_open
        PAGE_KEY 'f', main_sd_card_open
        PAGE_KEY KEY_DELETE, main_new_song
        db KEY_NONE

main_title:
        TEXT " SPECDRUM MX"
        db 0
main_machine_128k:
        db STR_AT, 0, MAIN_MACHINE_COLUMN
        TEXT "128K"
        db 0

main_key_table_text:
        db STR_AT, MAIN_KEY_TABLE_ROW, SONG_DETAILS_LABEL_COLUMN
        TEXT "C     CLEAN UP"
        db STR_AT, MAIN_KEY_TABLE_ROW + 1, SONG_DETAILS_LABEL_COLUMN
        TEXT "R     RENAME DRUM"
        db STR_AT, MAIN_KEY_TABLE_ROW + 2, SONG_DETAILS_LABEL_COLUMN
        TEXT "CS+0  NEW SONG"
        db 0

main_no_card_message:
        TEXT " No SD card"
        db 0
main_drum_rename_question:
        TEXT " RENAME DRUM? 1-8"
        db STR_NEWLINE
        TEXT " BREAK CANCEL"
        db 0

main_help:
        TEXT " E EDIT  D PLAY  T BPM  N NAME"
        db STR_NEWLINE
        TEXT " S SYNC  J TAPE  F SD CARD"
        db 0

input_number_help_start:
        TEXT " TYPE "                  ; then the minimum
        db 0
        db "-", 0                       ; then the maximum
input_name_help:
        TEXT " TYPE  . SS+M  - SS+J"
input_number_help_end:
        TEXT "  CS+0 DEL"
input_accept_help:
        db STR_NEWLINE
        TEXT " ENTER OK  BREAK CANCEL"
        db 0
