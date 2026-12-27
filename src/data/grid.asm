; =============================================================================
; Pattern grid. A step code describes a view onto the stored divisions.
; Opening a pattern never writes it, even if its step length is inferred.
; See docs/DATA.md for the encoding and inference order.
; =============================================================================

STEP_CODE_NOT_SET equ $0F
GRID_STEPS_PER_PAGE equ 8

; Bits 2-7 = required divisions per beat, bits 0-1 = divisions per step at
; that resolution. Within each feel the bases run from 1/4 to 1/32.
; Aligned so the table never crosses a page, whatever comes before it.
        ALIGN 8
step_code_table:
        db 1*4+1, 2*4+1, 4*4+1, 8*4+1      ; straight
        db 3*4+2, 3*4+1, 6*4+1, 12*4+1     ; triplet
STEP_CODE_COUNT equ $ - step_code_table
        ASSERT high step_code_table == high ($ - 1)

; A division holds one drum per channel. The two eight-entry tables map
; channel fields to voice bits, with unused codes silent as in playback.
division_channel_b_voices:
        db 0,2,0,0,4,0,0,8
division_channel_c_voices:
        db 0,16,32,64,128,0,0,0
        ASSERT high division_channel_b_voices == high ($ - 1)

; A = step code -> B = required resolution, C = divisions at that
; resolution. Carry for an unknown code. Keeps DE and HL.
step_code_requirement:
        cp STEP_CODE_COUNT
        ccf
        ret c
        push hl
        add a,low step_code_table
        ld l,a
        ld h,high step_code_table
        ld a,(hl)
        and 3
        ld c,a
        xor (hl)
        rrca
        rrca                            ; (carry clear: both bits were 0)
        ld b,a
        pop hl
        ret

; A = code, E = divisions per beat (1-32) -> A = divisions per step.
; Carry for an unknown code or a step that doesn't fit. Keeps BC, DE and HL
; so the caller can try another candidate with the same pattern.
step_code_divisions:
        push bc
        push de
        call step_code_requirement
        jr c,.done
        ld a,e
        ld d,0
.divide:
        inc d
        sub b
        jr c,.done
        jr nz,.divide
.multiply:
        add a,d
        dec c
        jr nz,.multiply
.done:
        pop de
        pop bc
        ret

; These two come after some code, not with the tables above: the page
; boundary near the tables moves with the engine's length, and this way it
; falls in code, not in a table, for a wider range of lengths.
voice_division_codes:
        db $01,$02,$08,$0E,$10,$20,$30,$40
voice_channel_masks:
        db $FE,$F1,$F1,$F1,$8F,$8F,$8F,$8F
        ASSERT high voice_division_codes == high ($ - 1)

; A terminator $D0-$DF holds the code in bits 1-3; bit 0 is ignored.
; Any other terminator holds none. Both conversions keep BC, DE and HL.
terminator_step_code:
        sub $D0                         ; a byte below $D0 wraps to $30 or more
        cp $10
        jr c,.present
        ld a,STEP_CODE_NOT_SET * 2
.present:
        and $1E                         ; (bit 4 is clear below $10)
        rrca
        ret

step_code_terminator:
        add a,a
        add a,$D0
        ret

; Prefer a straight sixteenth. Skip 1/4T: a pattern that fits it always
; fits 1/8T, which comes first.
step_code_preference:
        db 2,1,0, 6,5, 3,7, STEP_CODE_NOT_SET

; HL -> first division, BC = length, E = divisions per beat -> A = code.
; D remembers the first possible code for a pattern with off-grid hits.
; Swap the pattern pointer on the stack with the candidate pointer in HL.
step_code_infer:
        push hl
        ld hl,step_code_preference
        ld d,$FF
.try:
        ld a,(hl)
        cp STEP_CODE_NOT_SET
        jr z,.fallback
        call step_code_divisions
        jr c,.next
        bit 7,d
        jr z,.scan
        ld d,(hl)
.scan:
        ex (sp),hl
        push hl
        push bc
        push de
        ld e,a
.step:
        ld d,e
.advance:
        inc hl                          ; the first division can hold anything
        dec bc
        ld a,b
        or c
        jr z,.done
        dec d
        jr z,.step
        ld a,(hl)
        or a
        jr z,.advance
.done:                                  ; Z if we reached the end
        pop de
        pop bc
        pop hl
        ex (sp),hl
        ld a,(hl)
        jr z,.return
.next:
        inc hl
        jr .try
.fallback:
        ld a,d
.return:
        pop hl
        ret

; A = pattern number -> IX points to the song, grid fields below filled.
; Carry if the song or pattern is missing. Only retain a stored code that
; can be represented at this resolution.
grid_open:
        call pattern_locate
        ret c
        ld d,a
        ld e,(ix+4)
        ld (grid_beat_divisions),de     ; divisions per beat and beats per bar
        push de
        push hl
        add hl,bc
        ld a,(hl)
        pop hl
        call terminator_step_code
        ld d,a
        call step_code_divisions
        ld a,d
        jr nc,.ready
        call step_code_infer
        ld d,STEP_CODE_NOT_SET
.ready:
        ld l,d
        ld h,a
        ld (grid_stored_step_code),hl   ; stored and effective codes
        call step_code_divisions
        ld (grid_step_divisions),a
        ld e,a
        ld d,0
        ld h,b
        ld l,c
        dec hl
        call divide16                   ; last step = (length - 1) / step length
        inc hl
        ld (grid_step_count),hl
        dec hl
        ASSERT GRID_STEPS_PER_PAGE == 8
        DUP 5
        add hl,hl                       ; H = last step / 8
        EDUP
        inc h
        ld a,h
        ld (grid_page_count),a
        pop de
        ld a,d
        ld l,e
        ld h,b                          ; B = 0 from divide16's divisor
        call multiply_hl_a
        ld (grid_bar_divisions),hl
        ; Keep our own copy. Subsequent pattern lookups use pattern_locate.
        ASSERT pattern_start == pattern_number + 1 && pattern_length == pattern_start + 2
        ld hl,pattern_number
        ld de,grid_pattern_number
        ld c,5                          ; B = 0 and carry clear for a 16-bit product
        ldir
        ret

; HL = step index (from zero) -> HL = address, DE = position, BC = length.
; Reject even a 16-bit index whose product would wrap into the pattern.
; Carry if past the end, and then B = 0.
grid_step_range:
        ld a,(grid_step_divisions)
        call multiply_hl_a
        ld a,c                          ; high byte of the product
        or a
        scf
        ret nz
        ex de,hl
        ld hl,(grid_length_divisions)
        sbc hl,de                       ; remaining length - 1, carry if past end
        ret c
        inc hl
        ld a,(grid_step_divisions)
        ld c,a                          ; B = 0 from multiply_hl_a
        sbc hl,bc
        jr nc,.whole
        add a,l                         ; restore remaining length (< one step)
        ld c,a
.whole:
        ld hl,(grid_pattern_address)
        add hl,de
        ret

; A = division -> A = one bit per voice (bit 0 = voice 1). Keeps BC, DE, HL.
division_voices:
        push hl
        push bc
        ld h,high division_channel_c_voices
        rrca
        ld b,a                          ; the division rotated right once
        rrca
        rrca
        rrca
        and 7
        add a,low division_channel_c_voices
        ld l,a
        ld c,(hl)
        ld a,b
        and 7
        add a,low division_channel_b_voices
        ld l,a
        ld a,b
        rlca                            ; carry = voice 1
        ld a,c
        adc a,(hl)
        pop bc
        pop hl
        ret

; HL -> first division, BC = count (1-32). D = first division's voices,
; E = union of all later voices, HL just past the step. Working backwards
; leaves the first division in D and the union before adding it in E.
grid_step_voices:
        add hl,bc
        push hl
        ld b,c
        xor a
.division:
        ld e,a
        dec hl
        ld a,(hl)
        or a
        call nz,division_voices
        ld d,a
        or e
        djnz .division
        pop hl
        ret

; HL -> division, A = voice (1-8). Keep the other channels and bit 7.
; Set replaces any voice on the channel. Clear removes only this voice,
; and gives Z if it was there (NZ if not). Both keep BC, DE and HL.
division_voice_set:
        push bc
        call division_voice_fields
        or b
        jr division_voice_write
division_voice_clear:
        push bc
        call division_voice_fields
        ld c,a
        xor (hl)                        ; the drum on this channel
        cp b
        ld a,c
        jr nz,division_voice_keep
division_voice_write:
        ld (hl),a
division_voice_keep:
        pop bc
        ret

; B = voice code, A = division with this channel cleared.
division_voice_fields:
        push hl
        add a,(low voice_division_codes) - 1
        ld l,a
        ld h,high voice_division_codes
        ld b,(hl)
        add a,voice_channel_masks - voice_division_codes
        ld l,a
        ld a,(hl)
        pop hl
        and (hl)
        ret

; =============================================================================
; Grid edits. Each works on the open grid (grid_open first) and
; ends in grid_store_step_code, which stores the step code in the
; terminator if none was stored, wherever the edit left the pattern, and
; opens it again. So a
; pattern's grid never changes under the user once it has been edited.
; Carry means nothing changed; where a routine says "reason", A is then
; EDIT_NOT_POSSIBLE or EDIT_OUT_OF_MEMORY.
; =============================================================================

GRID_FILL_STEPS equ 0
GRID_FILL_BEATS equ 1
GRID_FILL_BARS  equ 2
GRID_LENGTH_STEPS_MAXIMUM equ 32

; grid_store_step_code: write grid_step_code into the open pattern's
; terminator unless it holds a code already, and open the pattern again.
; The end of every edit, which may have moved or resized the pattern, so
; it finds the pattern again first. Carry clear.
grid_store_step_code:
        ld a,(grid_pattern_number)
        call pattern_locate             ; HL = start, BC = divisions
        call grid_mark_step_code_at
        ld a,(grid_pattern_number)
        jp grid_open

; grid_mark_step_code: the same for the pattern just opened, where
; grid_open found it, without opening it again. Corrupts AF, HL.
grid_mark_step_code:
        ld hl,(grid_pattern_address)
        ld bc,(grid_length_divisions)
grid_mark_step_code_at:                 ; HL + BC -> the terminator
        ld a,(grid_stored_step_code)
        cp STEP_CODE_NOT_SET
        ret nz
        ld a,(grid_step_code)
        ; fall through
; terminator_store_step_code: A = step code, HL + BC -> a terminator: the
; code goes in it. HL -> it, A = the terminator byte. NC, NZ.
terminator_store_step_code:
        add hl,bc
        call step_code_terminator
        ld (hl),a
        ret

; grid_step_toggle: HL = step number, A = drum (1-8). If the drum sounds
; anywhere in the step it is cleared from every division of the step;
; otherwise it goes on the step's first division, replacing its channel's
; drum there. A = 1 if the drum is now on, 0 if off. Carry if the step is
; past the end.
grid_step_toggle:
        push af
        call grid_step_range            ; HL -> the step, BC = its divisions
        pop de                          ; D = the drum
        ret c
        push hl
        ld b,c                          ; 1-32 divisions
        ld e,b                          ; E = the count, plus 1 for each division that held the drum
.clear: ld a,d
        call division_voice_clear       ; Z if it took the drum out
        jr nz,.next
        inc e
.next:  inc hl
        djnz .clear
        pop hl
        ld a,e
        cp c                            ; NC: E is at least the count
        ld a,0
        jr nz,.done                     ; it was there: now off
        ld a,d
        call division_voice_set         ; (carry clear)
        ld a,1
.done:  push af                         ; carry clear
        call grid_store_step_code
        pop af
        ret

; grid_fill: A = drum (1-8), C = GRID_FILL_STEPS, GRID_FILL_BEATS or
; GRID_FILL_BARS: the drum goes on division 0 and on every step, beat or
; bar after it, replacing its channel's drum there (never toggled).
grid_fill:
        push af                         ; the drum
        ld a,c
        ld bc,(grid_bar_divisions)
        cp GRID_FILL_BARS
        jr z,.interval
        ld hl,grid_step_divisions
        or a
        jr z,.byte_interval
        ld hl,grid_beat_divisions
.byte_interval:
        ld c,(hl)
        ld b,0
.interval:                              ; BC = divisions between hits
        ld de,(grid_pattern_address)
        ld hl,(grid_length_divisions)   ; HL = divisions from here to the end
.hit:   pop af
        push af
        ex de,hl
        call division_voice_set         ; keeps BC, DE, HL
        add hl,bc                       ; the next hit (carry clear)
        ex de,hl
        sbc hl,bc
        jr c,.done                      ; past the end
        jr nz,.hit
.done:  pop af
        jp grid_store_step_code

; grid_rotate_left: the open pattern's divisions rotate left by one step
; (s mod L divisions), in place, by three reversals: no buffer.
grid_rotate_left:
        call grid_rotation_divisions    ; DE = s mod L
        ld hl,(grid_pattern_address)
        push hl                         ; the first division
        add hl,de
        push hl                         ; the first division of the rest
        dec hl
        ex de,hl
        ld hl,(grid_pattern_address)
        call divisions_reverse          ; the divisions that wrap round
        ld hl,(grid_length_divisions)
        pop de                          ; DE -> the first of the rest
        pop bc
        push bc
        add hl,bc
        dec hl                          ; HL -> the last division
        push hl
        ex de,hl
        call divisions_reverse          ; the rest
        pop de
        pop hl
        call divisions_reverse          ; the whole pattern
        jp grid_store_step_code

; grid_rotation_divisions: DE = the divisions a rotation by one step moves
; by, s mod L.
grid_rotation_divisions:
        ld a,(grid_step_divisions)
        ld l,a
        ld h,0
        ld de,(grid_length_divisions)
        jp divide16

; grid_rotate_drum_left: A = drum (1-8): only its hits rotate left by one
; step (s mod L divisions), replacing its channel's drum where they land.
; In place, in two passes: each hit is cleared and its new division marked
; in bit 7, which only a terminator has, then the drum goes on every
; marked division. The marks never outlive the routine.
grid_rotate_drum_left:
        push af                         ; the drum
        call grid_rotation_divisions
        ld hl,(grid_length_divisions)
        ld b,h
        ld c,l                          ; BC = the divisions still to look at
        or a
        sbc hl,de
        ld de,(grid_pattern_address)
        add hl,de
        ex de,hl                        ; HL -> the first division, DE -> where its hit goes
.division:
        push hl
        add hl,bc                       ; the terminator (carry clear)
        sbc hl,de
        pop hl
        jr nz,.inside
        ld de,(grid_pattern_address)    ; round to the start
.inside:
        pop af
        push af
        call division_voice_clear       ; Z if it took the drum out
        jr nz,.next
        ex de,hl
        set 7,(hl)
        ex de,hl
.next:  inc hl
        inc de
        dec bc
        ld a,b
        or c
        jr nz,.division
        ld bc,(grid_length_divisions)   ; HL -> the terminator: back to the start
.place: dec hl
        pop af
        push af
        bit 7,(hl)
        res 7,(hl)                      ; (keeps the flags)
        call nz,division_voice_set      ; keeps BC, HL
        dec bc
        ld a,b
        or c
        jr nz,.place
        pop af
        jp grid_store_step_code

; divisions_reverse: HL -> the first byte, DE -> the last: reverses them in
; place (nothing if DE < HL). Corrupts AF, C.
divisions_reverse:
        or a
        sbc hl,de
        add hl,de
        ret nc                          ; they have met
        ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        dec de
        jr divisions_reverse

; grid_insert_step: HL = step number (0 to grid_step_count): a step of empty
; divisions goes in before it; at the end for the step after the last.
; Carry, reason: past that step, past 1,023 divisions or no room.
grid_insert_step:
        push hl
        call grid_step_range            ; DE = the step's position
        pop hl
        jr nc,.position
        ld de,(grid_step_count)
        or a
        sbc hl,de
        jp nz,pattern_refused           ; past the step after the last
        ld de,(grid_length_divisions)   ; the step after the last: at the end
.position:
        ld a,(grid_step_divisions)
        ld c,a
        ld b,0
grid_insert_divisions:                  ; DE = position, BC = divisions
        ld a,(grid_pattern_number)
        call pattern_insert_divisions   ; reason: past 1,023 divisions, or no room
        ret c
        jp grid_store_step_code

; grid_delete_step: HL = step number: its divisions go (fewer for a partial
; last step). Carry, reason: past the end, or it is the only step.
grid_delete_step:
        call grid_step_range            ; DE = position, BC = divisions
        ld a,EDIT_NOT_POSSIBLE
        ret c
grid_delete_divisions:                  ; DE = position, BC = divisions
        ld a,(grid_pattern_number)
        call pattern_delete_divisions   ; refuses to leave nothing (reason in A)
        ret c
        jp grid_store_step_code

; grid_length_maximum: A = the most steps N allows, min(32, 1,023 / s).
; s is at most 32 (at most 32 divisions a beat), so that is 32, or 31 for
; s = 32. Corrupts F only.
        ASSERT MAX_DIVISIONS / 31 >= GRID_LENGTH_STEPS_MAXIMUM && MAX_DIVISIONS / 32 == GRID_LENGTH_STEPS_MAXIMUM - 1
        ASSERT MAX_DIVISIONS_PER_BEAT == 32
grid_length_maximum:
        ld a,(grid_step_divisions)
        cp 32
        ld a,GRID_LENGTH_STEPS_MAXIMUM
        ret nz
        dec a
        ret

; grid_length_for_steps: A = steps -> DE = steps × s, HL = the open
; pattern's length - DE: carry if DE is longer, Z if they are the same.
; Corrupts BC.
grid_length_for_steps:
        ld l,a
        ld h,0
        ld a,(grid_step_divisions)
        call multiply_hl_a
        ex de,hl
        ld hl,(grid_length_divisions)
        or a
        sbc hl,de
        ret

; grid_cut_is_empty: A = steps -> Z if every division a cut to that many
; steps would remove is 0 (Z too if nothing would be cut).
grid_cut_is_empty:
        call grid_length_for_steps      ; DE = the new length
        jr c,.nothing_cut
        ld b,h
        ld c,l
        ld hl,(grid_pattern_address)
        add hl,de
.division:
        ld a,b
        or c
        ret z
        ld a,(hl)
        or a
        ret nz
        inc hl
        dec bc
        jr .division
.nothing_cut:
        xor a
        ret

; grid_set_length: A = steps (2 to grid_length_maximum): the pattern
; becomes steps × s divisions, empty ones added at the end or the last ones
; cut. Carry, reason: out of range, or no room.
grid_set_length:
        ld b,a                          ; B = steps
        call grid_length_maximum        ; keeps B
        cp b
        jp c,pattern_refused            ; past the maximum
        ld a,b
        cp 2
        jp c,pattern_refused
        call grid_length_for_steps      ; DE = the new length L'
        jp z,grid_store_step_code
        ld b,h
        ld c,l
        jr nc,grid_delete_divisions     ; cut L - L' at L'
        add hl,de
        ex de,hl                        ; DE = L, HL = L'
        or a
        sbc hl,de
        ld b,h
        ld c,l
        jp grid_insert_divisions        ; L' - L at L

; grid_set_beats_per_bar: A = beats per bar (1-32). Only the directory
; entry changes (and the step code is stored). Carry, reason, out of range.
grid_set_beats_per_bar:
        ld b,a
        dec a
        cp MAX_BEATS_PER_BAR
        jp nc,pattern_refused
        push bc
        ld a,(grid_pattern_number)
        call pattern_locate             ; DE -> the entry
        pop bc
        inc de
        inc de
        ld a,b
        ld (de),a
        jp grid_store_step_code

grid_pattern_number:   db 0
grid_pattern_address:  dw 0
grid_length_divisions: dw 0
grid_stored_step_code: db STEP_CODE_NOT_SET
grid_step_code:        db 0
grid_step_divisions:   db 0
grid_step_count:       dw 0
grid_page_count:       db 0
grid_beat_divisions:   db 0
grid_beats_per_bar:    db 0
grid_bar_divisions:    dw 0
