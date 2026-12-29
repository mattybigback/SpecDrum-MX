; =============================================================================
; What the pattern grid shows, apart from drawing it: the step keys, which
; step a place on the page is, and the mark of the divider before each step
;
; The grid draws the pattern grid_open opened (data/grid.asm): the page of 8
; steps grid_page_number gives. The dividers and the ruler show where bars and
; beats fall, from each step's position in divisions (so they carry on from
; page to page): a bar line, bright if the bar starts on the step's first
; division and dim if it starts inside the step, with the bar's number on the
; ruler; else a dim beat tick and '.' if a beat starts in the step. A step is
; at most a beat long, so a step that starts on a beat has no other beat or bar
; inside it. grid_markings_hidden blanks them; the end mark after a partial
; last step stays.
; =============================================================================

; The step keys, the page's first step first
grid_step_keys:
        db "qwertyui"
        ASSERT $ - grid_step_keys == GRID_STEPS_PER_PAGE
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

grid_markings_hidden:   db 0            ; 0: the markings show
grid_draw_position:     dw 0            ; grid_draw's step, in divisions
grid_draw_bar_number:   dw 0            ; the number of the bar it is in
grid_draw_bar_into:     dw 0            ; how far into that bar it is
grid_draw_beat_into:    db 0            ; and into its beat
