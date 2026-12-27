; =============================================================================
; Keyboard: one code per key and shift combination (docs/UI.md, "Keyboard")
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

KEY_NONE        equ 0
KEY_BREAK       equ 3                   ; CS+SPACE
KEY_TRUE_VIDEO  equ 4                   ; CS+3
KEY_INVERSE_VIDEO equ 5                 ; CS+4
KEY_CAPS_LOCK   equ 6                   ; CS+2
KEY_EDIT        equ 7                   ; CS+1
KEY_LEFT        equ 8                   ; CS+5
KEY_RIGHT       equ 9                   ; CS+8
KEY_DOWN        equ 10                  ; CS+6
KEY_UP          equ 11                  ; CS+7
KEY_DELETE      equ 12                  ; CS+0
KEY_ENTER       equ 13
KEY_INSERT      equ 15                  ; CS+9
KEY_SPACE       equ 32
KEY_SYMBOL_SHIFT equ $80                ; ORed into the code of a key with SS

KEY_REPEAT_DELAY_FRAMES equ 16          ; O, P and DELETE repeat after this
KEY_REPEAT_INTERVAL_FRAMES equ 3        ; and then every this many frames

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

; key_wait: waits for a key to go down and returns its code in A (never
; KEY_NONE). A key still held since the last key_wait doesn't count, except
; that O, P and KEY_DELETE repeat: KEY_REPEAT_DELAY_FRAMES after they went
; down, then every KEY_REPEAT_INTERVAL_FRAMES (counted by the ROM's frame
; counter, so the time the caller takes doesn't slow the repeat). A shift
; pressed with a key held makes a new code that counts; a shift let go of
; while the key stays down doesn't (CS+0 then 0 alone is not a 0). Waits
; with HALT, so interrupts must be on. While no key is down, the pattern
; page's help line follows the shifts (pattern_page_help_follow_shifts).
; key_wait_after_release: key_wait_release, then key_wait.
key_wait_after_release:
        call key_wait_release
key_wait:
        call key_read
        ld hl,key_held_code
        cp (hl)
        jr nz,.changed
        ld c,a
        sub 'o'
        cp 2
        jr c,.repeats                   ; O or P
        cp low (KEY_DELETE - 'o')
        jr nz,.wait_frame               ; not a key that repeats, or no key
.repeats:
        inc hl
        inc hl                          ; key_repeat_frame
        ld a,(SV_FRAMES)
        sub (hl)
        jp m,.wait_frame                ; not time yet
        add a,(hl)                      ; SV_FRAMES again
        add a,KEY_REPEAT_INTERVAL_FRAMES
        jr .repeat_store
.changed:
        ld (hl),a                       ; key_held_code
        inc hl                          ; key_held_unshifted_code
        ld b,(hl)                       ; the key that was down
        ld (hl),c                       ; the key down now
        inc hl                          ; key_repeat_frame
        or a
        jr z,.wait_frame                ; let go
        cp c
        jr nz,.counts                   ; with a shift
        cp b
        jr z,.wait_frame                ; the same key, its shift let go of
.counts:
        ld c,a
        ld a,(SV_FRAMES)
        add a,KEY_REPEAT_DELAY_FRAMES
.repeat_store:
        ld (hl),a                       ; key_repeat_frame
        ld a,c
        ret
.wait_frame:
        call pattern_page_help_follow_shifts
        halt
        jr key_wait

; key_wait_release: waits until no key is down (the shifts included).
; Corrupts AF only: it keeps BC, DE and HL (load_save_result_show relies on
; it).
key_wait_release:
        xor a                           ; every half-row
        in a,(PORT_ULA)
        cpl
        and $1F
        jr z,.released
        halt
        jr key_wait_release
.released:
        ld (key_held_code),a            ; KEY_NONE: the next key counts
        ld (key_held_unshifted_code),a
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

key_held_code:  db KEY_NONE             ; the code key_wait last saw down
key_held_unshifted_code: db KEY_NONE    ; and its code without the shift
key_repeat_frame: db 0                  ; SV_FRAMES low byte when it next repeats
        ASSERT key_held_unshifted_code == key_held_code + 1     ; key_wait walks them
        ASSERT key_repeat_frame == key_held_code + 2
