; =============================================================================
; machine_detect - tell a 48K machine from a 128K-class one (128/+2/+2A/+3)
;
; Writes a marker into bank 0 at C000, pages bank 1 in and checks whether the
; marker is still visible. On a 48K machine port 7FFD does nothing, so the same
; RAM stays at C000 and the marker is seen again.
;
; Entry: interrupts disabled. Exit: A = MACHINE_48 or MACHINE_128,
;        bank 0 paged at C000, 48 BASIC ROM selected. Corrupts BC, DE, HL.
; =============================================================================
machine_detect:
        ld bc, PORT_7FFD
        ld de, %00010000 * 256 + %00010001  ; D: ROM 1 (48 BASIC), bank 0; E: bank 1
        out (c), d
        ld hl, $C000
        ld a, (hl)                      ; keep bank 0's byte
        push af
        ld (hl), $A5
        out (c), e                      ; bank 1
        ld a, (hl)
        push af
        ld (hl), $5A                    ; bank 1 gets a different value
        out (c), d                      ; back to bank 0
        ld a, (hl)
        cp $A5                          ; still $A5? Then banking works
        jr nz, .is48
        out (c), e
        pop af
        ld (hl), a                      ; restore bank 1's byte
        out (c), d
        pop af
        ld (hl), a                      ; restore bank 0's byte
        ld a, d
        ld (SV_BANKM), a
        ld a, MACHINE_128
        ret
.is48:
        pop af                          ; on 48K both pushes hold the same RAM byte
        pop af
        ld (hl), a                      ; restore the original byte
        xor a                           ; MACHINE_48
        ret
        ASSERT MACHINE_48 == 0
