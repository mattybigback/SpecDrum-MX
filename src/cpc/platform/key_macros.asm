; =============================================================================
; What the shared key and page code (common/ui/keys.asm, pages.asm) does the
; CPC's way: each is a routine of ui/keyboard.asm or ui/keyboard_clock.asm,
; described there.
; =============================================================================

        MACRO KEY_REPEATS
        call key_repeats
        ENDM

        MACRO KEY_TICKS
        call key_ticks
        ENDM

        MACRO KEY_ANY_DOWN
        call key_any_down
        ENDM

        MACRO KEY_WAIT_IDLE
        call key_wait_idle
        ENDM

        MACRO KEY_COMMAND
        call key_command
        ENDM

        MACRO KEY_COMMAND_OR_RETURN
        call key_command
        or a
        ret z
        ENDM
