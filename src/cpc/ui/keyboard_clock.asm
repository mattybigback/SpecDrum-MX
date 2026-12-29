; =============================================================================
; The clock key repeats are timed with: the firmware's, 300 ticks a second.
; Its interrupts must be on.
; =============================================================================

KL_TIME_PLEASE  equ $BD0D               ; DEHL = the ticks since switching on

KEY_REPEAT_DELAY_TICKS equ 96           ; 0.32 s, as on the Spectrum
KEY_REPEAT_INTERVAL_TICKS equ 18        ; then every 0.06 s

; key_ticks: A = the clock's low byte. Keeps BC, DE, HL.
key_ticks:
        push de
        push hl
        call KL_TIME_PLEASE
        ld a,l
        pop hl
        pop de
        ret

; key_wait_idle: until the next interrupt.
key_wait_idle:
        halt
        ret
