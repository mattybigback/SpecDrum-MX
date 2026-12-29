; =============================================================================
; Drawing the pattern grid on the CPC (what it shows:
; src/common/ui/grid_marks.asm)
;
; The drum names are in columns 0-6 of the drum rows; step k of the page has
; its divider in column 7 + 3k and its cell in the two columns after. Column 31
; holds the divider of the next page's first step. The ruler is row 3.
;
; Every routine may corrupt AF, BC, DE and HL unless its comment says
; otherwise, and keeps IX, IY and the alternate registers.
; =============================================================================

GRID_FIRST_DIVIDER_COLUMN equ 7
GRID_COLUMNS_PER_STEP equ 3
GRID_RULER_ROW  equ 3
GRID_STEP_KEYS_ROW equ 14
GRID_BAR_NUMBER_WRAP equ 1000           ; past 999 a bar's number shows less 1000

; The drum rows, drum 1 first: channel A, then B, then C, a blank row between
; the channels
grid_voice_rows:
        db 4, 6, 7, 8, 10, 11, 12, 13
grid_voice_rows_end:

; grid_draw: the ruler, and rows 4-13 from column 7: for each of the page's 9
; dividers its mark in the 8 drum rows and on the ruler, and for each of its 8
; steps the cells. Steps past the end are blank, and the divider after a
; partial last step is the end mark. Carry clear.
grid_draw:
        ld bc,GRID_RULER_ROW * 256 + 1
        call clear_rows                 ; C = 0
        ld b,c
        call grid_page_step_number      ; HL = the page's first step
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
        xor a
.divider:                               ; A = the divider, 0-8
        ld (grid_divider_number),a
        ld hl,(grid_draw_position)
        push hl                         ; for the end check
        call grid_divider_mark          ; D = the mark, E = its attribute, HL = a bar's number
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
.mark:  ld a,e
        ld (print_attribute),a          ; for the divider and its ruler mark
        ASSERT GRID_COLUMNS_PER_STEP == 3
        ld a,(grid_divider_number)
        ld e,a
        add a,a
        add a,e
        add a,GRID_FIRST_DIVIDER_COLUMN
        ld c,a                          ; C = the divider's column
        ld hl,grid_voice_rows
        ld e,8
.row:   ld b,(hl)
        call print_at
        ld a,d
        call print_char
        inc hl
        dec e
        jr nz,.row
        pop hl                          ; the bar number
        ld a,(grid_divider_number)
        cp GRID_STEPS_PER_PAGE
        ret nc                          ; column 31: no ruler mark and no cells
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
.cells: ld a,(grid_divider_number)
        ld b,a
        call grid_step_cells_draw
        ld a,(grid_divider_number)
        inc a
        jp .divider

; grid_step_cells_draw: B = the step on the page (0-7): its cells in the 8
; drum rows (a toggle changes no divider). A drum on the step's first division
; is a hit, a drum later in the step off-grid; no drum is the empty mark; a
; step past the end is blank. Carry clear.
grid_step_cells_draw:
        ASSERT GRID_COLUMNS_PER_STEP == 3
        ld a,b
        add a,a
        add a,b
        add a,GRID_FIRST_DIVIDER_COLUMN + 1
        ld (grid_cells_column),a
        ld a,ATTR_TEXT
        ld (print_attribute),a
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
        ld hl,grid_voice_rows
.row:   ld b,(hl)
        ld a,(grid_cells_column)
        ld c,a
        call print_at
        ld a,(grid_cells_empty_glyph)
        rrc e                           ; this drum, later in the step
        jr nc,.not_later
        ld a,GLYPH_OFF_GRID_LEFT
.not_later:
        rrc d                           ; and on its first division
        jr nc,.not_first
        ld a,GLYPH_HIT_LEFT
.not_first:
        push af
        call print_char                 ; the left half
        pop af
        cp ' '
        jr z,.right
        inc a                           ; the right half is the next glyph
.right: call print_char
        inc hl
        ld a,l
        cp low grid_voice_rows_end
        jr nz,.row
        or a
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
; grid_voice_highlight: A = a drum (1-8), E = an attribute: its name's 7 cells
; take it.
grid_voice_highlight:
        ld c,a
        ld b,0
        ld hl,grid_voice_rows - 1
        add hl,bc
        ld b,(hl)                       ; B = its row
        ld c,0
        ld a,e
        ld e,VOICE_NAME_LEN
        jp fill_attributes

grid_cells_column:      db 0            ; grid_step_cells_draw's left column
grid_cells_empty_glyph: db 0            ; and an empty cell's glyph there
grid_divider_number:    db 0            ; the divider grid_draw is at
