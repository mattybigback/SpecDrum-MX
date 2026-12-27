; =============================================================================
; Slot table macros (no bytes). Included before the low code, because
; engine/setup.asm builds the clean slot table and the patch lists there,
; and engine/engine.asm builds the running slot table.
; =============================================================================

; The routine for each slot up to the final slot_control (see eng_start).
        MACRO SLOT_ORDER
        dw slot_channel_a, slot_channel_b, slot_channel_c, slot_tick, slot_fetch
        dw slot_key_scan, slot_key_apply, slot_background_1
        dw slot_channel_a, slot_channel_b, slot_channel_c, slot_tick, slot_fetch
        dw slot_tempo_read, slot_tempo_write, slot_background_2
        dw slot_channel_a, slot_channel_b, slot_channel_c, slot_tick, slot_fetch
        dw slot_key_scan, slot_key_apply, slot_background_3
        dw slot_channel_a, slot_channel_b, slot_channel_c, slot_tick, slot_fetch
        dw slot_idle, slot_background_4
        ENDM

; One entry of a patch list (record_slot_patches, live_slot_patches): the
; slot's offset in slot_table, then its task. Recording and live play reuse
; the song-list, idle and second tempo slots of an 8-pass superframe.
        MACRO RECORD_SLOT pass_number, slot_number, task
        db 2 * (8 * pass_number + slot_number)
        dw task
        ENDM
