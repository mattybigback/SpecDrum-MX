; =============================================================================
; The CPC's keyboard (docs/KEYMAP.md): the machine's half of
; src/common/ui/keys.asm
;
; key_read gives the key pressed. key_command turns that into the code the
; pages act on, so a text field sees what was typed and a page sees what it
; does. The keypad's keys give the digits and point they show.
;
; The keys are read from the matrix directly, with interrupts briefly off,
; and interrupts are on afterwards.
;
; Every routine may corrupt AF, BC, DE and HL unless its comment says
; otherwise, and keeps IX, IY and the alternate registers.
; =============================================================================

KEY_OUTPUT      equ 16                  ; a command only: change the DAC

PPI_PORT_A_HIGH equ $F4                 ; high bytes of the PPI's ports
PPI_PORT_C_HIGH equ $F6
PPI_CONTROL_HIGH equ $F7
KEYBOARD_LINES  equ 10
SHIFT_LINE      equ 2
SHIFT_BIT       equ 5
CONTROL_BIT     equ 7                   ; on the same line, and unused
JOYSTICK_LINE   equ 9                   ; DEL is its bit 7

; key_scan: key_lines = the matrix, a set bit for each key down.
key_scan:
        di
        ld bc,PPI_PORT_A_HIGH * 256 + 14        ; the sound chip's keyboard register
        out (c),c
        ld bc,PPI_PORT_C_HIGH * 256 + $C0       ; the chip latches it
        out (c),c
        ld bc,PPI_PORT_C_HIGH * 256
        out (c),c
        ld bc,PPI_CONTROL_HIGH * 256 + $92      ; port A in
        out (c),c
        ld hl,key_lines
        ld e,$40                        ; read the chip; line 0
        ld d,KEYBOARD_LINES
.line:  ld b,PPI_PORT_C_HIGH
        out (c),e
        ld b,PPI_PORT_A_HIGH
        in a,(c)                        ; 0 = down
        cpl
        ld (hl),a
        inc hl
        inc e
        dec d
        jr nz,.line
        ld bc,PPI_CONTROL_HIGH * 256 + $82      ; port A out, as the firmware has it
        out (c),c
        ld bc,PPI_PORT_C_HIGH * 256
        out (c),c
        ei
        ret

; key_read: A = the code of the keys down now (no waiting); Z if KEY_NONE.
; C = the code without SHIFT. With KEY_NONE, D = 2 if SHIFT is down, else 0.
; If several keys are down, the first in the matrix's order counts.
key_read:
        call key_scan
key_read_lines:                         ; the same from key_lines as it is
        ld hl,key_lines + SHIFT_LINE
        ld d,0
        bit SHIFT_BIT,(hl)
        jr z,.shift_noted
        ld d,2
.shift_noted:
        ld a,(hl)
        and low ~(1 << SHIFT_BIT | 1 << CONTROL_BIT)
        ld (hl),a
        ld hl,key_lines + JOYSTICK_LINE
        ld a,(hl)
        and $80                         ; the joystick is not the keyboard
        ld (hl),a
        push de                         ; D = SHIFT
        ld hl,key_codes
        ld de,key_lines
        ld b,KEYBOARD_LINES
.next_line:
        ld a,(de)
        ld c,a
        inc de
        push de
        ld e,8
.key:   rr c
        jr nc,.next_key
        ld a,(hl)
        or a
        jr nz,.found                    ; a key with no meaning is passed over
.next_key:
        inc hl
        dec e
        jr nz,.key
        pop de
        djnz .next_line
        pop de
        xor a                           ; KEY_NONE, Z
        ld c,a
        ret
.found: pop de
        pop de
        ld c,a
        bit 1,d
        jr z,.done
        cp KEY_DELETE
        jr z,.insert
        cp 'a'
        jr c,.done
        sub 'a' - 'A'
.done:  or a
        ret
.insert:
        ld a,KEY_INSERT
        jr .done

; key_any_down: NZ while any key of the keyboard is down. Keeps BC, DE, HL.
key_any_down:
        push bc
        push de
        push hl
        call key_scan
        ld hl,key_lines
        ld b,JOYSTICK_LINE
        xor a
.line:  or (hl)
        inc hl
        djnz .line
        ld b,a
        ld a,(hl)
        and $80                         ; DEL
        or b
        pop hl
        pop de
        pop bc
        ret

; key_repeats: A = a key's code without SHIFT: Z if it repeats while held.
key_repeats:
        cp KEY_DELETE
        ret z
        cp KEY_LEFT
        jr c,.no
        cp KEY_UP + 1
        jr nc,.no
        cp a                            ; Z: an arrow
        ret
.no:    or a
        ret nz                          ; NZ, A as it was
        cp 1                            ; no key: NZ too
        ret

; key_command: A = a code from key_wait -> A = what the pages act on, and Z if
; it does nothing. Codes the table doesn't name are themselves.
key_command:
        ld hl,key_commands
        ld b,a
.entry: ld a,(hl)
        or a
        jr z,.unchanged
        inc hl
        cp b
        jr z,.found
        inc hl
        jr .entry
.found: ld a,(hl)
        or a
        ret
.unchanged:
        ld a,b
        or a
        ret

; key, command (0: nothing)
key_commands:
        db KEY_SPACE, 'd'               ; play / stop
        db KEY_LEFT, 'o'                ; previous
        db KEY_RIGHT, 'p'               ; next
        db 'd', KEY_NONE
        db 'o', KEY_OUTPUT
        db 'p', KEY_NONE
        db 'J', 'j' + KEY_SYMBOL_SHIFT  ; SHIFT's second functions
        db 'K', 'k' + KEY_SYMBOL_SHIFT
        db 'L', 'l' + KEY_SYMBOL_SHIFT
        db 'S', 's' + KEY_SYMBOL_SHIFT
        db 'V', 'v' + KEY_SYMBOL_SHIFT
        db 'Z', 'z' + KEY_SYMBOL_SHIFT
        db 0

; The code of each key without SHIFT: a line of the matrix in each row, bit 0
; first. 0: no meaning.
key_codes:
        db KEY_UP, KEY_RIGHT, KEY_DOWN, '9', '6', '3', KEY_ENTER, '.'
        db KEY_LEFT, 0, '7', '8', '5', '1', '2', '0'            ; bit 1: COPY
        db 0, 0, KEY_ENTER, 0, '4', 0, 0, 0                     ; CLR [ RETURN ] f4
        db 0, '-', 0, 'p', 0, 0, 0, '.'
        db '0', '9', 'o', 'i', 'l', 'k', 'm', 0
        db '8', '7', 'u', 'y', 'h', 'j', 'n', KEY_SPACE
        db '6', '5', 'r', 't', 'g', 'f', 'b', 'v'
        db '4', '3', 'e', 'w', 's', 'd', 'c', 'x'
        db '1', '2', KEY_BREAK, 'q', 0, 'a', 0, 'z'             ; bit 2: ESC
        db 0, 0, 0, 0, 0, 0, 0, KEY_DELETE
        ASSERT $ - key_codes == KEYBOARD_LINES * 8

key_lines:      ds KEYBOARD_LINES
