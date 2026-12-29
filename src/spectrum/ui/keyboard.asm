; =============================================================================
; The Spectrum's keyboard: the machine's half of common/ui/keys.asm
;
; MX reads the keyboard itself, not through the ROM:
;   no key                      KEY_NONE (0)
;   0-9, A-Z                    '0'-'9', 'a'-'z' (lower case)
;   ENTER, SPACE                KEY_ENTER, KEY_SPACE
;   CS + letter                 'A'-'Z' (upper case)
;   CS+0, CS+9, CS+SPACE        KEY_DELETE, KEY_INSERT, KEY_BREAK
;   CS+1 to CS+8                the ROM's codes: KEY_EDIT, KEY_CAPS_LOCK,
;                               KEY_TRUE_VIDEO, KEY_INVERSE_VIDEO, KEY_LEFT,
;                               KEY_DOWN, KEY_UP, KEY_RIGHT
;   CS+ENTER                    KEY_ENTER
;   SS + any key                the key's own code OR KEY_SYMBOL_SHIFT
;   CS and SS together, or a shift on its own: KEY_NONE
; If several keys are down, the first in scan order counts (half-rows $FE
; to $7F, bits 0 to 4).
;
; Every routine may corrupt AF, BC, DE and HL unless its comment says
; otherwise, and keeps IX, IY and the alternate registers.
; =============================================================================

; The codes only the Spectrum's keys give
KEY_TRUE_VIDEO  equ 4                   ; CS+3
KEY_INVERSE_VIDEO equ 5                 ; CS+4
KEY_CAPS_LOCK   equ 6                   ; CS+2
KEY_EDIT        equ 7                   ; CS+1

; key_read: A = the code of the keys down now (no waiting); Z if KEY_NONE.
; C = the code of the key without its shift (KEY_NONE if no key but the
; shifts is down). While A is KEY_NONE, D = the shifts down: 1 SS, 2 CS,
; 3 both.
key_read:
        ld a,$7F                        ; SYMBOL SHIFT: half-row $7F, bit 1
        in a,(PORT_ULA)
        rra
        rra                             ; carry = SS up
        ld a,$FE                        ; CAPS SHIFT: half-row $FE, bit 0
        in a,(PORT_ULA)                 ; (LD and IN keep the carry)
        rla                             ; bit 1 = CS up, bit 0 = SS up
        cpl
        and 3
        ld d,a                          ; D = 1 SS, 2 CS, 3 both
        ld hl,key_codes
        ld b,$FE                        ; the half-row
.half_row:
        ld c,PORT_ULA
        in c,(c)                        ; C = the keys, 0 = down
        ld e,5
.key:   rr c
        jr c,.next_key
        ld a,(hl)
        or a
        jr nz,.found                    ; a shift counts as no key here
.next_key:
        inc hl
        dec e
        jr nz,.key
        rlc b                           ; the next half-row, until $7F is done
        jr c,.half_row
        xor a                           ; KEY_NONE, Z
        ld c,a
        ret
.found: ld c,a                          ; the code without a shift
        dec d
        ret m                           ; no shift: the code, NZ
        jr z,.symbol_shift
        dec d
        jr z,.caps_shift
        ld d,3
        xor a                           ; both shifts: KEY_NONE
        ret
.symbol_shift:
        or KEY_SYMBOL_SHIFT             ; NZ
        ret
.caps_shift:
        cp 'a'
        jr c,.caps_not_letter
        sub 'a' - 'A'                   ; NZ
        ret
.caps_not_letter:
        cp '0'
        jr c,.caps_space_or_enter
        ld e,a
        ld d,0
        ld hl,key_caps_digit_codes - '0'
        add hl,de
        ld a,(hl)
        or a                            ; NZ
        ret
.caps_space_or_enter:
        cp KEY_SPACE
        ret nz                          ; CS+ENTER: KEY_ENTER, NZ
        sub KEY_SPACE - KEY_BREAK       ; KEY_BREAK, NZ
        ret

; The code of each key without a shift, in scan order; 0 for the shifts
key_codes:
        db 0, 'z', 'x', 'c', 'v'                ; $FE (CAPS SHIFT first)
        db 'a', 's', 'd', 'f', 'g'              ; $FD
        db 'q', 'w', 'e', 'r', 't'              ; $FB
        db '1', '2', '3', '4', '5'              ; $F7
        db '0', '9', '8', '7', '6'              ; $EF
        db 'p', 'o', 'i', 'u', 'y'              ; $DF
        db KEY_ENTER, 'l', 'k', 'j', 'h'        ; $BF
        db KEY_SPACE, 0, 'm', 'n', 'b'          ; $7F (SYMBOL SHIFT second)

; CS + digit 0-9
key_caps_digit_codes:
        db KEY_DELETE, KEY_EDIT, KEY_CAPS_LOCK, KEY_TRUE_VIDEO, KEY_INVERSE_VIDEO
        db KEY_LEFT, KEY_DOWN, KEY_UP, KEY_RIGHT, KEY_INSERT
