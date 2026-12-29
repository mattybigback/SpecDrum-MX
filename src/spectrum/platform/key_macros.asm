; =============================================================================
; What the shared key and page code (common/ui/keys.asm, pages.asm) does the
; Spectrum's way, as macros so that none costs a call. Every one keeps DE and
; HL.
; =============================================================================

KEY_REPEAT_DELAY_TICKS equ 16           ; in frames: O, P and DELETE repeat after this
KEY_REPEAT_INTERVAL_TICKS equ 3         ; and then every this many

; A = a key's code without its shift: Z if it repeats while held. Keeps A, BC.
        MACRO KEY_REPEATS
        cp 'o'
        jr z,.known
        cp 'p'
        jr z,.known
        cp KEY_DELETE
.known:
        ENDM

; A = the low byte of the clock: the ROM's frame counter. Keeps BC.
        MACRO KEY_TICKS
        ld a,(SV_FRAMES)
        ENDM

; NZ while any key is down, the shifts included; A = 0 if none is. Keeps BC.
        MACRO KEY_ANY_DOWN
        xor a                           ; every half-row
        in a,(PORT_ULA)
        cpl
        and $1F
        ENDM

; Waits for the next frame, so interrupts must be on. Keeps every register.
        MACRO KEY_WAIT_IDLE
        halt
        ENDM

; A = a key_wait code -> A = the code the pages act on: here the same one.
        MACRO KEY_COMMAND
        ENDM

; The same, but returning if the key does nothing: here none does.
        MACRO KEY_COMMAND_OR_RETURN
        ENDM
