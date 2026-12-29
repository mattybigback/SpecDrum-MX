; =============================================================================
; Waiting for keys, and repeating them
;
; The machine's own keyboard file provides:
;   key_read        A = the code of the keys down now, without waiting; Z if
;                   KEY_NONE. C = that code without its shift. With KEY_NONE,
;                   D = the shifts down, 0 for none. Keeps IX, IY.
;   pattern_page_help_follow_shifts
;                   called each time key_wait waits, D = the shifts down, as
;                   key_read gives it: shows the help for their keys. Keeps
;                   IX, IY.
; Its platform/key_macros.asm provides, as macros:
;   KEY_ANY_DOWN    NZ while any key is down, the shifts included; A = 0 if
;                   none is. Keeps BC, DE, HL.
;   KEY_REPEATS     A = a key's code without its shift: Z if it repeats while
;                   held. Keeps A, BC, DE, HL.
;   KEY_TICKS       A = the low byte of a steady clock. Keeps BC, DE, HL.
;   KEY_WAIT_IDLE   waits for the clock to move on; may do a page's own work.
;   KEY_COMMAND     A = a key_wait code -> A = the code the pages act on,
;                   KEY_NONE if it does nothing (for pages/pattern.asm).
;   KEY_COMMAND_OR_RETURN  the same, but returns from the routine it is in if
;                   the key does nothing (for ui/pages.asm).
; and KEY_REPEAT_DELAY_TICKS and KEY_REPEAT_INTERVAL_TICKS, the wait before the
; first repeat (under 128) and between repeats, in that clock's ticks.
;
; The codes: '0'-'9', 'a'-'z', 'A'-'Z' (with a shift), punctuation as itself,
; and the KEY_ codes below.
; =============================================================================

KEY_NONE        equ 0
KEY_BREAK       equ 3
KEY_LEFT        equ 8
KEY_RIGHT       equ 9
KEY_DOWN        equ 10
KEY_UP          equ 11
KEY_DELETE      equ 12
KEY_ENTER       equ 13
KEY_INSERT      equ 15
KEY_SPACE       equ 32
KEY_SYMBOL_SHIFT equ $80                ; ORed into the code of a second function

; key_wait: waits for a key to go down and returns its code in A (never
; KEY_NONE). A key still held since the last key_wait doesn't count, except
; that the keys key_repeats names go on counting while held: first after
; KEY_REPEAT_DELAY_TICKS, then every KEY_REPEAT_INTERVAL_TICKS, so the time
; the caller takes doesn't slow the repeat. A shift pressed with a key held
; makes a new code that counts; a shift let go of while the key stays down
; doesn't.
; key_wait_after_release: key_wait_release, then key_wait.
key_wait_after_release:
        call key_wait_release
key_wait:
        call key_read
        ld hl,key_held_code
        cp (hl)
        jr nz,.changed
        KEY_REPEATS                ; no key doesn't repeat
        jr nz,.wait
        ld c,a
        inc hl
        inc hl                          ; key_repeat_tick
        KEY_TICKS
        sub (hl)
        jp m,.wait                      ; not time yet
        add a,(hl)                      ; the clock again
        add a,KEY_REPEAT_INTERVAL_TICKS
        jr .repeat_store
.changed:
        ld (hl),a                       ; key_held_code
        inc hl                          ; key_held_unshifted_code
        ld b,(hl)                       ; the key that was down
        ld (hl),c                       ; the key down now
        inc hl                          ; key_repeat_tick
        or a
        jr z,.wait                      ; let go
        cp c
        jr nz,.counts                   ; with a shift
        cp b
        jr z,.wait                      ; the same key, its shift let go of
.counts:
        ld c,a
        KEY_TICKS
        add a,KEY_REPEAT_DELAY_TICKS
.repeat_store:
        ld (hl),a                       ; key_repeat_tick
        ld a,c
        ret
.wait:  call pattern_page_help_follow_shifts
        KEY_WAIT_IDLE
        jr key_wait

; key_wait_release: waits until no key is down (the shifts included).
; Corrupts AF only: it keeps BC, DE and HL.
key_wait_release:
        KEY_ANY_DOWN
        jr z,.released
        KEY_WAIT_IDLE
        jr key_wait_release
.released:
        ld (key_held_code),a            ; KEY_NONE: the next key counts
        ld (key_held_unshifted_code),a
        ret

key_held_code:  db KEY_NONE             ; the code key_wait last saw down
key_held_unshifted_code: db KEY_NONE    ; and its code without the shift
key_repeat_tick: db 0                   ; the clock's low byte when it next repeats
        ASSERT key_held_unshifted_code == key_held_code + 1     ; key_wait walks them
        ASSERT key_repeat_tick == key_held_code + 2
