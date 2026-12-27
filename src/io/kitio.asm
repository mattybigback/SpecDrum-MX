; =============================================================================
; Kits and voices on tape, in the original program's format
;
;   kit     flag $00, 57 bytes: 'c' + 8 x 7-character names (voices 1-8)
;           flag $FF, 21,504 bytes: voices 2, 3, 4, 5, 6, 7, 8, 1
;   voice   flag $00, 8 bytes: group byte $81-$84 + 7-character name
;           flag $FF, the sample (2048 or 3072 bytes, from the group)
;
; The kit sits at KIT_BASE in that same order, so a kit loads and saves as
; one block. Voice 1 is kept with its sign bit flipped (see engine.asm), so
; it is flipped back around saves and after loads.
; =============================================================================

HDR_KIT         equ 'c'
KIT_HDR_LEN     equ 57
VOICE_HDR_LEN   equ 8
VOICE_NAME_LEN  equ 7

; voice_name_ptr: A = voice (1-8) -> HL -> its 7-character name.
; voice_info: A = voice (1-8) -> HL -> group byte, first page, pages.
; Both keep BC and DE, and corrupt AF.
voice_name_ptr:
        ld hl,kit_names - VOICE_NAME_LEN
        push de
        ld de,VOICE_NAME_LEN
        jr voice_table_entry
voice_info:
        ld hl,voice_tab - 3
        push de
        ld de,3
; voice_table_entry: HL -> entry A of the table of DE-byte entries that
; starts at HL + DE. Pops DE.
voice_table_entry:
        add hl,de
        dec a
        jr nz,voice_table_entry
        pop de
        ret

voice_tab:
        db $81, V1_PG, 8
        db $82, V2_PG, 12
        db $82, V3_PG, 12
        db $82, V4_PG, 12
        db $83, V5_PG, 8
        db $83, V6_PG, 8
        db $84, V7_PG, 12
        db $84, V8_PG, 12

; flip_loaded_voice1: a load into the kit has just stopped with IX past the
; last byte it stored. Flip whatever part of voice 1 it wrote. Voice 1 ends
; at the top of memory, so after a load that fills it IX has wrapped to $0000.
; Corrupts AF, HL.
flip_loaded_voice1:
        push ix
        pop hl
        ; fall through

; kit_flip_voice1: toggle the part of voice 1 below HL between the file
; format (signed) and the engine's pre-biased form, from the top down: all
; of it for HL = $0000 (the end of the kit), none for HL at or below voice
; 1's start. Savers call it with the end of the block they save, before and
; after saving it. Corrupts AF, HL.
kit_flip_voice1:
        dec hl
        ld a,h
        cp V1_PG
        ret c                           ; below voice 1: done
        ld a,(hl)
        xor $80
        ld (hl),a
        jr kit_flip_voice1
        ASSERT KIT_END_PG == $100       ; voice 1 ends at the top of memory

; tape_load_kit: wait for a kit, skipping other blocks, and load it. The
; names change only if the samples load (TAPE_OK or TAPE_CHECKSUM). A =
; status, Z if OK.
tape_load_kit:
        ld bc,KIT_HDR_LEN * 256 + $00   ; B = length, C = flag
.find:  call tape_header_load
        ret c                           ; BREAK
        cp HDR_KIT
        jr nz,.find
        ld ix,KIT_BASE
        ld de,KIT_SIZE
        ld hl,kit_names
        ld bc,KIT_HDR_LEN - 1
; tape_load_samples: load the DE bytes at IX (flag $FF) into the kit, and
; flip what it wrote of voice 1. If they load (TAPE_OK or TAPE_CHECKSUM),
; the BC bytes of names after tape_header's first byte go to HL. A =
; status, Z if OK.
tape_load_samples:
        push hl
        push bc
        ld a,$FF
        call tape_load
        push af
        call flip_loaded_voice1
        pop af
        pop bc
        pop de
        cp TAPE_ERR
        jr nc,tape_status
        ld hl,tape_header + 1
        ldir
tape_status:                            ; Z if A is TAPE_OK
        or a
        ret

; tape_load_voice_data: a voice header is in tape_header; load its sample as
; voice A (1-8). TAPE_GROUP if the header's group isn't voice A's, or A
; isn't a voice number (nothing loaded). The name changes only if the sample
; loads (TAPE_OK or TAPE_CHECKSUM); a failed load leaves what did arrive. A =
; status, Z if OK.
tape_load_voice_data:
        ld c,a
        dec a
        cp 8
        ld a,TAPE_GROUP
        jr nc,tape_status               ; not a voice number
        ld a,c
        call voice_info
        ld a,(tape_header)
        cp (hl)
        ld a,TAPE_GROUP
        jr nz,tape_status
        inc hl
        ld a,(hl)                       ; first page
        inc hl
        ld d,(hl)                       ; pages
        ld e,0
        ld ixh,a
        ld ixl,e
        ld a,c
        call voice_name_ptr             ; keeps DE
        ld bc,VOICE_NAME_LEN
        jr tape_load_samples

; tape_save_voice: save voice A (1-8). A = status, Z if OK (TAPE_NOTHING if
; A isn't a voice number).
tape_save_voice:
        ld c,a
        dec a
        cp 8
        ld a,TAPE_NOTHING
        jr nc,tape_status               ; not a voice number
        ld a,c
        push af
        call voice_name_ptr
        ld de,tape_header + 1
        ld bc,VOICE_NAME_LEN
        ldir
        pop af
        call voice_info
        ld a,(hl)
        ld (tape_header),a              ; group
        inc hl
        ld a,(hl)                       ; first page
        inc hl
        ld b,(hl)                       ; pages
        ld c,0
        ld h,a
        ld l,c
        ld ix,tape_header
        ld de,VOICE_HDR_LEN
        xor a
        jr tape_save_blocks

; tape_save_kit: A = status, Z if OK.
tape_save_kit:
        ld ix,kit_hdr
        ld de,KIT_HDR_LEN
        ld hl,KIT_BASE
        ld bc,KIT_SIZE
        xor a
; tape_save_blocks: save the header of DE bytes at IX with flag A, a gap,
; then the BC bytes at HL with flag $FF. Whatever part of voice 1 that block
; holds (all of it for a kit or voice 1) is flipped to the file format for
; the save and back after it. A = status, Z if OK.
tape_save_blocks:
        push hl
        push bc
        call tape_save
        pop de
        pop ix
        ret nz
        call tape_gap
        push ix
        pop hl
        add hl,de                       ; the block's end
        push hl
        call kit_flip_voice1            ; keeps DE and IX
        ld a,$FF
        call tape_save
        pop hl
        push af
        call kit_flip_voice1
        pop af
        ret

; tape_find_voice: wait for a voice header (group $81-$84) and load it into
; tape_header. Other blocks are skipped. A = status (TAPE_OK, or TAPE_BREAK
; with carry).
tape_find_voice:
        ld bc,VOICE_HDR_LEN * 256 + $00 ; B = length, C = flag
.find:  call tape_header_load
        ret c                           ; BREAK
        sub $81
        cp 4
        jr nc,.find
        xor a
        ret

; The kit's names, preceded by the kit header's 'c' so they save as one block.
; tools/build.py fills them from the kit built in (build/gen/kit_names.asm).
kit_hdr:        db HDR_KIT
kit_names:
        INCLUDE "../build/gen/kit_names.asm"
        ASSERT $ - kit_names == 8 * VOICE_NAME_LEN
