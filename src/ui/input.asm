; =============================================================================
; Input: numbers, names and yes / no (docs/UI.md, "Input"; KEYMAP.md, "Input")
;
; A field starts as a flashing ? (ATTR_INPUT). Then it shows what has been
; typed. CS+0 (KEY_DELETE) removes the last character, ENTER accepts and
; BREAK cancels. Each routine shows its own keys on the help line with
; help_show, so the page manager puts the page's help back afterwards. The
; field is left as it was last drawn: the caller draws what belongs there.
; Carry set on return means cancelled: nothing changed.
;
; Every routine may corrupt AF, BC, DE and HL unless its comment says
; otherwise, and keeps IX, IY and the alternate registers.
; =============================================================================

INPUT_NAME_LENGTH_MAX equ 8             ; an SD file's name
INPUT_BUFFER_LENGTH equ INPUT_NAME_LENGTH_MAX   ; a number needs 3 digits and its marker
INPUT_MARKER_MORE equ '_'               ; after the digits: another may follow
INPUT_MARKER_FULL equ '.'               ; after the digits: the number is full

; input_number: B = row, C = column of the field, HL = minimum, DE =
; maximum (minimum <= maximum <= 999). Asks for a number. After the digits
; typed the field shows INPUT_MARKER_MORE, or INPUT_MARKER_FULL when one
; more digit would pass the maximum (or after a leading 0); a digit is
; ignored then. ENTER accepts a number from minimum to maximum; one outside
; is refused, and the field goes back to ?. The field is as wide as the
; maximum's digits and the marker.
; Returns HL = the number, carry clear. Carry set for BREAK, or for a 0
; typed first when the minimum is above 0 (the original's escape).
; input_number_from_one: input_number with the minimum 1.
input_number_from_one:
        ld hl,1
input_number:
        ld (input_field_position),bc
        ld (input_minimum),hl
        ld (input_maximum),de
        push de
        ex de,hl                        ; DE = the minimum
        ld hl,input_number_help_start   ; " TYPE minimum-maximum  CS+0 DEL"
        ld a,HELP_LINE_HANDLER          ; as help_show
        call help_line_with_number
        pop de                          ; the maximum
        ld hl,input_number_help_end
        call print_number_then_string   ; C = the maximum's digits
        inc c                           ; and the marker
        ld a,c
        ld (input_field_width),a
.empty: xor a
        ld (input_count),a
.show:  call input_number_value         ; HL = the number, B = digits, DE -> after them
        ld c,INPUT_MARKER_MORE
        jr z,.marker                    ; nothing typed yet
        ld a,h
        or l
        jr z,.full                      ; a leading 0: nothing may follow it
        push de
        call input_times_ten            ; no carry: the number is below 1,000
        ex de,hl
        ld hl,(input_maximum)
        sbc hl,de                       ; carry if the number x 10 > maximum
        pop de
        jr nc,.marker
.full:  ld c,INPUT_MARKER_FULL
.marker:
        ld a,c
        ld (input_number_marker),a
        ld (de),a                       ; shown after the digits
        ld a,b
        or a
        jr z,.draw                      ; the ?
        inc b                           ; the digits and the marker
.draw:  call input_field_draw
.key:   call input_key                  ; returns itself for BREAK
        jr z,.show                      ; CS+0
        cp KEY_ENTER
        jr z,.enter
        sub '0'
        cp 10
        jr nc,.key                      ; not a digit
        ld c,a
        ld a,(input_number_marker)
        cp INPUT_MARKER_FULL
        jr z,.key
        ld a,(input_count)
        or c
        jr nz,.append                   ; not a 0 typed first
        ld hl,(input_minimum)
        ld a,h
        or l
        scf
        ret nz                          ; 0 when the minimum is above 0: cancelled
.append:                                ; never full: the marker is FULL first
        ld a,c
        add a,'0'
        call input_append
        jr .show
.enter: call input_number_value         ; no carry
        jr z,.key                       ; nothing typed: ENTER does nothing
        ld de,(input_minimum)
        sbc hl,de
        jr c,.empty                     ; below the minimum: refused
        add hl,de                       ; no carry
        ex de,hl                        ; DE = the number
        ld hl,(input_maximum)
        sbc hl,de
        jr c,.empty                     ; above the maximum: refused
        ex de,hl                        ; HL = the number, carry clear
        ret

; input_name: B = row, C = column of the field, HL -> the name, E = its
; length (1-INPUT_NAME_LENGTH_MAX). Asks for a name: letters (lower case, upper case with CS),
; digits, SPACE, '.' (SS+M) and '-' (SS+J), up to E of them; more are
; ignored. ENTER accepts: the name is written then, padded with spaces.
; Carry set (and the name unchanged) for BREAK (A = KEY_BREAK), or for
; ENTER with nothing typed (A = 0).
input_name:
        ld (input_field_position),bc
        ld (input_name_address),hl
        ld a,e
        ld (input_field_width),a
        ld hl,input_name_help
        call help_show
        xor a
        ld (input_count),a
.show:  ld a,(input_count)
        ld b,a
        call input_field_draw
.key:   call input_key                  ; returns itself for BREAK
        jr z,.show                      ; CS+0
        cp KEY_ENTER
        jr z,.enter
        ld c,'.'
        cp 'm' + KEY_SYMBOL_SHIFT
        jr z,.character
        ld c,'-'
        cp 'j' + KEY_SYMBOL_SHIFT
        jr z,.character
        ld c,a
        cp ' '
        jr c,.key                       ; another control key
        cp KEY_SYMBOL_SHIFT
        jr nc,.key                      ; another SS key
.character:                             ; C = the character
        ld a,c
        call input_append
        jr z,.key                       ; full
        jr .show
.enter: ld a,(input_count)
        or a
        scf
        ret z                           ; nothing typed: the name stays
.pad:   ld a,' '                        ; padded with spaces
        call input_append
        jr nz,.pad                      ; until the field is full: no carry
        ld hl,input_buffer
        ld de,(input_name_address)
        ld a,(input_field_width)
        ld c,a
        ld b,0
        ldir                            ; keeps the carry clear: accepted
        ret

; input_confirm: HL -> the question (a string) for the help line. Waits
; until no key is down, then for one key. Carry clear for Y (y or CS+Y),
; carry set for any other key.
input_confirm:
        call help_show
        jr input_confirm_key
; input_confirm_with_number: HL -> two strings, DE = a number: input_confirm
; with the question help_line_with_number shows (" Erase pattern 3? Y/N"):
; the same keys and result.
input_confirm_with_number:
        ld a,HELP_LINE_HANDLER
        call help_line_with_number
; input_confirm_key: input_confirm with the question already on the help
; line: the same keys and result.
input_confirm_key:
        call key_wait_after_release
        or 'a' - 'A'                    ; Y and y alike
        cp 'y'
        ret z                           ; carry clear
        scf
        ret

; input_field_draw: B = how many characters of input_buffer to show (0 for
; the flashing ?). Prints them at input_field_position, then spaces to
; input_field_width. Leaves print_attribute ATTR_TEXT.
input_field_draw:
        ld hl,(input_field_position)
        ld (print_position),hl
        ld hl,input_buffer
        ld a,b
        or a
        ld a,ATTR_TEXT
        jr nz,.attribute
        dec hl                          ; input_question_mark
        inc b
        ld a,ATTR_INPUT
.attribute:
        ld (print_attribute),a
        ld a,(input_field_width)
        sub b
        ld c,a                          ; the spaces after them
        call print_characters           ; all printable; keeps C
        ld a,ATTR_TEXT
        ld (print_attribute),a
        ld b,c
        jp print_spaces

; input_number_value: HL = the number the digits typed make, B = how many
; there are, Z if none; DE -> input_buffer after them. Carry clear.
input_number_value:
        ld hl,0
        ld de,input_buffer
        ld a,(input_count)
        ld b,a
        or a
        ret z
        push bc
.digit: ld a,(de)
        inc de
        sub '0'
        push de
        call input_times_ten
        ld e,a
        ld d,0
        add hl,de
        pop de
        djnz .digit
        pop bc
        inc b
        dec b                           ; NZ
        ret

; input_times_ten: HL = HL x 10. Corrupts DE; keeps A, BC.
input_times_ten:
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        add hl,hl
        ret

; input_append: A = a character: unless the field is full (input_count is
; input_field_width: Z, nothing changes), it goes after those typed and
; input_count goes up one, NZ. No carry. Corrupts DE, HL; keeps A, BC.
input_append:
        ld hl,input_count
        ld e,a
        ld a,(input_field_width)
        cp (hl)
        ld a,e
        ret z                           ; full
        ld e,(hl)
        inc (hl)                        ; NZ
        ld d,0
        inc hl
        inc hl                          ; input_buffer
        add hl,de
        ld (hl),a
        ret

; input_key: waits for a key (key_wait). BREAK returns from the input
; routine that called it, with carry set (and A = KEY_BREAK): cancelled.
; CS+0 removes the last character typed, if there is one, and returns Z.
; Any other key: A = its code, NZ. Call it only with nothing else on the
; stack.
input_key:
        call key_wait
        cp KEY_BREAK
        jr z,.cancel
        cp KEY_DELETE
        ret nz
        ld hl,input_count
        ld a,(hl)
        or a
        ret z                           ; nothing to remove
        dec (hl)
        xor a                           ; Z
        ret
.cancel:
        pop hl                          ; not back to the input routine
        scf
        ret

input_number_help_start:
        TEXT " TYPE "                  ; then the minimum
        db 0
        db "-", 0                       ; then the maximum
input_name_help:
        TEXT " TYPE  . SS+M  - SS+J"
input_number_help_end:
        TEXT "  CS+0 DEL"
input_accept_help:
        db STR_NEWLINE
        TEXT " ENTER OK  BREAK CANCEL"
        db 0

input_field_position: dw 0              ; as print_position: the column, then the row
input_field_width: db 0                 ; cells
input_minimum:  dw 0
input_maximum:  dw 0
input_name_address: dw 0
input_number_marker: db INPUT_MARKER_MORE
input_count:    db 0                    ; characters typed
input_question_mark: db '?'             ; shown, flashing, before anything is typed
input_buffer:   ds INPUT_BUFFER_LENGTH  ; must follow input_question_mark
        ASSERT input_buffer == input_count + 2  ; input_append steps to it
