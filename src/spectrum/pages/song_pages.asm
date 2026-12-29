; =============================================================================
; The Spectrum's half of the song page and the file page
; (common/pages/songedit.asm and file.asm): their keys, the help that names
; them, and how the file page plays a pattern
; =============================================================================

; file_page_pattern_play: A = a filed pattern: plays it at the shared pattern
; tempo until D.
file_page_pattern_play:
        call grid_open
        call key_wait_release           ; a held D would stop playback
        call pattern_page_passes
        ld a,UI_FLAG_PLAYING
        ld de,help_playing_text
        ld bc,engine_play_pattern
        jp pattern_engine_run

song_page_keys:
        PAGE_KEY 'o', song_page_previous
        PAGE_KEY 'p', song_page_next
        PAGE_KEY 'e', song_page_edit
        PAGE_KEY 'n', song_page_pattern_set
        PAGE_KEY 'r', song_page_repeats
        PAGE_KEY 'A', song_page_insert_before ; CS+A
        PAGE_KEY 'a', song_page_insert_after
        PAGE_KEY KEY_DELETE, song_page_delete
        PAGE_KEY 'z', page_undo
        PAGE_KEY 'z' + KEY_SYMBOL_SHIFT, page_redo
        PAGE_KEY 'd', song_page_play
        PAGE_KEY 'f', song_page_file
        db KEY_NONE

file_page_keys:
        PAGE_KEY 'o', file_page_previous
        PAGE_KEY 'p', file_page_next
        PAGE_KEY 'n', file_page_number
        PAGE_KEY 'e', file_page_open
        PAGE_KEY 'd', file_page_play
        PAGE_KEY 'c', file_page_copy
        PAGE_KEY KEY_DELETE, file_page_erase
        db KEY_NONE

; The keys the help line has no room for
song_page_key_table_text:
        db STR_AT, SONG_PAGE_KEY_TABLE_ROW, SONG_PAGE_KEY_COLUMN
        TEXT "A"
        db STR_AT, SONG_PAGE_KEY_TABLE_ROW, SONG_PAGE_KEY_TEXT_COLUMN
        TEXT "ADD AFTER"
        db STR_AT, SONG_PAGE_KEY_TABLE_ROW + 1, SONG_PAGE_KEY_COLUMN
        TEXT "CS+A  ADD BEFORE"
        db STR_AT, SONG_PAGE_KEY_TABLE_ROW + 2, SONG_PAGE_KEY_COLUMN
        TEXT "CS+0  DELETE"
        db STR_AT, SONG_PAGE_KEY_TABLE_ROW + 3, SONG_PAGE_KEY_COLUMN
        TEXT "Z     UNDO"
        db STR_AT, SONG_PAGE_KEY_TABLE_ROW + 4, SONG_PAGE_KEY_COLUMN
        TEXT "SS+Z  REDO"
        db 0

; The first line is 32 columns, so it runs on to row 23 by itself
song_page_help:
        TEXT " O/P STEP  E EDIT  N PAT  R REPS"
        TEXT " D PLAY  F FILE  SPACE BACK"
        db 0

file_page_help:
        TEXT " O/P SLOT N NUM E OPEN  D PLAY"
        db STR_NEWLINE
        TEXT " C COPY  CS+0 ERASE  SPACE BACK"
        db 0
