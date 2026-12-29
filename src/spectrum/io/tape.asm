; =============================================================================
; Tape blocks through the ROM's LD-BYTES and SA-BYTES
;
; The ROM routines are called at their usual entry points, so emulator tape
; traps (fast loading) and real tape both work. They return through
; SA/LD-RET, which does RST 8 ("D BREAK - CONT repeats") if SPACE is still
; held. That error is caught with an ERR_SP trap and comes back here as
; TAPE_BREAK instead of ending in BASIC.
;
; Needs IY = SV_IY (the ROM's error handler writes ERR_NR through it) and the
; 48 BASIC ROM paged in (ROM 1 on the 128, ROM 3 on the +2A/+3). On 128K
; machines bank 0 must stay at $C000: the kit lives there.
;
; All routines return A = a status and Z set for TAPE_OK. A status below
; TAPE_ERR means the data is in memory.
;
; A load whose bytes all arrived but whose checksum is wrong gives
; TAPE_CHECKSUM. The original program accepts such blocks without a word, so
; its tapes may hold some: MX keeps the data too (a song must still pass
; song_check) but says so. Headers are a different matter: the loaders hunt
; for them by reading every block, and the first bytes of a longer block
; also "arrive" with a wrong checksum, so a header must load cleanly.
; =============================================================================

TAPE_OK         equ 0
TAPE_CHECKSUM   equ 1                   ; loaded, but the checksum was wrong
TAPE_ERR        equ 2                   ; bad block: wrong flag, cut short
TAPE_BREAK      equ 3                   ; SPACE pressed
TAPE_NOROOM     equ 4                   ; not enough song memory
TAPE_BADSONG    equ 5                   ; loaded, but not a well-formed song
TAPE_NOTHING    equ 6                   ; nothing to save
TAPE_GROUP      equ 7                   ; voice header of another group

; Frames of silence after each saved block: the original's 31 (0.62 s). A
; loader needs the time between blocks to deal with the one it has read.
TAPE_GAP        equ 31

; tape_load: IX = address, DE = length, A = flag.
; Afterwards IX is past the last byte stored, whether or not the load worked.
tape_load:
        ld hl,ROM_LD_BYTES
        scf                             ; load, not verify
        jr tape_rom

; tape_save: IX = address, DE = length, A = flag.
tape_save:
        ld hl,ROM_SA_BYTES
        or a

; HL = ROM routine, A and the carry flag as it wants them.
tape_rom:
        push hl                         ; H: $04 saving (SA-BYTES), $05 loading
        ld bc,(SV_ERR_SP)
        push bc
        ld bc,tape_break
        push bc
        ld (SV_ERR_SP),sp
        call .call_rom
        pop bc                          ; tape_break
        pop bc
        ld (SV_ERR_SP),bc
        pop bc                          ; B = the ROM routine's high byte
        jr nc,.carry_clear              ; (flags kept: carry = loaded)
.ok:    xor a                           ; TAPE_OK, Z
        ret
.call_rom:
        jp (hl)
.carry_clear:
        bit 0,b
        jr z,.ok                        ; SA-BYTES' flags mean nothing
        ASSERT ((ROM_SA_BYTES >> 8) & 1) == 0 && ((ROM_LD_BYTES >> 8) & 1) == 1
        ld a,$7F                        ; SPACE: the ROM checks it too, but
        in a,(PORT_ULA)                 ; emulator tape traps may return
        rra                             ; without going through SA/LD-RET,
        ld a,TAPE_BREAK                 ; and a loader hunting for a header
        jr nc,tape_status_return        ; must still be stoppable
        ld a,d                          ; LD-BYTES counts DE down to 0 once
        or e                            ; every byte is stored
        ld a,TAPE_CHECKSUM
        jr z,tape_status_return
        ld a,TAPE_ERR
; tape_status_return: Z if A is TAPE_OK.
tape_status_return:
        or a
        ret

; The ROM's error handler returns here, with SP just above this address on
; the stack (where tape_rom left it).
tape_break:
        pop bc
        ld (SV_ERR_SP),bc
        pop bc                          ; tape_rom's ROM routine
        ld (iy+0),$FF                   ; ERR_NR: no error
        ld a,TAPE_BREAK
        jr tape_status_return

; tape_header_load: load blocks of flag C and B bytes (1-255) into
; tape_header until one loads cleanly: then no carry, and A = its first
; byte. Other blocks are skipped. Carry, Z and A = TAPE_BREAK if BREAK is
; pressed first. Keeps BC and HL.
; tape_header_load_at: the same into the buffer at HL.
tape_header_load:
        ld hl,tape_header
tape_header_load_at:
        push hl
        pop ix
        ld e,b
        ld d,0
        ld a,c
        push hl
        push bc
        call tape_load
        pop bc
        pop hl
        cp TAPE_BREAK
        scf
        ret z
        or a
        jr nz,tape_header_load_at       ; not a clean block of that length
        ld a,(hl)
        ret

; tape_gap: a short silence between saved blocks (needs interrupts on).
tape_gap:
        ei
        ld b,TAPE_GAP
.wait:  halt
        djnz .wait
        ret
