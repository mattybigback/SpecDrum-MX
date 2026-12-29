; =============================================================================
; The tape and disc pages (docs/KEYMAP.md). What they share with
; SpecDrum MX's is src/common/pages/loadsave.asm; the files themselves are
; io/files.asm, and the disc page's keys open io/disc_browser.asm.
;
; Before a load the help line says to play the tape; before a save it asks for
; the tape to be recording and waits for a key, so the start of the save isn't
; lost. ESC stops the tape: that is the firmware's own test. It goes on past a
; block it can't read, waiting for the tape to be wound back, so ESC ends that
; too.
;
; The firmware loads through the screen's last 2 KB block, which shows as noise
; on one line of every cell, so afterwards the whole page is drawn again.
; =============================================================================

        INCLUDE "common/pages/loadsave.asm"

STORAGE_NO_NUMBER equ $FFFF             ; for storage_report: no number to show

page_tape:
        dw tape_page_draw
        dw tape_page_keys
        dw tape_page_help
        dw page_drum_select_none
page_disc:
        dw disc_page_draw
        dw disc_page_keys
        dw disc_page_help
        dw page_drum_select_none

disc_page_draw:
        ld hl,disc_page_title
        call load_save_draw
        ld a,(storage_disc_present)
        or a
        ret nz
        ld hl,disc_page_no_drive_text
        jp print_string

tape_page_draw:
        ld hl,tape_page_title
        call load_save_draw
        ld hl,tape_page_dump_text
        call print_string
        jp load_save_filter_draw

; storage_screen_redraw: the whole page again, with its help.
storage_screen_redraw:
        xor a                           ; HELP_LINE_PAGE
        ld (help_line_content),a
        jp page_draw

; storage_report: A = a STORAGE_ status, HL -> a string saying what was done.
; storage_report_with_number: the same with HL -> two strings and DE = a number
; to show between them. Draws the page again and shows the message: what was
; done, or for a failure what went wrong.
storage_report:
        ld de,STORAGE_NO_NUMBER
storage_report_with_number:
        push af
        push de
        push hl
        call key_wait_release           ; ESC may still be down
        call storage_screen_redraw
        pop hl
        pop de
        pop af
        or a
        jr nz,.failure
        push de
        call help_message               ; HL -> the second string, if any
        pop de
        ld a,d
        and e
        inc a                           ; Z if DE is STORAGE_NO_NUMBER
        jp nz,print_number_then_string
        ret
.failure:
        push af
        ld hl,load_save_no_text
        call help_message               ; an empty message, for the status's
        ld a,(storage_device)
        or a
        ld hl,tape_status_texts
        jr z,.texts
        ld hl,disc_status_texts
.texts: pop af
        push af
        call print_nth_string
        pop af
        cp STORAGE_WRONG_LENGTH
        ret nz
        ld a,(FILE_HEADER + DRUM_LENGTH_OFFSET + 1)     ; the drum's pages
        cp SHORT_VOICE_PAGES
        ld hl,short_voices_text
        jp z,print_string
        ld hl,long_voices_text
        jp print_string

; ---- the tape page ----------------------------------------------------------

; tape_load: A = a kind: waits for the next file of it, past any other, and
; loads it. A = a STORAGE_ status.
tape_load:
        ld (tape_load_kind),a
        ld hl,tape_play_text
        call tape_guidance
        ld a,STORAGE_TAPE
        call storage_select
.next:  ld b,0                          ; whatever comes next
        call file_open_to_load
        or a
        ret nz
        ld a,(tape_load_kind)
        call file_load
        push af
        call CAS_IN_ABANDON
        pop af
        cp STORAGE_NOT_WANTED
        jr z,.next
        ret

; L uses the name filter. SHIFT+L takes the next song, whatever its name, even
; with more after it in the file: a dump's first.
tape_page_song_load:
        ld hl,$0101                     ; filtered, exact length
        jr tape_song_load
tape_page_dump_load:
        ld hl,0
tape_song_load:
        ld a,l
        ld (song_load_exact_length),a
        ld a,h
        ld (song_load_filtered),a
        ld a,FILE_SONG
        call tape_load
        ld hl,load_save_song_loaded_text
        jp storage_report

tape_page_kit_load:
        ld a,FILE_KIT
        call tape_load
        ld hl,load_save_kit_loaded_text
        jp storage_report

tape_page_voice_load:
        call load_save_voice_input
        ret c
        ld a,FILE_DRUM
        call tape_load
        ld hl,load_save_voice_loaded_text
tape_voice_report:
        ld de,(selected_voice_number)
        jp storage_report_with_number

tape_page_song_save:
        call main_song_required
        call tape_record_wait
        ret c
        ld hl,song_name
        ld bc,SONG_NAME_LEN * 256 + FILE_SONG
        call file_name_make
        ld b,a
        call song_save
        ld hl,load_save_song_saved_text
        jp storage_report

tape_page_kit_save:
        call tape_record_wait
        ret c
        ld hl,tape_kit_name
        ld bc,(tape_kit_name_end - tape_kit_name) * 256 + FILE_KIT
        call file_name_make
        ld b,a
        call kit_save
        ld hl,load_save_kit_saved_text
        jp storage_report

tape_page_voice_save:
        call load_save_voice_input
        ret c
        call tape_record_wait
        ret c
        ld a,(selected_voice_number)
        call voice_name_ptr
        ld bc,VOICE_NAME_LEN * 256 + FILE_DRUM
        call file_name_make
        ld b,a
        call drum_save
        ld hl,load_save_voice_saved_text
        jr tape_voice_report

; tape_record_wait: the help line asks for the tape to be recording, then waits
; for a key. Carry for ESC: nothing is to be saved, and the kit's names are
; drawn again (over a voice number asked for). Otherwise the tape is selected.
tape_record_wait:
        ld hl,tape_record_text
        call help_show
        call key_wait_after_release
        push af
        call key_wait_release
        pop af
        cp KEY_BREAK
        scf
        jp z,load_save_kit_draw         ; keeps the flags
        ld hl,tape_saving_text
        call tape_guidance
        ld a,STORAGE_TAPE
        call storage_select
        or a                            ; no carry
        ret

; tape_guidance: HL -> a string: it goes on the help line's first row, and on
; the second, that ESC stops the tape.
tape_guidance:
        call help_show
        ld hl,tape_stop_line
        jp print_string

; ---- the disc page ----------------------------------------------------------

disc_page_songs:
        ld a,FILE_SONG
        jr disc_page_browse
disc_page_kits:
        ld a,FILE_KIT
; disc_page_browse: A = a kind: the browser for it, if there is a drive.
disc_page_browse:
        ld hl,storage_disc_present
        inc (hl)
        dec (hl)
        jp nz,disc_browse
        ld hl,disc_page_no_drive_message
        jp help_message

; V and SHIFT+V: the browser for the drums that fit the voice it asks for, or
; to save that voice.
disc_page_drums:
        ld a,(storage_disc_present)
        or a
        jr z,disc_page_browse
        call load_save_voice_input
        ret c
        ld a,FILE_DRUM
        jr disc_page_browse

tape_page_keys:
        PAGE_KEY 'd', current_song_play
        PAGE_KEY 'n', load_save_filter_name
        PAGE_KEY 'l', tape_page_song_load
        PAGE_KEY 's', tape_page_song_save
        PAGE_KEY 'l' | KEY_SYMBOL_SHIFT, tape_page_dump_load
        PAGE_KEY 'k', tape_page_kit_load
        PAGE_KEY 'k' | KEY_SYMBOL_SHIFT, tape_page_kit_save
        PAGE_KEY 'v', tape_page_voice_load
        PAGE_KEY 'v' | KEY_SYMBOL_SHIFT, tape_page_voice_save
        db KEY_NONE

; A load and a save open the same browser: RETURN loads there and S saves.
disc_page_keys:
        PAGE_KEY 'd', current_song_play
        PAGE_KEY 'l', disc_page_songs
        PAGE_KEY 's', disc_page_songs
        PAGE_KEY 'k', disc_page_kits
        PAGE_KEY 'k' | KEY_SYMBOL_SHIFT, disc_page_kits
        PAGE_KEY 'v', disc_page_drums
        PAGE_KEY 'v' | KEY_SYMBOL_SHIFT, disc_page_drums
        db KEY_NONE

tape_load_kind: db 0                    ; the FILE_... being waited for
tape_kit_name:  db "KIT"
tape_kit_name_end:

tape_page_title:
        TEXT " TAPE"
        db 0
disc_page_title:
        TEXT " DISC"
        db 0
load_save_table_text:                   ; the keys both pages have
        db STR_AT, LOAD_SAVE_TABLE_ROW, LOAD_SAVE_TABLE_KEYS_COLUMN
        TEXT "LOAD  SAVE"
        db STR_AT, LOAD_SAVE_TABLE_ROW + 1, SONG_DETAILS_LABEL_COLUMN
        TEXT "SONG      L     S"
        db STR_AT, LOAD_SAVE_TABLE_ROW + 2, SONG_DETAILS_LABEL_COLUMN
        TEXT "KIT       K     SHIFT+K"
        db STR_AT, LOAD_SAVE_TABLE_ROW + 3, SONG_DETAILS_LABEL_COLUMN
        TEXT "VOICE     V     SHIFT+V"
        db 0
tape_page_dump_text:
        db STR_AT, LOAD_SAVE_TABLE_ROW + 4, SONG_DETAILS_LABEL_COLUMN
        TEXT "DUMP      SHIFT+L"
        db 0
disc_page_no_drive_text:
        db STR_AT, LOAD_SAVE_FILTER_ROW + 2, SONG_DETAILS_LABEL_COLUMN
        TEXT "NO DISC DRIVE"
        db 0
disc_page_no_drive_message:
        TEXT " No disc drive"
        db 0

tape_page_help:
        TEXT " SPACE PLAY  N FILTER  ESC BACK"
        db 0
disc_page_help:
        TEXT " SPACE PLAY  ESC BACK"
        db 0
tape_stop_line:                         ; second row of a transfer's help
        db STR_NEWLINE
        TEXT " ESC STOP"
        db 0
tape_play_text:
        TEXT " Play the tape"
        db 0
tape_saving_text:
        TEXT " Saving"
        db 0
tape_record_text:
        TEXT " Start the tape recording, then"
        db STR_NEWLINE
        TEXT " any key  ESC CANCEL"
        db 0
load_save_no_text:
        db 0

; What went wrong: one message per status, from STORAGE_CANCELLED on
        ASSERT STORAGE_CANCELLED == 1 && STORAGE_FAILED == 2 && STORAGE_NOT_WANTED == 3
        ASSERT STORAGE_BAD_SONG == 4 && STORAGE_NO_ROOM == 5 && STORAGE_WRONG_LENGTH == 6
        ASSERT STORAGE_PARTLY_LOADED == 7
tape_status_texts:                      ; a file not wanted is passed over
        TEXT " Tape stopped"
        db 0
        TEXT " Tape error"
        db 0
        db 0
        TEXT " Damaged song: not loaded"
        db 0
        TEXT " No room"
        db 0
        TEXT " Wrong length: use voice "
        db 0
disc_status_texts:
        TEXT " Disc error"
        db 0
        TEXT " Disc error"
        db 0
        TEXT " Damaged file: not loaded"
        db 0
        TEXT " Damaged file: not loaded"
        db 0
        TEXT " No room"
        db 0
        TEXT " Wrong length: use voice "
        db 0
        TEXT " Disc error: partly loaded"
        db 0
short_voices_text:
        TEXT "1 or 5-6"
        db 0
long_voices_text:
        TEXT "2-4 or 7-8"
        db 0
