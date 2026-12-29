; =============================================================================
; Where RUN"MX starts (from tape, 3 bytes on), and what stays resident of starting up: the kit's
; names and the DAC. The rest is boot.asm, which the undo area takes over.
; =============================================================================

program_start:
        xor a                           ; from disc
        jr program_begin
program_start_from_tape:                ; a tape file's entry address
        ld a,1
        ASSERT program_start_from_tape - program_start == 3
program_begin:
        ld sp,STACK_TOP
        jp boot                         ; A = not 0 from tape

VOICE_NAME_LEN  equ 7
KIT_VOICE_1_BYTES equ 2048              ; voice 1 is last in the kit

; The kit's names, voices 1 to 8, as the file has them
kit_names:      ds 8 * VOICE_NAME_LEN, ' '

; voice_name_ptr: A = voice (1-8) -> HL -> its name. Keeps BC, DE.
voice_name_ptr:
        push de
        ld hl,kit_names - VOICE_NAME_LEN
        ld de,VOICE_NAME_LEN
.next:  add hl,de
        dec a
        jr nz,.next
        pop de
        ret

; kit_flip_voice1: change voice 1 between the file's form (signed) and the one
; with its sign bit flipped, which the AmDrum needs (ENGINE.md).
kit_flip_voice1:
        ld hl,KIT_END - KIT_VOICE_1_BYTES
        ld bc,KIT_VOICE_1_BYTES
.byte:  ld a,(hl)
        xor $80
        ld (hl),a
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,.byte
        ret

output_dac:     db DAC_AMDRUM

; what the data layer keeps for pages that aren't written
songs_end       equ SONG_STORE          ; no song until one is loaded
