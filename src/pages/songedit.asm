; =============================================================================
; Song page: the song list (docs/UI.md, "Song page"; KEYMAP.md, "Song page")
;
; The current song's steps as a line of boxes, 6 on screen, each with the
; pattern a step plays and its repeats, then a + box for adding a step at
; the end. Row 0 is the header, with the song's tempo; row 1 says which
; step is selected; rows 3-6 hold the boxes, with < and > on row 4 when
; there are more to either side; rows 8-9 the selected step's pattern,
; repeats and format; rows 11-13 the keys the help line has no room for.
;
; The selection is a selection block (ui/selection.asm) of the steps and
; the + box. A list from the original can pass 255 steps: the page shows
; the first 255, the most the editor makes (MAX_STEPS), and the + box
; after them, where adding is refused.
;
; Every routine may corrupt every register but IY (the page manager allows
; a handler that), unless its comment says otherwise.
; =============================================================================

SONG_PAGE_STEP_ROW equ 1
SONG_BOX_TOP_ROW equ 3
SONG_BOX_NUMBER_ROW equ 4               ; the pattern numbers, and < and >
SONG_BOX_ROWS   equ 4
SONG_BOX_WIDTH  equ 5
SONG_BOX_FIRST_COLUMN equ 1
SONG_BOXES_VISIBLE equ 6
SONG_BOX_MORE_RIGHT_COLUMN equ SONG_BOX_FIRST_COLUMN + SONG_BOX_WIDTH * SONG_BOXES_VISIBLE
SONG_PAGE_DETAILS_ROW equ 8             ; the pattern and repeats; the format below
SONG_PAGE_PATTERN_COLUMN equ 9          ; where the pattern's number goes, and N asks
SONG_PAGE_REPEATS_COLUMN equ 22         ; where the repeats go, and R asks
SONG_PAGE_KEY_TABLE_ROW equ 11
SONG_PAGE_KEY_COLUMN equ 11
SONG_PAGE_KEY_TEXT_COLUMN equ 17

page_song:
        dw song_page_draw
        dw song_page_keys
        dw song_page_help
        dw page_drum_select_none

; O and P: the step before or after, from step 1 to the + box, without
; going round.
song_page_previous:
        ld a,-1
        jr song_page_move
song_page_next:
        ld a,1
song_page_move:
        ld ix,song_page_selection
        call selection_move
        ret c
        djnz song_page_details_draw     ; B was 0: the two boxes are drawn
        jr song_page_boxes_and_details_draw ; B was 1: scrolled

; song_page_draw: the page's draw routine (see ui/pages.asm).
song_page_draw:
        call song_page_header_draw
        ld hl,song_page_key_table_text
        call print_string
; song_page_list_draw: the boxes and the selected step's details again,
; after the list has changed: the + box follows the steps, the selection
; stays on the list, and the boxes on screen move as little as they can
; to show it.
song_page_list_draw:
        call list_length                ; HL = the steps
        ASSERT MAX_STEPS == 255
        ld a,h
        neg                             ; carry if 256 or more
        sbc a,a
        or l                            ; A = the + box's number: at most MAX_STEPS
        ld l,a
        ld h,0
        inc hl
        ld (song_page_box_count),hl
        ld hl,song_page_step_number
        cp (hl)
        jr nc,.selection_kept
        ld (hl),a                       ; past the + box: the + box
.selection_kept:
        ld a,(hl)
        ld hl,song_page_first_box_step_number
        cp (hl)
        jr nc,.not_before
        ld (hl),a                       ; before the first box: now the first
.not_before:
        sub SONG_BOXES_VISIBLE - 1
        jr c,song_page_boxes_and_details_draw
        cp (hl)
        jr c,song_page_boxes_and_details_draw
        ld (hl),a                       ; past the last box: now the last
song_page_boxes_and_details_draw:
        call song_page_boxes_draw
; song_page_details_draw: row 1, " STEP 8 OF 10" or " NEW STEP 11" on the
; + box, and rows 8-9: the selected step's pattern and repeats, and the
; pattern's format (blank on the + box).
song_page_details_draw:
        ld bc,SONG_PAGE_DETAILS_ROW * 256 + 2
        call clear_rows
        ld bc,SONG_PAGE_STEP_ROW * 256 + 0
        call print_at_text
        call song_page_selected         ; A = the step; Z for the + box
        ld e,a
        ld d,0
        inc de                          ; DE = the step's number from 1
        ld hl,song_page_new_step_text   ; then the rest of row 1 cleared
        jp z,print_string_with_number
        ld hl,song_page_step_text
        call print_string_with_number
        ld hl,(song_page_box_count)
        dec hl                          ; the steps
        xor a
        call print_decimal
        call song_page_step_read        ; B = repeats, C = pattern
        push bc
        ld e,c
        ld d,0
        ld hl,song_page_pattern_text    ; the rest of row 1 cleared first
        call print_string_with_number
        pop bc
        push bc
        ld e,b
        ld d,0
        call print_number_then_string   ; the repeats, then the format's row
        pop bc
        ld a,c
        call grid_open                  ; (doesn't print)
        ret c
        jp pattern_format_draw

; D: the song plays from the selected step (from step 1 on the + box).
song_page_play:
        call song_page_selected
        ld l,a
        ld h,0
        jr nz,.from
        ld l,h                          ; the + box: from step 1
.from:  call song_play_from_step        ; then the header, for the tempo L
                                        ; and ENTER left
; song_page_header_draw: row 0: the song's number and name, its tempo and
; the status.
song_page_header_draw:
        call current_song_bpm
        ld b,h
        ld c,l
        ld de,0                         ; no number before the name
        ld hl,song_page_title
        jp header_with_tempo_draw

; song_page_boxes_draw: rows 3-6: the boxes from
; song_page_first_box_step_number, the selected one inverse, and < and >
; where there are more boxes off the screen.
song_page_boxes_draw:
        ld bc,SONG_BOX_TOP_ROW * 256 + SONG_BOX_ROWS
        call clear_rows
        ld hl,(song_page_first_box_step_number)
        ld a,l
        or a
        jr z,.none_before
        ld bc,SONG_BOX_NUMBER_ROW * 256 + 0
        call print_at_text              ; keeps HL
        ld a,'<'
        call print_char                 ; keeps HL
.none_before:
        ld b,SONG_BOXES_VISIBLE + 1     ; (the first box always exists)
.box:   dec b
        jr z,.more_right                ; a seventh box: more off the screen
        push bc
        push hl
        call song_page_box_draw
        pop hl
        pop bc
        ld a,l
        call song_page_box_is_add
        jr z,.selected                  ; the + box is the last
        inc hl
        jr .box
.more_right:
        ld bc,SONG_BOX_NUMBER_ROW * 256 + SONG_BOX_MORE_RIGHT_COLUMN
        call print_at_text
        ld a,'>'
        call print_char
.selected:
        ld hl,(song_page_step_number)
        ld a,ATTR_INVERSE
; song_page_box_highlight: the selection block's item routine: HL = a box
; on the screen, A = an attribute: the box's cells take it.
song_page_box_highlight:
        ld d,a
        call song_page_box_column       ; B = the top row, C = its column
.row:   ld a,d
        ld e,SONG_BOX_WIDTH
        call fill_attributes            ; keeps BC, D
        inc b
        ld a,b
        cp SONG_BOX_TOP_ROW + SONG_BOX_ROWS
        jr nz,.row
        ret

; song_page_box_draw: HL = a box on the screen: draws it with ATTR_TEXT, a
; step's pattern number right-aligned and its repeats under it (x1-x99,
; then 100-255), or + for the + box.
song_page_box_draw:
        push hl
        call song_page_box_column
        ld hl,song_box_top_text
        call print_string
        call song_page_box_next_row
        ld a,GLYPH_BOX_VERTICAL
        call print_char
        pop hl
        ld a,l
        call song_page_box_is_add
        jr z,.add
        call list_step_read             ; B = repeats, C = pattern
        push bc
        ld l,c
        ld h,0
        ld a,3
        call print_decimal
        call song_page_box_edges
        pop bc
        ld l,b
        ld h,0
        ld a,b
        cp 10
        ld a,' '
        call c,print_char               ; keeps BC, HL
        ld a,b
        cp 100                          ; 100-255: no room for the x
        ld a,'x'
        call c,print_char
        xor a
        call print_decimal
        jr .bottom
.add:   ld hl,song_box_add_text
        call print_string
        call song_page_box_edges
        ld b,3
        call print_spaces
.bottom:
        call song_page_box_right_edge
        ld hl,song_box_bottom_text
        jp print_string

; song_page_box_edges: the box's right edge on this row, and its left edge
; on the next. song_page_box_right_edge: the right edge, then
; song_page_box_next_row: the print position at the box's first column on
; the next row (after a row of the box). Each keeps BC, DE; corrupts A, HL.
song_page_box_edges:
        call song_page_box_right_edge
        ld a,GLYPH_BOX_VERTICAL
        jp print_char
song_page_box_right_edge:
        ld a,GLYPH_BOX_VERTICAL
        call print_char
song_page_box_next_row:
        ld hl,print_column
        ld a,(hl)
        sub SONG_BOX_WIDTH
        ld (hl),a
        inc hl
        ASSERT print_row == print_column + 1
        inc (hl)                        ; print_row
        ret

; song_page_box_column: L = a box on the screen (its low byte) -> B = the
; boxes' top row, C = the box's first column, and the print position there
; with ATTR_TEXT (print_at_text). Keeps DE; corrupts A, HL.
song_page_box_column:
        ld a,l
        ld hl,song_page_first_box_step_number
        sub (hl)
        ld c,a
        add a,a
        add a,a
        add a,c
        ASSERT SONG_BOX_FIRST_COLUMN == 1 && SONG_BOX_WIDTH == 5
        inc a
        ld c,a
        ld b,SONG_BOX_TOP_ROW
        jp print_at_text

; song_page_selected: A = the selected step; Z if it is the + box.
; Corrupts DE.
song_page_selected:
        ld a,(song_page_step_number)
; song_page_box_is_add: A = a box -> Z if it is the + box. Keeps A, BC, HL;
; corrupts DE.
song_page_box_is_add:
        ld de,(song_page_box_count)
        dec e                           ; the + box (255 when the count is 256)
        cp e
        ret

; song_page_step_read: B = the selected step's repeats, C = its pattern, A
; = its number.
song_page_step_read:
        ld hl,(song_page_step_number)
        call list_step_read
        ld a,(song_page_step_number)
        ret

; ---- key handlers -----------------------------------------------------------

; E: the pattern page, on the step's pattern; nothing on the + box.
song_page_edit:
        call song_page_selected
        ret z
        call song_page_step_read
        ld a,c
        jp pattern_page_show

; R: the step's repeats, 1-255, typed at their value; nothing on the + box.
song_page_repeats:
        call song_page_selected
        ret z
        call undo_open_song_list
        ld bc,SONG_PAGE_DETAILS_ROW * 256 + SONG_PAGE_REPEATS_COLUMN
        ld de,255
        call input_number_from_one
        jr c,song_page_list_draw_jump
        push hl
        call song_page_step_read        ; C = the pattern, A = the step
        pop hl
        ld b,l
        call list_set
song_page_list_draw_jump:
        jp song_page_list_draw

; N: the pattern the step plays, 1-64, typed at its number; on the + box,
; a new step at the end, as A does. An empty pattern number asks to create
; it, and then the pattern page opens on it.
song_page_pattern_set:
        call undo_open_song_list        ; a pattern created goes before the directory
        call song_page_selected
        jr z,song_page_insert_at
        call song_page_pattern_ask
        jr c,song_page_list_draw_jump
        call song_page_step_read        ; B = the repeats, A = the step
        ld hl,song_page_pattern_number
        ld c,(hl)
        call list_set                   ; never refused: the pattern is filed
        jr song_page_edited

; CS+A and A: a step with 1 repeat before or after the selected one, which
; asks for its pattern and becomes the selected step. On the + box both
; add at the end.
song_page_insert_before:
        ld a,(song_page_step_number)
        jr song_page_insert_at
song_page_insert_after:
        call song_page_selected
        jr z,song_page_insert_at
        inc a
; song_page_insert_at: A = the new step's number (up to the list's length).
song_page_insert_at:
        ld hl,(song_page_box_count)
        dec h                           ; Z: 256 boxes, 255 steps
        ld hl,song_page_full_message
        jp z,help_message
        call undo_open_song_list        ; keeps A
        call song_page_pattern_ask
        jr c,song_page_list_draw_jump
        ld hl,song_page_pattern_number
        ld c,(hl)
        inc hl
        ld a,(hl)                       ; song_page_new_step_number
        ld b,1
        call list_insert
        jr c,song_page_out_of_memory
        ld a,(song_page_new_step_number)
        ld (song_page_step_number),a
; song_page_edited: after a step was given its pattern: the pattern page if
; the pattern was created for it, the list again if not.
song_page_edited:
        ld a,(song_page_created_pattern_number)
        or a
        jp nz,pattern_page_show
        jr song_page_list_draw_jump
song_page_out_of_memory:
        ld a,(song_page_created_pattern_number)
        call pattern_erase              ; no step to play it: not kept (0, none
                                        ; created: pattern_find refuses it)
        ld hl,main_out_of_memory_message
        call help_message
        jr song_page_list_draw_jump

; CS+0: the step goes, without asking (its pattern stays filed); nothing on
; the + box.
song_page_delete:
        call song_page_selected
        ret z
        call undo_open_song_list        ; keeps A
        call list_delete
        jr song_page_list_draw_jump

; song_page_pattern_ask: A = the number the step being given a pattern has
; (or will have): asks for the pattern, 1-64, at the pattern's value, and
; to create it if it is empty, in the format of the pattern the step before
; plays (the song's default for step 1). song_page_pattern_number = it,
; song_page_created_pattern_number = it if it was created, 0 if not. Carry
; if cancelled or not created (song_page_created_pattern_number is then
; not to be read).
song_page_pattern_ask:
        ld l,a
        ld h,0
        ld (song_page_new_step_number),hl   ; and song_page_created_pattern_number = 0
        ld c,h                          ; no step before: the song's default
        or a
        jr z,.model
        dec hl
        call list_step_read             ; C = the step before's pattern
.model: push bc
        ld bc,SONG_PAGE_DETAILS_ROW * 256 + SONG_PAGE_PATTERN_COLUMN
        ld de,MAX_PATTERNS
        call input_number_from_one
        pop bc                          ; C = the model
        ret c
        ld b,l                          ; B = the pattern
        push bc
        ld c,l
        call list_pattern_address       ; carry unless it is filed
        pop bc
        ld a,b
        ld (song_page_pattern_number),a
        ret nc
        ld (song_page_created_pattern_number),a
        jp pattern_create_ask

; pattern_create_ask: A = an empty pattern number (1-64), C = the pattern
; whose format the new one takes (0 for the song's own default:
; pattern_defaults): asks " Pattern 12 is empty." / " Create it? Y/N", and
; creates it on Y. Carry if it wasn't created, after showing " Out of
; memory" if that was why. The file page asks the same.
pattern_create_ask:
        push af
        push bc
        ld e,a
        ld d,0
        ld hl,pattern_create_question
        call input_confirm_with_number  ; carry unless Y
        pop bc                          ; C = the model
        ld a,c
        call nc,pattern_defaults        ; C = steps, D = code, E = beats per bar
        pop hl                          ; H = the number
        ret c
        ld a,h
        call undo_open_pattern_slot     ; it may go before other patterns
        call pattern_create
        ret nc
        ld hl,pattern_page_not_possible_message
        call pattern_page_refused
        scf
        ret

pattern_create_question:
        TEXT " Pattern "
        db 0
        TEXT " is empty."
        db STR_NEWLINE
        TEXT " Create it? Y/N"
        db 0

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

; The boxes' edges, and the + box's middle (the left edge is printed first)
song_box_top_text:
        db GLYPH_BOX_TOP_LEFT, GLYPH_BOX_HORIZONTAL, GLYPH_BOX_HORIZONTAL
        db GLYPH_BOX_HORIZONTAL, GLYPH_BOX_TOP_RIGHT, 0
song_box_bottom_text:
        db GLYPH_BOX_BOTTOM_LEFT, GLYPH_BOX_HORIZONTAL, GLYPH_BOX_HORIZONTAL
        db GLYPH_BOX_HORIZONTAL, GLYPH_BOX_BOTTOM_RIGHT, 0
song_box_add_text:
        db "  +", 0

song_page_title:
        TEXT " SONG "
        db 0
song_page_step_text:
        TEXT " STEP "
        db 0
        TEXT " OF "
        db 0
song_page_new_step_text:
        TEXT " NEW STEP "
        db 0, STR_CLEAR_TO_END, 0
song_page_pattern_text:                 ; three strings, around the pattern and the repeats
        db STR_CLEAR_TO_END             ; the rest of row 1
        db STR_AT, SONG_PAGE_DETAILS_ROW, 1
        TEXT "PATTERN"
        db STR_AT, SONG_PAGE_DETAILS_ROW, SONG_PAGE_PATTERN_COLUMN, 0
        db STR_AT, SONG_PAGE_DETAILS_ROW, SONG_PAGE_REPEATS_COLUMN - 8
        TEXT "REPEATS"
        db STR_AT, SONG_PAGE_DETAILS_ROW, SONG_PAGE_REPEATS_COLUMN, 0
        db STR_AT, SONG_PAGE_DETAILS_ROW + 1, 0, 0  ; the format's row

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

song_page_full_message:
        TEXT " The song has 255 steps"
        db 0

; The page's selection block (ui/selection.asm): the steps and the + box
song_page_selection:
song_page_step_number:          dw 0    ; the selected step from 0; the + box after the last
        db 0                            ; the first is step 0
song_page_box_count:            dw 1    ; the steps shown, and the + box
song_page_first_box_step_number: dw 0   ; the step in the first box on screen
        db SONG_BOXES_VISIBLE
        dw song_page_box_highlight
        ASSERT song_page_step_number - song_page_selection == SELECTION_CURRENT
        ASSERT song_page_box_count - song_page_selection == SELECTION_COUNT
        ASSERT song_page_first_box_step_number - song_page_selection == SELECTION_FIRST_ON_SCREEN
        ASSERT $ - song_page_selection == SELECTION_BLOCK_SIZE

song_page_pattern_number: db 0          ; the pattern a step was given
song_page_new_step_number: db 0         ; the step being given it
song_page_created_pattern_number: db 0  ; that pattern if it was created for it, or 0
        ASSERT song_page_new_step_number == song_page_pattern_number + 1
        ASSERT song_page_created_pattern_number == song_page_new_step_number + 1
