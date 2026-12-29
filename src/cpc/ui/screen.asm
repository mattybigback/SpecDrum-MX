; =============================================================================
; The CPC's screen: 32 columns by 24 rows in mode 1, set up by
; screen_setup.asm. It is the machine's half of src/common/ui/print.asm.
;
; A character cell is 2 bytes wide and 8 pixel lines high. The first line of
; row R, column C is at SCREEN + R * 64 + C * 2, and each line is $800 after
; the one above.
;
; The CPC has no attributes, so each cell's is kept in a table, and
; fill_attributes redraws the cell's pixels in its new pens. An attribute is a
; pen for the character and a pen for the paper round it. The pens are set for
; a green monitor (screen_setup.asm): 0 black, 1 bright, 2 half bright and
; 3 flashing.
;
; Each of the screen's eight 2 KB blocks shows 1,536 bytes. The 512 after them
; hold the attributes and the font. The last block, from SCREEN_BUFFER, is
; the 2 KB the firmware asks for when it loads, which its hidden bytes have
; nothing to lose to.
;
; glyph_bitmaps (ui/glyphs.asm) comes from the includer.
;
; Every routine may corrupt AF, BC, DE and HL unless its comment says
; otherwise, and keeps IX, IY and the alternate registers.
; =============================================================================

SCREEN          equ $C000
SCREEN_ROW_BYTES equ 64
SCREEN_BUFFER   equ $F800

ATTRIBUTES_TOP  equ $C600               ; rows 0-11, a byte a cell
ATTRIBUTES_BOTTOM equ $CE00             ; rows 12-23
ATTRIBUTE_ROWS_IN_EACH equ 12
FONT_LOW        equ $D600               ; characters $20-$5F, 8 bytes each
FONT_HIGH       equ $DE00               ; characters $60-$7F

ATTR_TEXT       equ 0                   ; text and hits: bright on black
ATTR_DIM        equ 1                   ; secondary marks: half bright on black
ATTR_INVERSE    equ 2                   ; highlights: black on bright
ATTR_INPUT      equ 3                   ; the flashing ? of input

; screen_clear: every cell blank with ATTR_TEXT. The print position goes to
; row 0, column 0 and the attribute to ATTR_TEXT. On return BC = 0.
screen_clear:
        ld bc,SCREEN_ROWS               ; row 0, every row
        call clear_rows
        jp print_at_text

; cell_address: B = row (0-23), C = column (0-31) -> DE = the address of the
; cell's top pixel line. Keeps BC, HL.
cell_address:
        ld a,b
        rrca
        rrca                            ; row bits 0-1 in 6-7, bits 2-4 in 0-2
        ld d,a
        and $C0
        ld e,a
        ld a,c
        add a,a
        or e
        ld e,a
        ld a,d
        and 7
        or high SCREEN
        ld d,a
        ret

; attribute_address: B = row, C = column -> HL = the cell's byte in the
; attribute table. Keeps BC, DE.
attribute_address:
        ld a,b
        ld h,high ATTRIBUTES_TOP
        cp ATTRIBUTE_ROWS_IN_EACH
        jr c,.half
        sub ATTRIBUTE_ROWS_IN_EACH
        ld h,high ATTRIBUTES_BOTTOM
.half:  rrca
        rrca
        rrca                            ; row bits 0-2 in 5-7, bit 3 in 0
        ld l,a
        and 1
        add a,h
        ld h,a
        ld a,l
        and $E0
        or c
        ld l,a
        ret

; attribute_inks: A = an attribute -> C = the byte of four paper pixels, B =
; the bits that differ between a paper pixel and a character's. A byte of the
; screen is then ((pixels in both halves) AND B) XOR C. Keeps DE.
attribute_inks:
        add a,a
        add a,low inks
        ld l,a
        adc a,high inks
        sub l
        ld h,a
        ld c,(hl)
        inc hl
        ld b,(hl)
        ret
; paper, then character XOR paper. Pen 1 is bits 4-7 of a mode 1 byte, pen 2
; bits 0-3, and pen 3 both.
inks:   db $00,$F0                      ; ATTR_TEXT
        db $00,$0F                      ; ATTR_DIM
        db $F0,$F0                      ; ATTR_INVERSE
        db $00,$FF                      ; ATTR_INPUT

; print_char: A = character ($20-$7F: the font's; $80-$8E: a glyph). Writes
; the cell at the print position and its attribute, then moves one column
; right (print_advance). Keeps BC, DE, HL.
print_char:
        push hl
        push de
        push bc
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl                       ; HL = code x 8
        ld de,glyph_bitmaps - GLYPH_FIRST * 8
        cp GLYPH_FIRST
        jr nc,.source
        ld de,FONT_LOW - ' ' * 8
        cp $60
        jr c,.source
        ld de,FONT_HIGH - $60 * 8
.source:
        add hl,de                       ; HL -> the 8 rows
        push hl
        ld bc,(print_position)
        call cell_address               ; DE -> the cell
        call attribute_address
        ld a,(print_attribute)
        ld (hl),a
        call attribute_inks             ; B, C
        pop hl
        ex de,hl                        ; DE -> the rows, HL -> the cell
.line:  ld a,(de)                       ; the left four pixels, doubled into
        and $F0                         ; both halves of a byte
        ld (hl),a
        rrca
        rrca
        rrca
        rrca
        or (hl)
        and b
        xor c
        ld (hl),a
        inc l
        ld a,(de)                       ; the right four
        and $0F
        ld (hl),a
        rrca
        rrca
        rrca
        rrca
        or (hl)
        and b
        xor c
        ld (hl),a
        dec l
        inc de
        ld a,h
        add a,high $0800                ; the next pixel line
        ld h,a
        jr nc,.line                     ; carry after the eighth
        pop bc
        pop de
        jp print_advance.hl_saved       ; which pops HL

; fill_attributes: B = row, C = column, E = count (0-255), A = attribute:
; sets the attributes of E cells from there (on along the row, and on to the
; next rows), keeping what they show. Keeps BC.
fill_attributes:
        push bc
        ld (filled_attribute),a
        inc e
        jr .count
.cell:  push de
        call recolour_cell
        pop de
        inc c
        ld a,c
        cp SCREEN_COLUMNS
        jr c,.count
        ld c,0
        inc b
.count: dec e
        jr nz,.cell
        pop bc
        ret

; recolour_cell: B = row, C = column: gives the cell filled_attribute. Keeps BC.
recolour_cell:
        call attribute_address
        ld a,(filled_attribute)
        ld e,(hl)
        cp e
        ret z
        ld (hl),a
        push bc
        ld a,e
        call attribute_inks
        ld a,c
        ld (.old_paper + 1),a
        ld a,b
        ld (.old_difference + 1),a
        pop bc
        push bc
        call cell_address
        push de
        ld a,(filled_attribute)
        call attribute_inks             ; B, C: the new ones
        pop hl                          ; HL -> the cell
.line:  call .byte
        inc l
        call .byte
        dec l
        ld a,h
        add a,high $0800
        ld h,a
        jr nc,.line
        pop bc
        ret
; a byte at HL: which of its pixels are the character, then in the new pens
.byte:  ld a,(hl)
.old_paper:
        xor 0
.old_difference:
        and 0
        ld d,a
        rrca
        rrca
        rrca
        rrca
        or d                            ; the pixels in both halves
        and b
        xor c
        ld (hl),a
        ret

filled_attribute: db 0

; clear_rows: B = first row, C = how many rows (1-24; from row 23 they go on
; at row 0): blanks them, with ATTR_TEXT. The print position goes to column 0
; of the row after them; print_attribute is kept. On return B = the row after
; them, C = 0 and Z is set.
clear_rows:
.row:   push bc
        ld c,0
        call attribute_address
        ld b,SCREEN_COLUMNS
.attribute:
        ld (hl),ATTR_TEXT
        inc hl
        djnz .attribute
        pop bc
        push bc
        ld c,0
        call cell_address
        ex de,hl                        ; HL -> the row's top pixel line
        ld e,l
.line:  ld l,e
        ld b,SCREEN_ROW_BYTES
.byte:  ld (hl),0                       ; pen 0
        inc l
        djnz .byte
        ld a,h
        add a,high $0800
        ld h,a
        jr nc,.line
        pop bc
        inc b
        ld a,b
        sub SCREEN_ROWS
        jr c,.next_row
        ld b,a                          ; row 0
.next_row:
        dec c
        jr nz,.row
        jp print_at                     ; C = 0: column 0
