; =============================================================================
; Load / save pages: a page for each storage device, tape and SD card
; (docs/UI.md and KEYMAP.md, "Tape and SD card pages").
; They share their layout and the keys for songs, kits and voices. Another
; device is another descriptor, key table, title and help.
;
; The SD card page's keys open the SD browser (io/sdloader.asm). The rest of
; this comment is about tape, whose routines are in io/ (docs/DATA.md, "Tape").
;
; Before a load the help line says to play the tape; before a save it asks
; for the tape to be recording and waits for a key (as the ROM's SAVE does),
; so the start of the save isn't lost. SPACE stops the tape: that is the
; ROM's own BREAK test. Afterwards what the operation changed is drawn
; again (the song line or the kit's names: drawing the whole
; page takes long enough to miss a key), and the help line shows what was
; done, or what went wrong, as a message.
;
; Every routine may corrupt AF, BC, DE, HL and IX unless its comment says
; otherwise (the page manager allows a handler that), and keeps IY and the
; alternate registers. D's handler, main.asm's current_song_play, runs the
; engine, which corrupts the alternate registers too.
; =============================================================================

LOAD_SAVE_FILTER_ROW equ 2
LOAD_SAVE_TABLE_ROW equ 14              ; the keys: a heading and 3 rows, then the tape's DUMP
LOAD_SAVE_TABLE_KEYS_COLUMN equ SONG_DETAILS_LABEL_COLUMN + 10
LOAD_SAVE_NO_NUMBER equ $FFFF           ; for load_save_result: no number to show
VOICE_GROUP_FIRST equ $81               ; a voice header's group byte, $81-$84

page_tape:
        dw tape_page_draw
        dw tape_page_keys
        dw tape_page_help
        dw page_drum_select_none

page_sd_card:
        dw sd_card_page_draw
        dw sd_card_page_keys
        dw sd_card_page_help
        dw page_drum_select_none

; The pages' draw routines (see ui/pages.asm). load_save_draw: HL -> the
; title: what the pages share.
sd_card_page_draw:
        ld hl,sd_card_page_title
load_save_draw:
        call header_draw
        ld hl,load_save_table_text
        call key_table_and_kit_names_draw
        jp song_line_draw

tape_page_draw:
        ld hl,tape_page_title
        call load_save_draw
        ld hl,tape_page_dump_text
        call print_string
; load_save_filter_draw: draws the name filter: the name L looks for, or
; "(ANY)" when it starts with a space (then any song matches).
load_save_filter_draw:
        ld hl,load_save_filter_text
        call print_string
        ld hl,load_save_name_filter
        ld a,(hl)
        cp ' '
        ld b,SONG_NAME_LEN
        jp nz,print_characters
        ld hl,load_save_any_song_text
        jp print_string

; ---- key handlers -----------------------------------------------------------

; V and SS+V on the SD card page: the browser for the drums that fit the
; voice it asks for, or to save that voice.
sd_card_page_drums:
        call load_save_voice_input
        ret c
        jp sd_browse_drums

; N: the name filter (5 characters). ENTER with nothing typed sets it back
; to any song; BREAK leaves it as it was.
load_save_filter_name:
        ld hl,load_save_name_filter
        ld bc,LOAD_SAVE_FILTER_ROW * 256 + SONG_DETAILS_VALUE_COLUMN
        ld e,SONG_NAME_LEN
        call input_name
        jr nc,.done                     ; a name
        or a                            ; A = 0 for ENTER, KEY_BREAK for BREAK
        jr nz,.done                     ; BREAK
        ld a,' '
        ld (load_save_name_filter),a    ; a leading space: any song
.done:  jr load_save_filter_draw

; SS+V: save a voice of the kit, which it asks for.
load_save_voice_save:
        call load_save_voice_input
        ret c
        call load_save_record_wait
        ret c
        ld a,(selected_voice_number)
        call tape_save_voice
        call load_save_kit_draw         ; "KIT" again
        ld hl,load_save_voice_saved_text
        jr load_save_voice_result

; V: load a voice into a voice of the kit, which it asks for. The voice on
; the tape must be of that voice's group (TAPE_GROUP if not).
load_save_voice_load:
        call load_save_voice_input
        ret c
        call load_save_play_guidance
        call tape_find_voice
        jr c,.status                    ; BREAK
        ld a,(selected_voice_number)
        call tape_load_voice_data
.status:
        call load_save_kit_draw         ; its name, and "KIT" again
        ld hl,load_save_voice_loaded_text
load_save_voice_result:
        ld de,(selected_voice_number)   ; D = 0
        jr load_save_result_with_number

; K: load a kit.
load_save_kit_load:
        call load_save_play_guidance
        call tape_load_kit
        call load_save_kit_draw
        ld hl,load_save_kit_loaded_text
        jr load_save_result

; SS+K: save the kit.
load_save_kit_save:
        call load_save_record_wait
        ret c
        call tape_save_kit
        ld hl,load_save_kit_saved_text
        jr load_save_result

; L uses the name filter. SS+L always takes the first song of a dump.
load_save_dump_load:
        call load_save_play_guidance
        call tape_load_dump
        jr load_save_song_result
load_save_song_load:
        call load_save_play_guidance
        ld hl,load_save_name_filter
        call tape_load_song
load_save_song_result:
        push af
        call song_line_draw
        pop af
        ld hl,load_save_song_loaded_text
        jr load_save_result

load_save_song_save:
        call main_song_required
        call load_save_record_wait
        ret c
        call tape_save_song
        ld hl,load_save_song_saved_text
; ---- helpers ----------------------------------------------------------------

; load_save_result: A = a tape status (TAPE_...), HL -> a string saying what
; was done (" Kit loaded"). load_save_result_with_number: the same with HL
; -> two strings and DE = a number to show between them (" Voice ", 3,
; " loaded"). Waits for the keys to be let go of (SPACE may still be down
; from stopping the tape), then shows as a message: what was done for
; TAPE_OK; that and, on row 23, the warning for TAPE_CHECKSUM; for a
; failure, only the status's message.
load_save_result:
        ld de,LOAD_SAVE_NO_NUMBER
load_save_result_with_number:
        cp TAPE_ERR
        ccf                             ; carry: a failure
        ld (load_save_status),a
        push af
        call key_wait_release           ; keeps DE and HL
        pop af
        jr c,.failure
        push de
        call help_message               ; HL -> the second string, if any
        pop de
        ld a,d
        and e
        inc a                           ; Z if DE is LOAD_SAVE_NO_NUMBER
        call nz,print_number_then_string
        ld a,(load_save_status)
        or a
        ret z                           ; TAPE_OK: nothing more to say
        call print_newline              ; row 23: what was done fits on row 22
        jr load_save_status_print
.failure:
        ld hl,load_save_no_text
        call help_message               ; an empty message, for the status's
; load_save_status_print: prints the message for load_save_status (not
; TAPE_OK) at the print position. TAPE_GROUP's ends with the voices the
; voice on the tape would fit.
load_save_status_print:
        ld a,(load_save_status)
        cp TAPE_GROUP
        push af
        ld hl,load_save_status_texts
        call print_nth_string           ; HL past it: TAPE_GROUP's is the last
        pop af
        ret nz
        ld a,(tape_header)              ; the voice's group, $81-$84
        sub VOICE_GROUP_FIRST - 1
        jp print_nth_string             ; from load_save_group_voices_texts

; load_save_play_guidance: the help line asks for the tape to be played.
load_save_play_guidance:
        ld hl,load_save_play_text
; load_save_tape_guidance: HL -> a string: it goes on the help line's first
; row as help_show puts it, and on the second, that SPACE stops the tape.
load_save_tape_guidance:
        call help_show
        ld hl,load_save_space_line
        jp print_string

; load_save_record_wait: the help line asks for the tape to be recording,
; then waits for a key. Carry set for BREAK: nothing is to be saved, and
; the kit's names are drawn again (over a voice number asked for). Once
; the key is let go of (SPACE held would stop the save), the help line says
; it's saving; no carry.
load_save_record_wait:
        ld hl,load_save_record_text
        call help_show
        call key_wait_after_release
        push af
        call key_wait_release
        pop af
        cp KEY_BREAK
        scf
        jr z,load_save_kit_draw         ; keeps the flags
        ld hl,load_save_saving_text
        jr load_save_tape_guidance      ; no carry (print_string clears it)

; load_save_voice_input: asks for a voice (1-8) where "KIT" is. A = the
; voice, which is selected (selected_voice_number, shared with the pattern
; page); it stays shown there for the tape operation. Carry if cancelled,
; and then "KIT" is drawn again.
load_save_voice_input:
        ld hl,load_save_voice_label
        call print_string
        ld bc,KIT_NAMES_ROW * 256 + SONG_DETAILS_VALUE_COLUMN
        ld de,VOICE_COUNT
        call input_number_from_one
        jr c,load_save_kit_draw
        ld a,l
        ld (selected_voice_number),a
        ret
; load_save_kit_draw: kit_names_draw, keeping AF.
load_save_kit_draw:
        push af
        call kit_names_draw
        pop af
        ret

tape_page_keys:
        PAGE_KEY 'd', current_song_play
        PAGE_KEY 'n', load_save_filter_name
        PAGE_KEY 'l', load_save_song_load
        PAGE_KEY 's', load_save_song_save
        PAGE_KEY 'l' | KEY_SYMBOL_SHIFT, load_save_dump_load
        PAGE_KEY 'k', load_save_kit_load
        PAGE_KEY 'k' | KEY_SYMBOL_SHIFT, load_save_kit_save
        PAGE_KEY 'v', load_save_voice_load
        PAGE_KEY 'v' | KEY_SYMBOL_SHIFT, load_save_voice_save
        db KEY_NONE

; A load and a save open the same browser: ENTER loads there and S saves.
sd_card_page_keys:
        PAGE_KEY 'd', current_song_play
        PAGE_KEY 'l', sd_browse_songs
        PAGE_KEY 's', sd_browse_songs
        PAGE_KEY 'k', sd_browse_kits
        PAGE_KEY 'k' | KEY_SYMBOL_SHIFT, sd_browse_kits
        PAGE_KEY 'v', sd_card_page_drums
        PAGE_KEY 'v' | KEY_SYMBOL_SHIFT, sd_card_page_drums
        db KEY_NONE

tape_page_title:
        TEXT " TAPE"
        db 0
sd_card_page_title:
        TEXT " SD CARD"
        db 0
load_save_filter_text:                  ; then the filter
        db STR_AT, LOAD_SAVE_FILTER_ROW, SONG_DETAILS_LABEL_COLUMN
        TEXT "FILTER   "
        db 0
load_save_any_song_text:                ; brackets can't be typed, so not a name
        TEXT "(ANY)"
        db STR_CLEAR_TO_END, 0
load_save_voice_label:                  ; over "KIT", while a voice is asked for
        db STR_AT, KIT_NAMES_ROW, SONG_DETAILS_LABEL_COLUMN
        TEXT "VOICE"
        db 0
load_save_table_text:                   ; the keys both pages have
        db STR_AT, LOAD_SAVE_TABLE_ROW, LOAD_SAVE_TABLE_KEYS_COLUMN
        TEXT "LOAD  SAVE"
        db STR_AT, LOAD_SAVE_TABLE_ROW + 1, SONG_DETAILS_LABEL_COLUMN
        TEXT "SONG      L     S"
        db STR_AT, LOAD_SAVE_TABLE_ROW + 2, SONG_DETAILS_LABEL_COLUMN
        TEXT "KIT       K     SS+K"
        db STR_AT, LOAD_SAVE_TABLE_ROW + 3, SONG_DETAILS_LABEL_COLUMN
        TEXT "VOICE     V     SS+V"
        db 0
tape_page_dump_text:
        db STR_AT, LOAD_SAVE_TABLE_ROW + 4, SONG_DETAILS_LABEL_COLUMN
        TEXT "DUMP      SS+L"
        db 0

; The help lines, and what the tape page's says around a tape operation
sd_card_page_help:
        TEXT " D PLAY  SPACE BACK"
        db 0
tape_page_help:
        TEXT " D PLAY  N FILTER  SPACE BACK"
        db 0
load_save_space_line:                   ; second row of the tape transfer help
        db STR_NEWLINE
        TEXT " SPACE STOP"
        db 0
load_save_play_text:
        TEXT " Play the tape"
        db 0
load_save_saving_text:
        TEXT " Saving"
        db 0
load_save_record_text:
        TEXT " Start the tape recording, then"
        db STR_NEWLINE
        TEXT " any key  BREAK CANCEL"
        db 0
load_save_no_text:
        db 0
load_save_song_loaded_text:
        TEXT " Song loaded"
        db 0
load_save_song_saved_text:
        TEXT " Song saved"
        db 0
load_save_voice_loaded_text:
        TEXT " Voice "
        db 0
        TEXT " loaded"
        db 0
load_save_voice_saved_text:
        TEXT " Voice "
        db 0
        TEXT " saved"
        db 0
load_save_kit_loaded_text:
        TEXT " Kit loaded"
        db 0
load_save_kit_saved_text:
        TEXT " Kit saved"
        db 0

; What went wrong: one message per status, from TAPE_CHECKSUM to TAPE_GROUP
        ASSERT TAPE_CHECKSUM == 1 && TAPE_ERR == 2 && TAPE_BREAK == 3 && TAPE_NOROOM == 4
        ASSERT TAPE_BADSONG == 5 && TAPE_NOTHING == 6 && TAPE_GROUP == 7
load_save_status_texts:
        TEXT " Checksum error: data kept"
        db 0
        TEXT " Tape error: load failed"
        db 0
        TEXT " Tape stopped"
        db 0
        TEXT " No room"
        db 0
        TEXT " Damaged song: not loaded"
        db 0
        TEXT " Nothing to save"
        db 0
        TEXT " Wrong group: use voice "    ; then the voices that group fits
        db 0
load_save_group_voices_texts:           ; groups $81-$84, as kitio.asm's voice_tab;
                                        ; must follow TAPE_GROUP's message
        TEXT "1"
        db 0
        TEXT "2-4"
        db 0
        TEXT "5-6"
        db 0
        TEXT "7-8"
        db 0

load_save_name_filter: db "     "      ; the name L looks for; a leading space: any
load_save_status: db TAPE_OK            ; the last tape operation's status
