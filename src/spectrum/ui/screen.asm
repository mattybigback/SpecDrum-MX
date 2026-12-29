; =============================================================================
; The Spectrum's screen: the machine's half of common/ui/print.asm, which must
; follow this file (screen_clear runs on into it)
;
; Characters $20-$7F are the ROM's (from ROM_CHARACTER_SET), printed bold:
; each pixel row is ORed with itself shifted one pixel right, which makes the
; strokes two pixels wide for a CRT on RF. The one exception is m, which
; bold would fill in: it prints lower_m_bitmap. Codes $80-$8E print a glyph from
; glyph_bitmaps (common/ui/glyphs.asm) as it is.
;
; Every routine may corrupt AF, BC, DE and HL unless its comment says
; otherwise, and keeps IX, IY and the alternate registers.
; =============================================================================

ATTR_TEXT       equ $47                 ; text and hits: bright white on black
ATTR_DIM        equ $07                 ; secondary marks: white on black
ATTR_INVERSE    equ $78                 ; highlights: black on bright white
ATTR_INPUT      equ $C7                 ; the flashing ? of input

; fill_attributes: B = row, C = column, E = count (0-255), A = attribute:
; sets the attributes of E cells from there (on along the row, and on to
; the next rows), and leaves their pixels alone. Keeps BC.
fill_attributes:
        push de
        push af
        call cell_addresses             ; HL = the first cell's attribute
        pop af
        pop de
        inc e
        jr .count
.fill:  ld (hl),a
        inc hl
.count: dec e
        jr nz,.fill
        ret

; clear_rows: B = first row, C = how many rows (1-24; from row 23 they go
; on at row 0): blanks them, with ATTR_TEXT, writing the screen's bytes
; directly (22 rows take about 50 ms). The print position goes to column 0
; of the row after them; print_attribute is kept. On return B = the row
; after them, C = 0 and Z is set.
clear_rows:
.row:   push bc
        ld c,0
        call cell_addresses             ; DE -> the row's top pixel row, HL -> its attributes
        ld b,SCREEN_COLUMNS
.attribute:
        ld (hl),ATTR_TEXT
        inc hl
        djnz .attribute
        ex de,hl
        ld e,l                          ; the low byte of the row's first cell
        ld c,8                          ; pixel rows
.pixel_row:
        ld l,e
        ld b,SCREEN_COLUMNS
.byte:  ld (hl),0
        inc l
        djnz .byte
        inc h                           ; the next pixel row of the cells
        dec c
        jr nz,.pixel_row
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

; cell_addresses: B = row (0-23), C = column (0-31) -> DE = the address of
; the cell's top pixel row, HL = its attribute. Keeps BC.
;   screen:    010rr000 rrrccccc  (rows' bits 3-4, then 0-2, then column)
;   attribute: 010110rr rrrccccc
cell_addresses:
        ld a,b
        and $18
        or high SCREEN
        ld d,a
        ld a,b
        rrca
        rrca
        rrca                            ; row bits 0-2 in 5-7, bits 3-4 in 0-1
        ld h,a
        and $E0
        or c
        ld e,a
        ld l,a
        ld a,h
        and 3
        or high ATTRS
        ld h,a
        ret

; print_char: A = character ($20-$7F: the ROM's, bold; $80-$8E: a glyph).
; Writes the cell at the print position and its attribute, then moves one
; column right: from column 31 to column 0 of the next row, and from the
; last cell of the screen to row 0, column 0. Keeps BC, DE, HL.
print_char:
        push hl
        push de
        push bc
        ld bc,(print_position)
        push af
        call cell_addresses
        ld a,(print_attribute)
        ld (hl),a
        pop af
        cp 'm'                          ; bold would fill the ROM m's gaps:
        jr nz,.code                     ; print lower_m_bitmap, bold already,
        ld a,GLYPH_FIRST + GLYPH_COUNT  ; as the glyph after the last
        ASSERT lower_m_bitmap == glyph_bitmaps + GLYPH_COUNT * 8
.code:  ld l,a                          ; HL = code x 8
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        cp GLYPH_FIRST
        sbc a,a                         ; A = $FF to make it bold, 0 for a glyph
        ld bc,ROM_CHARACTER_SET - $20 * 8
        jr nz,.source
        ld bc,glyph_bitmaps - GLYPH_FIRST * 8
.source:
        add hl,bc                       ; HL -> the 8 rows
        ld c,a                          ; C = the bold mask
        ld b,8
.row:   ld a,(hl)
        srl a
        and c
        or (hl)                         ; row OR (row >> 1)
        ld (de),a
        inc hl
        inc d                           ; the next pixel row of the cell
        djnz .row
        pop bc
        pop de
        jr print_advance.hl_saved       ; which pops HL

; screen_clear: black border; every cell blank with ATTR_TEXT. The print
; position goes to row 0, column 0 and the attribute to ATTR_TEXT. On return
; BC = 0.
screen_clear:
        xor a
        out (PORT_ULA),a                ; black border, MIC and beeper off
        ld a,ATTR_TEXT                  ; and the ROM's tape routines put the
        ld (SV_BORDCR),a                ; border back to black (BORDCR bits 3-5)
        ld hl,SCREEN
        ld de,SCREEN + 1
        ld bc,ATTRS - SCREEN
        ld (hl),l                       ; 0
        ldir                            ; the pixels, and the first attribute
        ld (hl),a                       ; HL = ATTRS, DE = ATTRS + 1
        ld bc,SCREEN_ROWS * SCREEN_COLUMNS - 1
        ldir                            ; leaves BC = 0: row 0, column 0
        ; fall through into print_at_text (common/ui/print.asm)
