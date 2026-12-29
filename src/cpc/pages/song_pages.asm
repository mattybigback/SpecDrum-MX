; =============================================================================
; The CPC's half of the song page and the file page
; (src/common/pages/songedit.asm and file.asm): their keys (docs/KEYMAP.md),
; the help that names them, and how the file page plays a pattern
; =============================================================================

        INCLUDE "common/ui/selection.asm"
        INCLUDE "common/ui/pattern_format.asm"
        INCLUDE "common/pages/editor_pages.asm"
        INCLUDE "common/pages/songedit.asm"
        INCLUDE "common/pages/file.asm"

; The up and down keys: the slot a row above or below, if there is one.
file_page_row_up:
        ld a,-FILE_PAGE_SLOTS_PER_ROW
        jp file_page_move
file_page_row_down:
        ld a,FILE_PAGE_SLOTS_PER_ROW
        jp file_page_move

; file_page_pattern_play: A = a filed pattern: plays it until SPACE, with
; PLAY in the header.
file_page_pattern_play:
        push af
        ld a,UI_FLAG_PLAYING
        call ui_state_flag_toggle       ; on
        ld hl,help_playing_text
        call help_show
        call key_wait_release           ; a held SPACE would stop playback
        pop af
        call engine_loop_pattern
        ld a,UI_FLAG_PLAYING
        call ui_state_flag_toggle       ; off
        jp key_wait_release             ; a held SPACE would start it again

song_page_keys:
        PAGE_KEY 'o', song_page_previous
        PAGE_KEY 'p', song_page_next
        PAGE_KEY 'e', song_page_edit
        PAGE_KEY KEY_ENTER, song_page_edit
        PAGE_KEY 'n', song_page_pattern_set
        PAGE_KEY 'r', song_page_repeats
        PAGE_KEY 'A', song_page_insert_before   ; SHIFT+A
        PAGE_KEY 'a', song_page_insert_after
        PAGE_KEY KEY_INSERT, song_page_insert_before    ; SHIFT+DEL
        PAGE_KEY KEY_DELETE, song_page_delete
        PAGE_KEY 'z', page_undo
        PAGE_KEY 'z' + KEY_SYMBOL_SHIFT, page_redo      ; SHIFT+Z
        PAGE_KEY 'd', song_page_play            ; SPACE
        PAGE_KEY 'f', song_page_file
        db KEY_NONE

file_page_keys:
        PAGE_KEY 'o', file_page_previous
        PAGE_KEY 'p', file_page_next
        PAGE_KEY KEY_UP, file_page_row_up
        PAGE_KEY KEY_DOWN, file_page_row_down
        PAGE_KEY 'n', file_page_number
        PAGE_KEY 'e', file_page_open
        PAGE_KEY KEY_ENTER, file_page_open
        PAGE_KEY 'd', file_page_play            ; SPACE
        PAGE_KEY 'c', file_page_copy
        PAGE_KEY KEY_DELETE, file_page_erase
        db KEY_NONE

; The keys the help line has no room for
song_page_key_table_text:
        db STR_AT, SONG_PAGE_KEY_TABLE_ROW, SONG_PAGE_KEY_COLUMN
        TEXT "R       REPEATS"
        db STR_AT, SONG_PAGE_KEY_TABLE_ROW + 1, SONG_PAGE_KEY_COLUMN
        TEXT "A       ADD AFTER"
        db STR_AT, SONG_PAGE_KEY_TABLE_ROW + 2, SONG_PAGE_KEY_COLUMN
        TEXT "SHIFT+A ADD BEFORE"
        db STR_AT, SONG_PAGE_KEY_TABLE_ROW + 3, SONG_PAGE_KEY_COLUMN
        TEXT "DEL     DELETE"
        db STR_AT, SONG_PAGE_KEY_TABLE_ROW + 4, SONG_PAGE_KEY_COLUMN
        TEXT "Z       UNDO"
        db STR_AT, SONG_PAGE_KEY_TABLE_ROW + 5, SONG_PAGE_KEY_COLUMN
        TEXT "SHIFT+Z REDO"
        db 0

song_page_help:
        TEXT " ARROWS STEP  E EDIT  N PAT"
        db STR_NEWLINE
        TEXT " SPACE PLAY  F FILE  ESC BACK"
        db 0

; The first line is 32 columns, so it runs on to row 23 by itself
file_page_help:
        TEXT " ARROWS SLOT N NUM E OPEN C COPY"
        TEXT " SPACE PLAY  DEL ERASE  ESC BACK"
        db 0
