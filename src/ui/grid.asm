; =============================================================================
; Drawing the pattern grid (docs/UI.md, "Pattern page" and "The grid")
;
; Draws the pattern grid_open opened (data/grid.asm): the page of 8 steps
; grid_page_number gives. The drum names are in columns 0-6 of the drum
; rows; step k of the page has its divider in column 7 + 3k and its cell in
; the two columns after. Column 31 holds the divider of the next page's
; first step. The ruler is row 3; the pattern page prints the step keys
; on row 14 (pattern_page_key_table_text).
;
; The dividers and the ruler show where bars and beats fall, from each
; step's position in divisions (so they carry on from page to page): a bar
; line, bright if the bar starts on the step's first division and dim if
; it starts inside the step, with the bar's number on the ruler; else a dim
; beat tick and '.' if a beat starts in the step. A step is at most a beat
; long, so a step that starts on a beat has no other beat or bar inside it.
; grid_markings_hidden blanks them; the end mark after a partial last step
; stays.
;
; Every routine may corrupt AF, BC, DE and HL unless its comment says
; otherwise, and keeps IX, IY and the alternate registers.
; =============================================================================

GRID_FIRST_DIVIDER_COLUMN equ 7
GRID_COLUMNS_PER_STEP equ 3
GRID_RULER_ROW  equ 3
GRID_STEP_KEYS_ROW equ 14
GRID_BAR_NUMBER_WRAP equ 1000           ; past 999 a bar's number shows less 1000

; The drum rows, drum 1 first: channel A, then B, then C, a blank row
; between the channels. Aligned so the table never crosses a page
; (grid_voice_highlight indexes it by its low byte) whatever comes before.
        ALIGN 8
grid_voice_rows:
        db 4, 6, 7, 8, 10, 11, 12, 13
grid_voice_rows_end:
        ASSERT high grid_voice_rows == high (grid_voice_rows_end - 1)

; The step keys, the page's first step first
grid_step_keys:
        db "qwertyui"
        ASSERT $ - grid_step_keys == GRID_STEPS_PER_PAGE
        ; The rows' loops stop at the byte with bit 6 set: the 'q' after them.
        ASSERT grid_step_keys == grid_voice_rows_end

; grid_draw: the ruler, and rows 4-13 from column 7: for each of the
; page's 9 dividers its mark in the 8 drum rows and on the ruler, and for
; each of its 8 steps the cells. Steps past the end are blank, and the
; divider after a partial last step is the end mark. Carry clear.
grid_draw:
        ld bc,GRID_RULER_ROW * 256 + 1
        call clear_rows                 ; C = 0
        ld b,c
        call grid_page_step_number      ; HL = the page's first step (B = 0)
        ld a,(grid_step_divisions)
        call multiply_hl_a              ; HL = its position, in divisions
        ld (grid_draw_position),hl
        push hl
        ld de,(grid_bar_divisions)
        call divide16                   ; HL = whole bars before, DE = into the bar
        inc hl
        ld (grid_draw_bar_number),hl    ; the number of the bar it is in
        ld (grid_draw_bar_into),de
        pop hl
        ld a,(grid_beat_divisions)
        ld e,a
        ld d,0
        call divide16                   ; DE = into the beat
        ld a,e
        ld (grid_draw_beat_into),a
        ld b,0                          ; B = the divider, 0-8
.divider:
        push bc
        ld hl,(grid_draw_position)
        push hl                         ; for the end check
        call grid_divider_mark          ; D = the mark, E = its attribute, HL = a bar's number
.marked:
        ex (sp),hl                      ; the bar number kept, HL = the position
        ld a,(grid_markings_hidden)
        or a                            ; (carry clear for the SBC)
        jr z,.shown
        ld d,' '
.shown: ld bc,(grid_length_divisions)
        sbc hl,bc                       ; how far past the end the divider is
        jr c,.mark                      ; a step of the pattern
        ld d,' '
        jr z,.mark                      ; after a whole last step
        ld bc,(grid_step_divisions)
        ld b,0                          ; BC = a step's divisions (carry clear)
        sbc hl,bc
        jr nc,.mark                     ; past the end
        ld de,GLYPH_END_MARK * 256 + ATTR_TEXT  ; after a partial last step
.mark:  pop hl                          ; the bar number
        pop bc                          ; B = the divider
        push bc
        push hl
        ld a,e
        ld (print_attribute),a          ; for the divider and its ruler mark
        ASSERT GRID_COLUMNS_PER_STEP == 3
        ld a,b
        add a,a
        add a,b
        add a,GRID_FIRST_DIVIDER_COLUMN
        ld c,a                          ; C = the divider's column
        call grid_divider_draw_changed  ; keeps BC, DE
        pop hl                          ; the bar number
        pop af                          ; A = the divider
        cp GRID_STEPS_PER_PAGE
        ret nc                          ; column 31: no ruler mark and no cells
        push af
        ld b,GRID_RULER_ROW
        call print_at                   ; the ruler, in the divider's column
        ld a,d
        cp GLYPH_BEAT_TICK
        ld a,'.'
        call z,print_char
        ld a,d
        cp GLYPH_BAR_LINE
        jr nz,.cells
        ld de,-GRID_BAR_NUMBER_WRAP
        add hl,de
        jr c,.bar_number_cut
        sbc hl,de                       ; carry clear: the number again
.bar_number_cut:
        xor a                           ; as wide as it needs (at most 3)
        call print_decimal
.cells: pop bc                          ; B = the divider
        push bc
        call grid_step_cells_draw
        pop bc
        inc b
        jp .divider

; grid_divider_mark: the mark of the divider before the step at
; grid_draw_position -> D = the mark (a bar line, bright if the bar starts
; on the step's first division and dim if inside it, with HL = the bar's
; number; else a dim beat tick if a beat starts in the step; else ' '),
; E = its attribute; then everything moves on a step. Worked out from the
; last step's (grid_draw), not by dividing again for each divider.
grid_divider_mark:
        ld a,(grid_step_divisions)
        ld c,a
        ld b,0                          ; BC = a step's divisions
        ld hl,(grid_bar_divisions)
        ld de,(grid_draw_bar_into)
        ld a,d
        or e
        jr z,.bar_on_first_division
        sbc hl,de                       ; divisions to the next bar (carry clear)
        sbc hl,bc                       ; carry if it starts inside the step
        jr nc,.beat
        ld hl,(grid_draw_bar_number)
        inc hl                          ; the next bar's
        ld de,GLYPH_BAR_LINE * 256 + ATTR_DIM
        jr .advance
.bar_on_first_division:
        ld hl,(grid_draw_bar_number)
        ld de,GLYPH_BAR_LINE * 256 + ATTR_TEXT
        jr .advance
.beat:  ld a,(grid_draw_beat_into)
        or a
        jr z,.beat_mark                 ; a beat starts on the first division
        ld l,a
        ld a,(grid_beat_divisions)
        sub l                           ; divisions to the next beat
        cp c                            ; carry if it starts inside the step
        ld de,' ' * 256 + ATTR_DIM
        jr nc,.advance
.beat_mark:
        ld de,GLYPH_BEAT_TICK * 256 + ATTR_DIM
.advance:                               ; on to the next step: BC = its divisions
        push hl
        push de
        ld hl,(grid_draw_position)
        add hl,bc
        ld (grid_draw_position),hl
        ld hl,(grid_draw_bar_into)
        add hl,bc
        ld de,(grid_bar_divisions)
        or a
        sbc hl,de
        jr nc,.next_bar
        add hl,de
        jr .bar_kept
.next_bar:
        ex de,hl
        ld hl,(grid_draw_bar_number)
        inc hl
        ld (grid_draw_bar_number),hl
        ex de,hl
.bar_kept:
        ld (grid_draw_bar_into),hl
        ld a,(grid_beat_divisions)
        ld e,a
        ld a,(grid_draw_beat_into)
        add a,c                         ; a step is at most a beat long
        cp e
        jr c,.beat_kept
        sub e
.beat_kept:
        ld (grid_draw_beat_into),a
        pop de
        pop hl
        ret

; grid_step_cells_draw: B = the step on the page (0-7): its cells in the 8
; drum rows (a toggle changes no divider). A drum on the step's first
; division is a hit, a drum later in the step off-grid; no drum is the
; empty mark; a step past the end is blank. Every cell is ATTR_TEXT, so
; the engine's live painter only ever writes pixels. Drawn
; straight to the screen, not through print_char, so that a page draws
; quickly while play is paused. Carry clear.
grid_step_cells_draw:
        call grid_cells_shown_read      ; what the cells show now, if known
        ASSERT GRID_COLUMNS_PER_STEP == 3
        ld a,b
        add a,a
        add a,b
        add a,GRID_FIRST_DIVIDER_COLUMN + 1
        ld (grid_cells_column),a
        call grid_page_step_number
        call grid_step_range            ; HL -> the step, BC = its divisions
        ld a,' '
        ld d,b
        ld e,b                          ; past the end no drums (B = 0 then)
        jr c,.chosen                    ; past the end: blank
        call grid_step_voices           ; D = drums on its first division, E = after
        ld a,GLYPH_EMPTY_LEFT
.chosen:
        ld (grid_cells_empty_glyph),a   ; an empty cell's: the empty mark, or blank
        ld (grid_cells_voices),de       ; L later, H first: drum 1 in bit 0
        ld hl,painter_cells             ; the drum rows' screen addresses
.row:   push hl
        ld a,(grid_cells_column)
        call grid_row_cell_addresses    ; DE -> the left cell's top line, HL -> its attribute
        ld (hl),ATTR_TEXT
        inc l
        ld (hl),ATTR_TEXT
        ld hl,grid_cells_shown_voices
        call grid_cell_glyph            ; the glyph shown now (0: not known)
        push af
        ld hl,grid_cells_voices
        call grid_cell_glyph            ; A = the cell's glyph
        pop bc
        cp b
        call nz,grid_cell_draw          ; only if it changes
        pop hl
        inc l
        inc l
        ld a,l
        cp low painter_cells_end
        jr nz,.row
        or a
        ret

; grid_cell_glyph: HL -> a step's drums (a word: later divisions, then the
; first; drum 1 in bit 0), then its empty cell's glyph -> A = the next
; drum's glyph; the drums move round a bit. Keeps DE.
grid_cell_glyph:
        ld c,(hl)
        rrc c                           ; the next drum in bit 7, and round again
        ld (hl),c
        inc hl
        ld b,(hl)
        rrc b
        ld (hl),b
        inc hl
        ld a,(hl)                       ; empty, or blank
        jr nc,.not_first
        ld a,GLYPH_HIT_LEFT
.not_first:
        bit 7,c
        ret z
        or a
        ret z                           ; not known stays not known
        cp GLYPH_HIT_LEFT
        ret z
        ld a,GLYPH_OFF_GRID_LEFT
        ret

; grid_cells_shown_read: B = a step on the page (0-7; kept): what its cells
; show, in grid_cells_shown_voices and _empty_glyph. While a page turns as
; play is paused (grid_cells_compare set), the page before's
; step there is in live_step_table, as the engine left it; else nothing is
; known (glyph 0), and every cell is drawn.
grid_cells_shown_read:
        xor a
        ld h,a
        ld l,a
        ld (grid_cells_shown_voices),hl
        ld (grid_cells_shown_empty_glyph),a
        ld a,(grid_cells_compare)
        or a
        ret z
        push bc
        call live_step_entry_address    ; HL -> its entry
        ld e,(hl)
        inc l
        ld a,(hl)                       ; the step's first division, high
        inc l
        ld c,(hl)                       ; the drums of its later divisions
        ld d,a
        ld b,0
        or a
        ld a,' '                        ; past the end: blank
        jr z,.shown
        ld a,(de)
        call division_voices
        ld b,a
        ld a,GLYPH_EMPTY_LEFT
.shown: ld (grid_cells_shown_empty_glyph),a
        ld (grid_cells_shown_voices),bc
        pop bc
        ret

; live_step_entry_address: B = a step on the page (0-7) -> HL -> its
; live_step_table entry: Q W E R T, then I U Y (the latches' bit order).
; Keeps B, DE.
live_step_entry_address:
        ld a,b
        cp 5
        jr c,.index
        cpl
        add a,13                        ; Y U I: entries 7 6 5
.index: ld c,a
        add a,a
        add a,a
        add a,c
        add a,low live_step_table
        ld l,a
        ld h,high live_step_table
        ASSERT high live_step_table == high (live_step_table + 8 * 5 - 1)
        ret

; grid_row_cell_addresses: HL -> a drum row's painter_cells entry (the
; engine's table of the drum rows' screen addresses at column 0), A = a
; column -> DE = the cell's top pixel line, HL = its attribute.
grid_row_cell_addresses:
        add a,(hl)
        ld e,a
        inc l
        ld d,(hl)
        ld l,a
        ld a,d                          ; 010tt000 -> 010110tt
        rrca
        rrca
        rrca
        and 3
        or high ATTRS
        ld h,a
        ret

; grid_cell_draw: A = a cell's left glyph (its right half is the next
; glyph), or ' ' for a blank cell; DE -> the left half's top pixel line.
; Corrupts AF, BC, DE, HL.
grid_cell_draw:
        cp GLYPH_FIRST
        jr nc,.glyphs
        xor a                           ; blank
        ld b,8
.blank_line:
        ld (de),a
        inc e
        ld (de),a
        dec e
        inc d
        djnz .blank_line
        ret
.glyphs:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,glyph_bitmaps - GLYPH_FIRST * 8
        add hl,bc                       ; the left half's 8 lines, then the right's
        call grid_glyph_draw
        ld a,d
        sub 8
        ld d,a
        inc e                           ; the right half
; grid_glyph_draw: HL -> 8 lines of a glyph (no bold), DE -> a cell's top
; pixel line: the lines go to the cell. HL ends past them, D 8 lines down.
grid_glyph_draw:
        ld b,8
.line:  ld a,(hl)
        ld (de),a
        inc hl
        inc d
        djnz .line
        ret

; grid_divider_draw_changed: as grid_divider_draw, B = the divider (0-8):
; not drawn if it shows that mark already, while a page turns as play is
; paused (grid_cells_compare set).
grid_divider_draw_changed:
        ld a,b
        add a,a
        add a,low grid_divider_marks_shown
        ld l,a
        ld a,0
        adc a,high grid_divider_marks_shown
        ld h,a
        ld a,(hl)
        ld (hl),e
        inc hl
        xor e
        ld (grid_divider_mark_change),a
        ld a,(hl)
        ld (hl),d
        xor d
        ld hl,grid_divider_mark_change
        or (hl)                         ; 0 if the same
        jr nz,grid_divider_draw
        ld a,(grid_cells_compare)
        or a
        ret nz
; grid_divider_draw: D = a divider's mark (a glyph, or ' '), E = its
; attribute, C = its column: the mark in the 8 drum rows, drawn straight to
; the screen. Keeps BC, DE.
grid_divider_draw:
        push bc
        push de
        ld a,e
        ld (grid_divider_attribute),a
        ld a,c
        ld (grid_cells_column),a
        ld a,d
        ld hl,ROM_CHARACTER_SET         ; ' ': 8 blank lines
        cp GLYPH_FIRST
        jr c,.source
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,glyph_bitmaps - GLYPH_FIRST * 8
        add hl,de
.source:
        ld (grid_divider_source),hl
        ld hl,painter_cells
.row:   push hl
        ld a,(grid_cells_column)
        call grid_row_cell_addresses
        ld a,(grid_divider_attribute)
        ld (hl),a
        ld hl,(grid_divider_source)
        call grid_glyph_draw
        pop hl
        inc l
        inc l
        ld a,l
        cp low painter_cells_end
        jr nz,.row
        pop de
        pop bc
        ret

; grid_page_step_number: B = a step on the page (0-8, 8 for the next page's
; first) -> HL = its number in the pattern. Keeps BC, DE.
grid_page_step_number:
        ASSERT GRID_STEPS_PER_PAGE == 8
        ld a,(grid_page_number)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,l
        add a,b
        ld l,a
        ret nc
        inc h
        ret

; grid_names_draw: the 8 drum names in columns 0-6 of the drum rows, the
; selected drum's inverse.
grid_names_draw:
        ld de,grid_voice_rows
        ld hl,kit_names                 ; the names one after another, drum 1 first
        ld c,0
.voice: ld a,(de)
        ld b,a
        call print_at_text
        ld b,VOICE_NAME_LEN
        call print_characters           ; HL to the next name
        inc de
        ld a,e
        cp low grid_voice_rows_end
        jr nz,.voice
; grid_selected_voice_highlight: the selected drum's name inverse.
grid_selected_voice_highlight:
        ld a,(selected_voice_number)
        ld e,ATTR_INVERSE
; grid_voice_highlight: A = a drum (1-8), E = an attribute: its name's 7
; cells take it.
grid_voice_highlight:
        add a,low (grid_voice_rows - 1)
        ld l,a
        ld h,high grid_voice_rows
        ld b,(hl)                       ; B = its row
        ld c,0
        ld a,e
        ld e,VOICE_NAME_LEN
        jp fill_attributes

; grid_step_key_index: A = a key -> A = the step on the page it stands for
; (0-7). Carry if it isn't a step key.
grid_step_key_index:
        ld hl,grid_step_keys
        ld bc,GRID_STEPS_PER_PAGE
        cpir                            ; C = the keys after it
        scf
        ret nz
        ld a,GRID_STEPS_PER_PAGE - 1
        sub c                           ; carry clear
        ret

; pattern_format_draw: after grid_open, " STEP 1/16 LEN 16 4/4" from the
; print position (or 1/8T for a triplet step), with print_attribute as it
; is. Saves the columns of LEN's value and of the beats per bar, where N
; and B ask for theirs, and leaves the print position after it.
pattern_format_draw:
        ld hl,pattern_format_step_text
        call print_string               ; HL = pattern_format_base_texts
        ld a,(grid_step_code)
        ld e,a                          ; kept by print_nth_string
        and 3
        inc a
        call print_nth_string
        bit 2,e                         ; the feel: triplet?
        ld a,'T'
        call nz,print_char
        ld hl,pattern_format_length_text
        call print_string
        ld a,(print_column)
        ld (pattern_format_length_column),a
        ld de,(grid_step_count)
        call print_number_then_string   ; and the space after it
        ld a,(print_column)
        ld (pattern_format_beats_column),a
        ld a,(grid_beats_per_bar)
        ld e,a
        ld d,0
        jp print_number_then_string     ; and "/4"

pattern_format_step_text:
        TEXT " STEP "
        db 0
        ASSERT $ == pattern_format_base_texts   ; pattern_format_draw relies on it
pattern_format_base_texts:              ; by the code's base, 1/4 first
        TEXT "1/4"
        db 0
        TEXT "1/8"
        db 0
        TEXT "1/16"
        db 0
        TEXT "1/32"
        db 0
pattern_format_length_text:
        TEXT " LEN "
        db 0
        TEXT " "                        ; after the length
        db 0
        TEXT "/4"                       ; after the beats per bar
        db 0

grid_markings_hidden:   db 0            ; 0: the markings show
grid_draw_position:     dw 0            ; grid_draw's step, in divisions
grid_draw_bar_number:   dw 0            ; the number of the bar it is in
grid_draw_bar_into:     dw 0            ; how far into that bar it is
grid_draw_beat_into:    db 0            ; and into its beat
grid_cells_column:      db 0            ; grid_step_cells_draw's left column
grid_cells_voices:      dw 0            ; the drums still to draw: L later, H first
grid_cells_empty_glyph: db 0            ; and an empty cell's glyph there
grid_cells_shown_voices: dw 0           ; the same for what the cells show now
grid_cells_shown_empty_glyph: db 0      ; (0: not known)
grid_cells_compare:     db 0            ; not 0: grid_cells_shown_read may look
grid_divider_marks_shown: ds 2 * (GRID_STEPS_PER_PAGE + 1) ; E, D of each divider drawn
grid_divider_mark_change: db 0
grid_divider_source:    dw 0            ; grid_divider_draw's glyph
grid_divider_attribute: db 0            ; and its attribute
pattern_format_length_column: db 0      ; where pattern_format_draw put LEN's value
pattern_format_beats_column: db 0       ; and the beats per bar
