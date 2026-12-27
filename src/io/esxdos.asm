; =============================================================================
; esxDOS detection
; =============================================================================

ESXDOS_GET_SET_DRIVE equ $89
INTERFACE1_CHANNELS_ADDRESS equ $5CF0    ; CHANS after Interface 1 makes its variables

; Query the default drive (A = 0) without changing it. An unhandled RST 8
; runs the Spectrum's ROM error restart. Give it our address to unwind to
; and restore the BASIC variables that the restart and SET-STK can change.
; Called at boot with the 48 BASIC ROM selected and interrupts off. Returns
; with interrupts off and IY restored. Other registers may change.
esxdos_probe:
        ld hl,(SV_CHANS)
        ld de,INTERFACE1_CHANNELS_ADDRESS
        or a
        sbc hl,de
        jr nz,.query
        ; An active Interface 1 takes RST 8 as one of its own hooks.
        xor a
        ld (esxdos_drive),a
        ret
.query:
        ld hl,(SV_X_PTR)
        push hl
        ld hl,(SV_STKEND)
        push hl
        ld hl,(SV_MEM)
        push hl
        ld hl,(SV_ERR_SP)
        push hl
        ld a,(SV_ERR_NR)
        push af
        push iy
        ld hl,.rom_error
        push hl
        ld (SV_ERR_SP),sp
        xor a
        rst $08
        db ESXDOS_GET_SET_DRIVE
        di
        pop hl                          ; the ROM trap's address, if unused
        jr nc,.restore
.rom_error:
        xor a
.restore:
        ld (esxdos_drive),a
        pop iy
        pop af
        ld (SV_ERR_NR),a
        pop hl
        ld (SV_ERR_SP),hl
        pop hl
        ld (SV_MEM),hl
        pop hl
        ld (SV_STKEND),hl
        pop hl
        ld (SV_X_PTR),hl
        ret

esxdos_drive: db 0                      ; default drive at boot, 0 if unavailable
