; File page (docs/UI.md). Slots are numbered 1-64. Only a number survives
; a change of page: editing a pattern can move the whole directory.

FILE_PAGE_DETAILS_ROW equ 9
FILE_PAGE_NUMBER_COLUMN equ 9
FILE_PAGE_SLOTS_PER_ROW equ 10

page_file:
        dw file_page_draw, file_page_keys, file_page_help, page_drum_select_none

; F on the song page uses the step's pattern. On the + box use the last
; pattern edited (initially 1), as F on the pattern page does.
song_page_file:
        call song_page_selected
        jr z,pattern_page_file
        call song_page_step_read
        ld a,c
        jr file_page_show
pattern_page_file:
        ld a,(edited_pattern_number)
file_page_show:
        ld (file_page_slot_number),a
        ld hl,page_file
        jp page_open_or_return

; Draw all the slots in one walk of the directory. Only the selected
; pattern needs to be scanned for its format.
file_page_draw:
        ld hl,file_page_title
        call print_string
        ld hl,song_name
        ld b,SONG_NAME_LEN
        call print_characters
        call header_status_draw
        call current_song_ix
        call read_word
        ex de,hl                        ; DE -> next directory entry
        ld hl,1                         ; HL = slot
.slot:  ld a,(ix+5)
        cp l
        ld a,0                          ; past the directory: empty
        jr c,.draw
        inc de
        inc de
        ld a,(de)                       ; beats per bar, 0 for empty
        inc de
.draw:  push de
        push hl
        call file_page_slot_draw
        pop hl
        pop de
        inc l
        ld a,MAX_PATTERNS
        cp l
        jr nc,.slot
        jr file_page_selected_draw

; HL = slot, A = zero for -- or nonzero for the number.
file_page_slot_draw:
        call file_page_position
        or a
        ld a,2
        jp nz,print_decimal
        ld a,'-'
        call print_char
        ld a,'-'
        jp print_char

; HL = slot -> BC = row and column. Keep A and HL for drawing or
; highlighting the two cells.
file_page_position:
        push af
        ld a,l
        dec a
        ld b,FILE_PAGE_SLOTS_PER_ROW
        call byte_divide
        ld b,c
        inc b
        ld c,a
        add a,a
        add a,c
        inc a
        ld c,a
        call print_at_text
        pop af
        ret
file_page_highlight:
        call file_page_position
        ld e,2
        jp fill_attributes

file_page_selected_draw:
        ld hl,(file_page_slot_number)
        ld a,ATTR_INVERSE
        call file_page_highlight
file_page_details_draw:
        ld bc,FILE_PAGE_DETAILS_ROW * 256 + 2
        call clear_rows
        ld de,(file_page_slot_number)
        ld hl,file_page_pattern_text
        call print_string_with_number
        ld a,(file_page_slot_number)
        call grid_open
        jp nc,pattern_format_draw
        ld hl,file_page_empty_text
        jp print_string

file_page_number:
        call file_page_input
        jr c,file_page_details_draw
        ld a,l
        ld hl,file_page_slot_number
        sub (hl)
        jr file_page_move
file_page_previous:
        ld a,-1
        jr file_page_move
file_page_next:
        ld a,1
file_page_move:
        ld ix,file_page_selection
        call selection_move
        ret c
        jr file_page_details_draw

file_page_input:
        ld bc,FILE_PAGE_DETAILS_ROW * 256 + FILE_PAGE_NUMBER_COLUMN
        ld de,MAX_PATTERNS
        jp input_number_from_one

; DE = slot number, carry for a gap or a slot beyond the directory.
file_page_selected:
        ld hl,(file_page_slot_number)
file_page_slot_test:
        push hl
        ld a,l
        call pattern_entry_find
        pop de
        ret c                           ; past the directory
        ret nz                          ; filed
        scf
        ret

file_page_open:
        call file_page_selected
        ld a,e
        ld c,0                          ; the song's default format
        call c,pattern_create_ask
        ret c
        ld a,(file_page_slot_number)
        jp pattern_page_show

; D: audition the selected pattern at the shared pattern tempo.
file_page_play:
        call file_page_selected
        jr c,file_page_empty
        ld a,e
        call grid_open
        call key_wait_release           ; a held D would stop playback
        call pattern_page_passes
        ld a,UI_FLAG_PLAYING
        ld de,help_playing_text
        ld bc,engine_play_pattern
        call pattern_engine_run
        jp header_status_draw

file_page_erase:
        call file_page_selected
        jr c,file_page_empty
        ld hl,file_page_erase_question
        call input_confirm_with_number
        ret c
        call undo_history_clear         ; file page edits aren't undone
        ld a,(file_page_slot_number)
        call pattern_erase
        ld hl,(file_page_slot_number)
        xor a
        call file_page_slot_draw
        jp file_page_selected_draw

file_page_empty:
        ld hl,file_page_empty_message
        jp help_message_with_number

; Copy keeps the source selected. Only the destination slot and the
; input field need repainting. Reopen the source in case it moved.
file_page_copy:
        call file_page_selected
        jr c,file_page_empty
        ld hl,file_page_copy_text
        call print_string
        call file_page_input
        jr c,.done
        ld a,(file_page_slot_number)
        cp l
        jr z,.done
        call file_page_slot_test
        jr c,.copy
        push de
        ld hl,file_page_replace_question
        call input_confirm_with_number
        pop de
        jr c,.done
.copy:  call undo_history_clear
        push de
        ld c,e
        ld a,(file_page_slot_number)
        call pattern_copy_to
        pop de
        jr c,.refused
        push de
        ex de,hl
        call file_page_slot_draw        ; A = beats per bar
        pop de
        ld hl,file_page_copied_message
        call help_message_with_number
.done:  jp file_page_details_draw
.refused:
        ld hl,pattern_page_not_possible_message
        call pattern_page_refused
        jr .done

file_page_keys:
        PAGE_KEY 'o', file_page_previous
        PAGE_KEY 'p', file_page_next
        PAGE_KEY 'n', file_page_number
        PAGE_KEY 'e', file_page_open
        PAGE_KEY 'd', file_page_play
        PAGE_KEY 'c', file_page_copy
        PAGE_KEY KEY_DELETE, file_page_erase
        db KEY_NONE

file_page_selection:
file_page_slot_number: dw 1
        db 1
        dw MAX_PATTERNS, 1
        db MAX_PATTERNS
        dw file_page_highlight
        ASSERT $ - file_page_selection == SELECTION_BLOCK_SIZE

file_page_title:
        TEXT " FILE  "
        db 0
file_page_help:
        TEXT " O/P SLOT N NUM E OPEN  D PLAY"
        db STR_NEWLINE
        TEXT " C COPY  CS+0 ERASE  SPACE BACK"
        db 0
file_page_pattern_text:
        db STR_AT, FILE_PAGE_DETAILS_ROW, 0
        TEXT " PATTERN "
        db 0, STR_NEWLINE, 0
file_page_empty_text:
        TEXT " (EMPTY)"
        db 0
file_page_copy_text:
        db STR_AT, FILE_PAGE_DETAILS_ROW, 1
        TEXT "COPY TO"
        db 0
file_page_empty_message:
        TEXT " Pattern "
        db 0
        TEXT " is empty"
        db 0
file_page_replace_question:
        TEXT " Replace pattern "
        db 0
        TEXT "? Y/N"
        db 0
file_page_erase_question:
        TEXT " Erase pattern "
        db 0
        TEXT "? Y/N"
        db STR_NEWLINE
        TEXT " Steps that play it go too"
        db 0
file_page_copied_message:
        TEXT " Copied to pattern "
        db 0, 0
