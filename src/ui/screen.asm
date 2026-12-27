; =============================================================================
; Screen: printing in 32 columns with the ROM's font in bold, and glyphs
;
; The print position is a row (0-23) and a column (0-31), in print_row and
; print_column; print_attribute is the attribute every printed cell gets.
; Characters $20-$7F are the ROM's (from ROM_CHARACTER_SET), printed bold:
; each pixel row is ORed with itself shifted one pixel right, which makes the
; strokes two pixels wide for a CRT on RF. The one exception is m, which
; bold would fill in: it prints lower_m_bitmap. Codes $80-$8E print a glyph from
; glyph_bitmaps (ui/glyphs.asm) as it is. See docs/UI.md, "Code".
;
; Strings end with 0 and may hold the STR_ control codes below, glyphs, and
; tokens: codes TEXT_TOKEN_FIRST ($8F) to $FF, each one word of
; text_dictionary (ui/text.asm, the TEXT macro). Only print_string decodes
; tokens: print_char never sees one.
;
; Every routine may corrupt AF, BC, DE and HL unless its comment says
; otherwise, and keeps IX, IY and the alternate registers.
; =============================================================================

ATTR_TEXT       equ $47                 ; text and hits: bright white on black
ATTR_DIM        equ $07                 ; secondary marks: white on black
ATTR_INVERSE    equ $78                 ; highlights: black on bright white
ATTR_INPUT      equ $C7                 ; the flashing ? of input

STR_END         equ $00                 ; end of a string
STR_ATTRIBUTE   equ $10                 ; then the attribute: sets print_attribute
STR_NEWLINE     equ $0D                 ; column 0 of the next row
STR_AT          equ $16                 ; then row, column: moves the print position
STR_CLEAR_TO_END equ $17                ; spaces to the end of the row, then column 0 of the next row

SCREEN_ROWS     equ 24
SCREEN_COLUMNS  equ 32
GLYPH_FIRST     equ $80                 ; the code of the first glyph
        ASSERT GLYPH_FIRST + GLYPH_COUNT == TEXT_TOKEN_FIRST    ; tokens follow the glyphs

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
; print_at_text: B = row (0-23), C = column (0-31): moves the print position,
; and print_attribute becomes ATTR_TEXT. Keeps BC, DE, HL.
print_at_text:
        ld a,ATTR_TEXT
        ld (print_attribute),a
; print_at: B = row (0-23), C = column (0-31): moves the print position.
; Keeps every register.
print_at:
        ld (print_position),bc
        ret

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

; print_newline: the print position goes to column 0 of the next row (from
; row 23 to row 0). Keeps BC, DE, HL.
print_newline:
        ld a,SCREEN_COLUMNS - 1
        ld (print_column),a
; print_advance: the print position moves one column right: from column 31
; to column 0 of the next row, and from row 23 to row 0. Keeps BC, DE, HL.
print_advance:
        push hl
.hl_saved:                              ; print_char's tail: HL pushed already
        ld hl,print_column
        inc (hl)
        bit 5,(hl)                      ; column 32?
        jr z,.done
        ld (hl),0
        inc hl                          ; print_row
        inc (hl)
        ld a,(hl)
        sub SCREEN_ROWS
        jr c,.done
        ld (hl),a                       ; row 0
.done:  pop hl
        ret

; print_string: HL -> a string (ends with 0; may hold the STR_ codes,
; glyphs and tokens). On return HL is past its end, A = 0, Z and no carry.
; Keeps DE (and BC if the string has no STR_AT).
print_string:
        ld a,(hl)
        inc hl
        or a
        ret z
        call .code
        jr print_string
; .code: A = a code of the string (not 0), HL -> past it: prints it, and
; returns with HL past its operands. Keeps DE (and BC but for STR_AT).
.code:  cp TEXT_TOKEN_FIRST
        jr nc,.token
        cp STR_AT
        jr z,.at
        cp STR_ATTRIBUTE
        jr z,.attribute
        cp STR_NEWLINE
        jr z,print_newline
        cp STR_CLEAR_TO_END
        jr nz,print_char
; STR_CLEAR_TO_END: spaces from the print position to the end of its row
; (the whole row from column 0); the position goes to column 0 of the next
; row.
.clear_to_end:
        ld a,' '
        call print_char
        ld a,(print_column)
        or a
        jr nz,.clear_to_end
        ret
.at:    ld b,(hl)
        inc hl
        ld c,(hl)
        inc hl
        jp print_at
.attribute:
        ld a,(hl)
        inc hl
        ld (print_attribute),a
        ret
; A token: print word A - TEXT_TOKEN_FIRST of text_dictionary, whose last
; character has bit 7 set. Each word skipped costs about 30 T a character.
.token: push hl
        ld hl,text_dictionary
        sub TEXT_TOKEN_FIRST            ; A = the word's index
        jr z,.word
.skip:  bit 7,(hl)                      ; the last character of a word?
        inc hl
        jr z,.skip
        dec a
        jr nz,.skip
.word:  ld a,(hl)
        and $7F
        call print_char                 ; keeps HL
        bit 7,(hl)
        inc hl
        jr z,.word
        pop hl
        ret

; print_string_with_number: HL -> two strings, one after the other, DE = a
; number (0-65535): prints the first string, the number in as many columns
; as it needs, then the second string. On return HL is past the second.
print_string_with_number:
        call print_string               ; keeps DE
; print_number_then_string: DE = a number (0-65535), HL -> a string: prints
; the number in as many columns as it needs, then the string. On return HL
; is past the string, and C = the number's digits if the string has no
; STR_AT.
print_number_then_string:
        push hl
        ex de,hl
        xor a                           ; as wide as it needs
        call print_decimal
        pop hl
        jr print_string

; print_nth_string: HL -> strings one after the other, A = which (1 for the
; first): prints that one. On return HL is past it. Keeps E.
print_nth_string:
        ld d,a                          ; D = which
        xor a
        ld b,a
        ld c,a                          ; BC = 0: no limit for CPIR
.next:  dec d
        jr z,print_string
        cpir                            ; past the next string's 0
        jr .next

; print_characters: HL -> B characters (1-255) of text that comes from the
; data, such as a name loaded from tape: a code below $20 or above $7F prints
; as '?', so it can't print a glyph or garbage. On return HL is past them
; and B is 0. Keeps C, DE.
print_characters:
        ld a,(hl)
        inc hl
        cp ' '
        jr c,.unprintable
        cp GLYPH_FIRST
        jr c,.print
.unprintable:
        ld a,'?'
.print: call print_char
        djnz print_characters
        ret

; print_spaces: B = how many spaces to print (0-255). Keeps C, DE, HL.
print_spaces:
        inc b
        jr .count
.space: ld a,' '
        call print_char
.count: djnz .space
        ret

; print_decimal: HL = number (0-65535), A = width. Prints it right-aligned
; in A columns with leading spaces, or in as many columns as it needs if A
; is 0 or too small. On return C = how many digits it printed (input_number
; relies on it). Keeps D.
print_decimal:
        ld e,a                          ; E = the width
        ld c,0                          ; C = the digits
.digit:                                 ; HL = HL / 10, A = the remainder
        xor a
        ld b,16
.bit:   add hl,hl
        rla
        cp 10
        jr c,.bit_done
        sub 10
        inc l                           ; the quotient's bit
.bit_done:
        djnz .bit
        add a,'0'
        push af                         ; the digits on the stack, the last first
        inc c
        ld a,h
        or l
        jr nz,.digit
        ld a,e
        sub c
        jr c,.digits                    ; narrower than the number
        ld b,a
        call print_spaces               ; keeps C, DE
.digits:
        ld b,c
.print_digit:
        pop af
        call print_char
        djnz .print_digit
        ret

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

print_position:                         ; print_at's BC: the column, then the row
print_column:   db 0
print_row:      db 0
print_attribute: db ATTR_TEXT
