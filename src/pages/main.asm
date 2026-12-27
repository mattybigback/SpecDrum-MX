; Main page. The song line and kit names are shared with the load / save pages.
MAIN_MACHINE_COLUMN equ 22
MAIN_TEMPO_ROW  equ 2                   ; the details under the song line
MAIN_STEPS_ROW  equ 3
MAIN_PATTERNS_ROW equ 4
MAIN_FREE_ROW   equ 6
MAIN_KEY_TABLE_ROW equ 14               ; the keys not on the help line
MAIN_TEMPO_MAXIMUM_BPM equ 999

; A new song's divisions per beat: enough for the 1/16 steps a new
; pattern has (docs/UI.md, "Step lengths"). The original asked for it; MX
; raises it later when a pattern needs more (docs/DATA.md).
NEW_SONG_DIVISIONS_PER_BEAT equ 4

page_main:
        dw main_draw
        dw main_keys
        dw main_help
        dw page_drum_select_none

; main_draw: the page's draw routine (see ui/pages.asm).
main_draw:
        ld hl,main_title
        call header_draw
        ld hl,main_machine_48k
        ld a,(machine_type)
        or a                            ; MACHINE_48
        jr z,.machine
        ASSERT MACHINE_48 == 0
        ld hl,main_machine_128k
.machine:
        call print_string
        ld hl,main_key_table_text
        call key_table_and_kit_names_draw
main_details_draw:
        call song_line_draw
        jr z,.empty
        call current_song_bpm           ; HL = BPM, as the original shows it
        ex de,hl
        ld hl,main_tempo_text
        call print_string_with_number
        call list_length                ; IX is still the song
        ex de,hl
        ld hl,main_steps_text
        call print_string_with_number
        ld l,(ix+0)
        ld h,(ix+1)                     ; the pattern directory
        ld b,(ix+5)                     ; its entries
        ld de,0                         ; filed patterns
        inc b
        jr .next_entry
.entry: inc hl
        inc hl
        ld a,(hl)                       ; beats per bar: 0 if the slot is empty
        inc hl
        or a
        jr z,.next_entry
        inc e
.next_entry:
        djnz .entry
        ld hl,main_patterns_text
        call print_string_with_number
        jr .free
.empty: ld hl,main_empty_text           ; the song's other lines cleared
        call print_string
.free:  call store_free
        ex de,hl
        ld hl,main_free_text
        jp print_string_with_number

; ---- key handlers -----------------------------------------------------------

; D: play the song once (current_song_play), then draw the details again
; for the tempo it was left at.
main_play:
        call current_song_play
        jr main_details_draw

; T: the song's tempo, 1-999 BPM, stored as passes for its divisions per
; beat.
main_tempo:
        call main_song_required
        ld bc,MAIN_TEMPO_ROW * 256 + SONG_DETAILS_VALUE_COLUMN
        ld de,MAIN_TEMPO_MAXIMUM_BPM
        call input_number_from_one      ; keeps IX
        call nc,main_song_tempo_store
        jr main_details_draw

; N: name the song (5 characters).
main_name:
        call main_song_required
        ld hl,song_name
        ld bc,SONG_LINE_ROW * 256 + SONG_DETAILS_VALUE_COLUMN
        ld e,SONG_NAME_LEN
        call input_name
        jr main_details_draw

; CS+0: empty the song store, after Y if there is a song, then create a
; song and ask for its name. The kit stays.
main_new_song:
        call current_song_ix
        jr c,.create
        ld hl,main_new_song_question
        call input_confirm
        ret c
        call store_init
.create:
        call main_song_create
        call main_details_draw
        jr main_name

; R: name a drum. The help line asks which, and its name is typed over the
; old one in the kit's list (kit_names_draw).
main_drum_rename:
        ld hl,main_drum_rename_question
        call help_show
.drum:  call key_wait
        cp KEY_BREAK
        ret z
        sub '1'
        cp VOICE_COUNT
        jr nc,.drum
        ld e,a                          ; the drum, from 0
        and 3
        add a,KIT_NAMES_ROW + 1
        ld b,a
        ld c,KIT_NAMES_LEFT_COLUMN + 2  ; past its number
        bit 2,e
        jr z,.name
        ld c,KIT_NAMES_RIGHT_COLUMN + 2
.name:  ld a,e
        inc a
        call voice_name_ptr             ; keeps BC
        ld e,VOICE_NAME_LEN
        call input_name
        jp kit_names_draw

; main_song_tempo_store: song_tempo_store, and the history emptied (main
; page edits aren't undone).
main_song_tempo_store:
        call undo_history_clear
        jp song_tempo_store

; main_song_required: for a key's handler that needs the current song. If
; there is one: IX and HL -> it (current_song_ix). If not, it shows a
; message and returns from the handler that called it itself.
main_song_required:
        call current_song_ix
        ret nc
; main_song_empty_refused: drops the word on the stack (a handler's return
; address, or song_play_from_step's step) and says " This song is empty".
; main_refused: the same with HL -> the message.
main_song_empty_refused:
        ld hl,main_song_empty_message
main_refused:
        pop bc                          ; not back to the handler
main_message:
        jp help_message

; current_song_play: D on the main and load / save pages: the current song
; from its first step (song_play_from_step).
current_song_play:
        ld hl,0
; song_play_from_step: HL = a step number (from 0, less than the list's
; length): plays the current song from that step to its end, or until
; D. PLAY shows in the header, and help_playing_text on the help line,
; while it plays. The tempo that L and ENTER left it at is the song's tempo
; afterwards, as in the original. An empty song, or one with no steps,
; gives a message instead (and returns from song_play_from_step only).
; Corrupts every register but IY: the engine uses them all.
song_play_from_step:
        push hl                         ; the step
        call list_start                 ; IX -> the song; carry if there is none
        jr c,main_song_empty_refused
        ld a,(hl)
        or a
        ld hl,main_no_steps_message
        jr z,main_refused               ; nothing to play
        ld a,UI_FLAG_PLAYING
        call ui_state_flag_toggle       ; on; keeps IX
        ld hl,help_playing_text
        call help_show                  ; keeps IX; the page's help comes back after
        pop bc                          ; BC = the step
        push ix
        pop hl                          ; HL -> the song
        push hl
        call key_wait_release           ; a held D would stop playback
        call engine_play_song_from_step ; until the end, or D
        pop ix
        ld hl,(eng_passes)
        dec hl                          ; as the song stores it
        call song_passes_store
        ld a,UI_FLAG_PLAYING
        call ui_state_flag_toggle       ; off
        jp key_wait_release             ; a held D would start playback again

; S: SYNCRO on or off, shown in the header. The engine reads the flag each
; time it starts playing (eng_start): off, it sends a MIC pulse per
; division; on, it follows a clock on EAR, a division per rising edge
; (docs/ENGINE.md, "SYNCRO"). Previews never follow.
main_syncro:
        ld a,UI_FLAG_SYNCRO
; ui_state_flag_toggle: A = a flag (UI_FLAG_...): it is turned on if it was
; off, or off if it was on, and the header's status is drawn again. Keeps
; IX. (PLAYING and RECORDING are off while a key is handled, so toggling
; one turns it on.)
ui_state_flag_toggle:
        ld hl,ui_state_flags
        xor (hl)
        ld (hl),a
        jp header_status_draw

; C: clean up the song (song_clean_up), after Y, then a message saying so.
main_clean_up:
        call main_song_required
        ld hl,main_clean_up_question
        call input_confirm
        ret c
        call undo_history_clear
        call song_clean_up
        call main_details_draw          ; the memory it freed
        ld hl,main_cleaned_up_message
        jr main_message

; E: open the editor, offering to create a song if the store is empty.
main_song_edit:
        call current_song_ix
        jr nc,.edit
        ld hl,main_create_question
        call input_confirm
        ret c
        call main_song_create
.edit:  ld hl,page_song
main_page_open:
        jp page_open

; J: the tape page.
main_tape_open:
        ld hl,page_tape
        jr main_page_open

; F: the SD card page, if there was a card at boot.
main_sd_card_open:
        ld a,(esxdos_drive)
        or a
        ld hl,main_no_card_message
        jr z,main_message
        ld hl,page_sd_card
        jr main_page_open

; The store is empty, so this can't be refused.
main_song_create:
        ld e,NEW_SONG_DIVISIONS_PER_BEAT
        jp song_create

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
main_machine_48k:
        db STR_AT, 0, MAIN_MACHINE_COLUMN
        TEXT "48K"
        db 0
main_machine_128k:
        db STR_AT, 0, MAIN_MACHINE_COLUMN
        TEXT "128K"
        db 0

; The details under the song line: each a label and what follows the number
main_tempo_text:
        db STR_AT, MAIN_TEMPO_ROW, SONG_DETAILS_LABEL_COLUMN
        TEXT "TEMPO"
        db STR_AT, MAIN_TEMPO_ROW, SONG_DETAILS_VALUE_COLUMN, 0
        TEXT " BPM"
        db STR_CLEAR_TO_END, 0
main_steps_text:
        db STR_AT, MAIN_STEPS_ROW, SONG_DETAILS_LABEL_COLUMN
        TEXT "STEPS"
        db STR_AT, MAIN_STEPS_ROW, SONG_DETAILS_VALUE_COLUMN, 0
        db STR_CLEAR_TO_END, 0
main_patterns_text:
        db STR_AT, MAIN_PATTERNS_ROW, SONG_DETAILS_LABEL_COLUMN
        TEXT "PATTERNS"
        db STR_AT, MAIN_PATTERNS_ROW, SONG_DETAILS_VALUE_COLUMN, 0
        db STR_CLEAR_TO_END, 0
main_free_text:
        db STR_AT, MAIN_FREE_ROW, SONG_DETAILS_LABEL_COLUMN
        TEXT "FREE"
        db STR_AT, MAIN_FREE_ROW, SONG_DETAILS_VALUE_COLUMN, 0
        TEXT " BYTES"
        db STR_CLEAR_TO_END, 0
main_empty_text:                        ; after the song line's (EMPTY)
        db STR_AT, MAIN_TEMPO_ROW, SONG_DETAILS_LABEL_COLUMN, STR_CLEAR_TO_END
        db STR_AT, MAIN_STEPS_ROW, SONG_DETAILS_LABEL_COLUMN, STR_CLEAR_TO_END
        db STR_AT, MAIN_PATTERNS_ROW, SONG_DETAILS_LABEL_COLUMN, STR_CLEAR_TO_END, 0
main_key_table_text:
        db STR_AT, MAIN_KEY_TABLE_ROW, SONG_DETAILS_LABEL_COLUMN
        TEXT "C     CLEAN UP"
        db STR_AT, MAIN_KEY_TABLE_ROW + 1, SONG_DETAILS_LABEL_COLUMN
        TEXT "R     RENAME DRUM"
        db STR_AT, MAIN_KEY_TABLE_ROW + 2, SONG_DETAILS_LABEL_COLUMN
        TEXT "CS+0  NEW SONG"
        db 0

; Messages and questions; the pairs go either side of a song's number
main_song_empty_message:
        TEXT " This song is empty"
        db 0
main_no_steps_message:
        TEXT " The song has no steps"
        db 0
main_out_of_memory_message:
        TEXT " No room"
        db 0
main_no_card_message:
        TEXT " No SD card"
        db 0
main_cleaned_up_message:
        TEXT " Song cleaned up"
        db 0
main_create_question:
        TEXT " Create a song? Y/N"
        db 0
main_new_song_question:
        TEXT " New song: lose this one? Y/N"
        db 0
main_clean_up_question:
        TEXT " Clean up the song? Y/N"
        db STR_NEWLINE
        TEXT " Patterns not played are erased"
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
