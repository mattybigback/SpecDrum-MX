; =============================================================================
; Printing: the print position, strings and numbers, on a screen of 32 columns
; by 24 rows
;
; The machine's own screen file provides print_char (A = a character or a
; glyph, printed at the print position with print_attribute, then
; print_advance; it keeps BC, DE and HL), screen_clear, clear_rows,
; fill_attributes and ATTR_TEXT.
;
; The print position is a row (0-23) and a column (0-31), in print_row and
; print_column; print_attribute is the attribute every printed cell gets.
; Characters are $20-$7F, and codes $80-$8E glyphs (ui/glyphs.asm).
;
; Strings end with 0 and may hold the STR_ control codes below, glyphs, and
; tokens: codes TEXT_TOKEN_FIRST ($8F) to $FF, each one word of
; text_dictionary (ui/text.asm, the TEXT macro). Only print_string decodes
; tokens: print_char never sees one.
;
; Every routine may corrupt AF, BC, DE and HL unless its comment says
; otherwise, and keeps IX, IY and the alternate registers.
; =============================================================================

STR_END         equ $00                 ; end of a string
STR_ATTRIBUTE   equ $10                 ; then the attribute: sets print_attribute
STR_NEWLINE     equ $0D                 ; column 0 of the next row
STR_AT          equ $16                 ; then row, column: moves the print position
STR_CLEAR_TO_END equ $17                ; spaces to the end of the row, then column 0 of the next row

SCREEN_ROWS     equ 24
SCREEN_COLUMNS  equ 32
GLYPH_FIRST     equ $80                 ; the code of the first glyph
        ASSERT GLYPH_FIRST + GLYPH_COUNT == TEXT_TOKEN_FIRST    ; tokens follow the glyphs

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
        jp nz,print_char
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

print_position:                         ; print_at's BC: the column, then the row
print_column:   db 0
print_row:      db 0
print_attribute: db ATTR_TEXT
