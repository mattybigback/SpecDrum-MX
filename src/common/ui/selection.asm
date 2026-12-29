; =============================================================================
; The shared selection (docs/UI.md, "Pages")
;
; The song and file pages each select one item of a list (a song
; step or a pattern slot) and move it with O and P through
; selection_move. A page describes its list in a selection block:
;   SELECTION_CURRENT           word  the selected item
;   SELECTION_LOWEST            byte  the first item's number (0 or 1)
;   SELECTION_COUNT             word  how many items there are
;   SELECTION_FIRST_ON_SCREEN   word  the item shown first
;   SELECTION_ON_SCREEN         byte  how many items the screen shows
;   SELECTION_ITEM_DRAW         word  the page's routine that draws one item:
;                                     HL = the item, A = its attribute; it
;                                     may corrupt every register but IX, IY
; =============================================================================

SELECTION_CURRENT equ 0
SELECTION_LOWEST equ 2
SELECTION_COUNT equ 3
SELECTION_FIRST_ON_SCREEN equ 5
SELECTION_ON_SCREEN equ 7
SELECTION_ITEM_DRAW equ 8
SELECTION_BLOCK_SIZE equ 10

; selection_move: IX -> a selection block, A = signed displacement
; (-1 for O, +1 for P, or a jump to a typed slot or drum number): the
; selected item moves by A, without wrapping round. Carry, and nothing
; changed, at either end. If the new item is off the screen, the first item
; on the screen moves so that the new one is the first or the last shown,
; and B = 1: the page draws its items again. If not, the old item is drawn
; again with ATTR_TEXT and the new one with ATTR_INVERSE, and B = 0.
; Corrupts every register but IX, IY.
selection_move:
        ld l,(ix + SELECTION_CURRENT)
        ld h,(ix + SELECTION_CURRENT + 1)
        push hl                         ; the old item
        ld e,a
        rla
        sbc a,a
        ld d,a                          ; DE = -1 or +1
        add hl,de                       ; HL = the new item
        push hl
        ld e,(ix + SELECTION_LOWEST)
        ld d,0
        or a
        sbc hl,de                       ; HL = how far into the list: $FFFF before it
        ld e,(ix + SELECTION_COUNT)
        ld d,(ix + SELECTION_COUNT + 1)
        sbc hl,de                       ; carry if it is in the list ($FFFF,
                                        ; less a borrow, is still past it)
        pop hl
        jr nc,.refused
        ld (ix + SELECTION_CURRENT),l
        ld (ix + SELECTION_CURRENT + 1),h
        ld e,(ix + SELECTION_FIRST_ON_SCREEN)
        ld d,(ix + SELECTION_FIRST_ON_SCREEN + 1)
        or a
        sbc hl,de                       ; the new item's place on the screen
        jr c,.first_shown               ; before the first shown: it is now the first
        ld c,(ix + SELECTION_ON_SCREEN)
        ld b,0
        sbc hl,bc                       ; carry clear
        jr c,.on_screen
        inc hl                          ; past the last shown: it is now the last
.first_shown:
        add hl,de
        ld (ix + SELECTION_FIRST_ON_SCREEN),l
        ld (ix + SELECTION_FIRST_ON_SCREEN + 1),h
        pop hl
        ld b,1
        or a
        ret
.on_screen:
        add hl,bc
        add hl,de                       ; HL = the new item again
        pop de                          ; the old item
        push hl
        ld a,ATTR_TEXT
        call .item_draw
        pop de                          ; the new item
        ld a,ATTR_INVERSE
        call .item_draw
        xor a                           ; no carry
        ld b,a
        ret
.refused:
        pop hl
        scf
        ret

; .item_draw: DE = an item, A = an attribute: the block's item routine,
; which returns to .item_draw's caller.
.item_draw:
        ld l,(ix + SELECTION_ITEM_DRAW)
        ld h,(ix + SELECTION_ITEM_DRAW + 1)
        push hl
        ex de,hl
        ret
