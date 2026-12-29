; =============================================================================
; The CPC's half of the main page (src/common/pages/main.asm): what it
; says, its keys, and the lines of input's help that name keys
; =============================================================================

MAIN_OUTPUT_ROW equ 5

; main_machine_draw: the DAC in use, with the song's details.
main_machine_draw:
        ld hl,main_output_text
        call print_string
        ld a,(output_dac)
        or a
        ld hl,main_output_amdrum
        jr z,.name
        ld hl,main_output_digiblaster
.name:  jp print_string

; O: the other DAC. Voice 1 is kept differently for each.
main_output:
        ld a,(output_dac)
        xor DAC_AMDRUM ^ DAC_DIGIBLASTER
        ld (output_dac),a
        call engine_select_dac
        call kit_flip_voice1
        jp main_machine_draw

; J and F: the tape and disc pages (pages/storage_pages.asm)
main_tape_open:
        ld hl,page_tape
        jp page_open
main_disc_open:
        ld hl,page_disc
        jp page_open


main_keys:
        PAGE_KEY 'e', main_song_edit
        PAGE_KEY KEY_ENTER, main_song_edit
        PAGE_KEY 'd', main_play
        PAGE_KEY 'n', main_name
        PAGE_KEY 't', main_tempo
        PAGE_KEY KEY_OUTPUT, main_output
        PAGE_KEY 'c', main_clean_up
        PAGE_KEY 'r', main_drum_rename
        PAGE_KEY 'j', main_tape_open
        PAGE_KEY 'f', main_disc_open
        PAGE_KEY KEY_DELETE, main_new_song
        db KEY_NONE

main_title:
        TEXT " AMDRUM MX"
        db 0
main_output_text:
        db STR_AT, MAIN_OUTPUT_ROW, SONG_DETAILS_LABEL_COLUMN
        TEXT "OUTPUT"
        db STR_AT, MAIN_OUTPUT_ROW, SONG_DETAILS_VALUE_COLUMN, 0
main_output_amdrum:
        TEXT "AMDRUM"
        db STR_CLEAR_TO_END, 0
main_output_digiblaster:
        TEXT "DIGIBLASTER"
        db STR_CLEAR_TO_END, 0
main_key_table_text:
        db STR_AT, MAIN_KEY_TABLE_ROW, SONG_DETAILS_LABEL_COLUMN
        TEXT "C     CLEAN UP"
        db STR_AT, MAIN_KEY_TABLE_ROW + 1, SONG_DETAILS_LABEL_COLUMN
        TEXT "R     RENAME DRUM"
        db STR_AT, MAIN_KEY_TABLE_ROW + 2, SONG_DETAILS_LABEL_COLUMN
        TEXT "O     OUTPUT"
        db STR_AT, MAIN_KEY_TABLE_ROW + 3, SONG_DETAILS_LABEL_COLUMN
        TEXT "DEL   NEW SONG"
        db 0
main_help:
        TEXT " E EDIT  SPACE PLAY  T BPM"
        db STR_NEWLINE
        TEXT " N NAME  J TAPE  F DISC"
        db 0
help_playing_text:
        TEXT " SPACE STOP  UP/DOWN TEMPO"
        db 0
main_drum_rename_question:
        TEXT " RENAME DRUM? 1-8"
        db STR_NEWLINE
        TEXT " ESC CANCEL"
        db 0
input_number_help_start:
        TEXT " TYPE "                  ; then the minimum
        db 0
        db "-", 0                       ; then the maximum
input_name_help:
        TEXT " TYPE A NAME"
input_number_help_end:
        TEXT "  DEL RUBS OUT"
input_accept_help:
        db STR_NEWLINE
        TEXT " RETURN OK  ESC CANCEL"
        db 0
