; =============================================================================
; The song's resolution: its divisions per beat, hidden from the user
; (docs/DATA.md, "Song resolution"). It is raised when a pattern needs a step length the
; song can't make, and lowered by clean up as far as every pattern allows.
; Carry means nothing changed. Where a routine says
; "reason", A then holds EDIT_NOT_POSSIBLE or EDIT_OUT_OF_MEMORY.
; =============================================================================

; The fewest stored passes a division a raise may leave: 8 as played, what
; the MIC pulse, following a clock and realtime record need (ENGINE.md,
; "Shortest division each part needs"). The same as the engine's
; RECORD_MINIMUM_STORED_PASSES.
RESOLUTION_MINIMUM_STORED_PASSES equ 7

; byte_divide: A / B (B 1 or more) -> C = quotient, A = remainder, Z if B
; divides A exactly. Keeps B, DE, HL.
byte_divide:
        ld c,-1
.subtract:
        inc c
        sub b
        jr nc,.subtract
        add a,b
        ret

; least_common_multiple: A, B (1-32) -> A = their least common multiple.
; Carry if it is over 32. Corrupts C, D; keeps B, E, HL.
least_common_multiple:
        ld c,a
.multiple:
        ld d,a                          ; a multiple of the first
.subtract:
        sub b
        jr z,.found                     ; (carry clear)
        jr nc,.subtract
        ld a,d
        add a,c
        cp MAX_DIVISIONS_PER_BEAT + 1
        jr c,.multiple
        scf
        ret
.found: ld a,d
        ret

; tempo_for_raised_resolution: HL = stored passes p, A = k -> HL = p',
; with p' + 1 = (p + 1) / k rounded half up: the song is heard at the same
; speed. Carry if p' is below RESOLUTION_MINIMUM_STORED_PASSES. With p = a ×
; k + b, (p + 1 + k / 2) / k is a, or a + 1 when b + 1 + k / 2 reaches k,
; that is when 2 × (b + 1) reaches k.
tempo_for_raised_resolution:
        ld e,a
        ld d,0
        call divide16                   ; HL = a, DE = b, BC = k (the divisor)
        ld a,e
        inc a
        add a,a                         ; 2 × (b + 1), at most 64
        cp c
        jr c,.rounded
        inc hl
.rounded:                               ; HL = p' + 1
        ASSERT RESOLUTION_MINIMUM_STORED_PASSES + 1 == 8
        ld a,l
        and $F8
        or h                            ; Z if p' + 1 is below 8 (carry clear)
        dec hl
        ret nz
        scf                             ; too fast
        ret

; tempo_for_lowered_resolution: HL = stored passes p, A = k (1-32) -> HL =
; (p + 1) × k - 1 = p × k + k - 1, exact. Carry if that is over 65,535.
; Keeps IX.
tempo_for_lowered_resolution:
        push af
        call multiply_hl_a              ; CHL = p × k, C at most 31; B = 0
        pop de                          ; D = k
        ld e,d
        dec e
        ld d,b
        add hl,de
        ld a,c
        adc a,b                         ; the top byte, at most 31
        add a,$FF                       ; carry if it isn't 0
        ret

; HL -> directory, DE -> first pattern byte, BC = bytes between them.
song_pattern_area:
        ld hl,(SONG_DIRECTORY_POINTER)
        ld de,SONG_PATTERNS_START
        or a
        sbc hl,de
        ld b,h
        ld c,l
        add hl,de
        ret

; song_list_to_pattern_numbers: every song-list step's pattern address
; becomes its pattern number (the high byte 0), so the list survives the
; patterns moving. song_list_to_pattern_addresses turns them back, from
; the directory.
song_list_to_pattern_numbers:
        call list_start                 ; HL -> the first step
.step:  ld a,(hl)
        or a
        ret z
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        push hl
        call pattern_number_at_address  ; every step plays a filed pattern
        pop hl
        ld (hl),0
        dec hl
        ld (hl),a
        inc hl
        inc hl
        jr .step

song_list_to_pattern_addresses:
        call list_start                 ; HL -> the first step
.step:  ld a,(hl)
        or a
        ret z
        inc hl
        ld a,(hl)                       ; the pattern number
        push hl
        call pattern_entry_find         ; HL = its address
        ex de,hl
        pop hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        jr .step

; song_directory_rebuild: walks the patterns in entry order and points each
; entry at its pattern; an empty slot at where its pattern would go.
song_directory_rebuild:
        call song_directory
        ld de,SONG_PATTERNS_START       ; DE -> the next pattern
        inc b
        jr .count
.entry: ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld a,(hl)                       ; beats per bar: 0 for an empty slot
        inc hl
        or a
        jr z,.count
.skip:  ld a,(de)
        inc de
        rla
        jr nc,.skip                     ; past its terminator
.count: djnz .entry
        ret

; song_resolution_raise: E = new divisions per beat d' = k × d, with k 2
; or more and d' at most 32, in a song with a filed pattern
; (grid_set_step_code asks only for those, with its pattern open).
; Checks everything first: k × L at most 1,023 for every pattern, room for
; (k - 1) × the divisions, and the tempo kept (at least
; RESOLUTION_MINIMUM_STORED_PASSES). Then stores the step codes worked out
; at d, so no pattern's grid changes, and spreads every division over k in
; one backwards pass (the division, then k - 1 empty ones), which needs no
; buffer: the destination never overtakes the source. Carry, reason.
song_resolution_raise:
        ld a,e
        ld (resolution_divisions),a
        call current_song_ix            ; (corrupts DE)
        ld b,(ix+4)
        call byte_divide                ; C = k
        ld a,c
        ld (resolution_factor),a
        ld hl,0
        push hl                         ; the divisions, summed first
        xor a
.pattern:
        inc a
        call pattern_find               ; BC = L, 0 if empty; carry past the directory
        jr c,.check_room
        pop hl
        add hl,bc
        push hl
        ld h,b
        ld l,c
        ld a,(resolution_factor)
        call multiply_hl_a              ; HL = k × L, below 32,768
        ld de,-(MAX_DIVISIONS + 1)
        add hl,de
        jr c,.too_long                  ; k × L would pass 1,023
        ld a,(pattern_number)           ; as pattern_find left it
        jr .pattern
.too_long:
        pop hl
        jp pattern_refused
.check_room:
        call store_free
        ex (sp),hl                      ; HL = the divisions; the free bytes kept
        ld a,(resolution_factor)
        dec a
        call multiply_hl_a              ; CHL = (k - 1) × the divisions; B = 0
        ld (resolution_growth),hl
        ex de,hl
        pop hl
        or a
        sbc hl,de
        ld a,b
        sbc a,c                         ; carry if the store's free bytes are fewer
        ld a,EDIT_OUT_OF_MEMORY
        ret c
        ld hl,(SONG_STORED_PASSES)
        ld a,(resolution_factor)
        call tempo_for_raised_resolution
        jp c,pattern_refused            ; too fast
        ld (resolution_passes),hl
        ; Nothing below can fail. Every filed pattern without a step code
        ; gets the one worked out at the current resolution.
        xor a
.mark:  inc a
        cp MAX_PATTERNS + 1
        jr z,.marked
        push af
        call grid_open
        call nc,grid_mark_step_code
        pop af
        jr .mark
.marked:
        call song_list_to_pattern_numbers ; IX -> the song (list_start)
        call song_pattern_area          ; BC = the pattern bytes
        push bc
        push hl                         ; the directory before
        ld de,(resolution_growth)
        add hl,de
        ld (SONG_DIRECTORY_POINTER),hl  ; the directory after (store_grow doesn't read it)
        dec hl
        ex (sp),hl                      ; where the last byte goes, for later
        push hl
        ld b,d
        ld c,e                          ; the growth
        call store_grow                 ; move the directory and list up
        pop hl
        dec hl                          ; HL -> the last pattern byte
        pop de                          ; DE -> where it goes
        pop bc                          ; at least one: the caller's pattern
.spread:
        bit 7,(hl)
        jr nz,.copy                     ; a terminator stays as it is
        ld a,(resolution_factor)
        dec a
        push bc
        ld b,a
        xor a
.empty: ld (de),a
        dec de
        djnz .empty
        pop bc
.copy:  ldd
        jp pe,.spread
        ; fall through

; The end of a raise or a lower: the patterns are in place.
resolution_finish:
        call song_directory_rebuild     ; IX -> the song, and pattern_entry_find
        call song_list_to_pattern_addresses ; leaves it there
        ld a,(resolution_divisions)
        ld (ix+4),a
        ld hl,(resolution_passes)
        jp song_passes_store            ; (carry clear from the list's end)

; song_resolution_lower: lowers the song to what song_resolution_lowest
; has just found (resolution_divisions = d / k, resolution_factor = k, and
; resolution_passes = (p + 1) × k - 1, which keeps the heard speed exactly).
; Keeps every k-th division of each pattern, and its terminator, in one
; forward pass, and frees the rest. Does nothing if it found none (k = 1);
; k > 1 means the song has a filed pattern. Returns no carry either way.
song_resolution_lower:
        ld a,(resolution_factor)
        cp 2
        ccf
        ret nc
        call song_list_to_pattern_numbers ; IX -> the song (list_start)
        call song_pattern_area
        ld h,d
        ld l,e                          ; HL, DE -> the patterns, BC = their bytes
.keep:  ld a,(hl)
        ldi
        jp po,.kept                     ; the last terminator
        rla
        jr c,.keep                      ; a terminator: the next pattern
        ld a,(resolution_factor)
        dec a
.drop:  inc hl                          ; the k - 1 empty divisions after it
        dec bc
        dec a
        jr nz,.drop
        jr .keep
.kept:  ld (SONG_DIRECTORY_POINTER),de  ; store_shrink doesn't read the directory
        or a                            ; HL -> the directory now
        sbc hl,de
        ld b,h
        ld c,l
        ex de,hl
        call store_shrink
        jr resolution_finish

; song_resolution_lowest: -> E = the lowest divisions per beat the song can
; be lowered to: its own if it can't be, or if it has no filed pattern (a
; new song keeps the resolution its first pattern's default needs). R is
; the least common multiple of every filed pattern's code's requirement
; (stored, or worked out, so clean up never lowers a demo song); the
; candidates are d / k for each k dividing d / R, the largest k first.
; Leaves resolution_divisions and resolution_factor (k, 1 if none) for
; song_resolution_lower, and the grid on another pattern.
song_resolution_lowest:
        ld a,1
        ld (resolution_requirement),a   ; lcm(1, r) = r
        dec a
.pattern:
        inc a
        cp MAX_PATTERNS + 1
        jr z,.requirements_done
        push af
        call grid_open
        jr c,.next_pattern
        ld a,(grid_step_code)
        call step_code_requirement      ; B = r
        ld a,(resolution_requirement)
        call least_common_multiple      ; at most the song's divisions
        ld (resolution_requirement),a
.next_pattern:
        pop af
        jr .pattern
.requirements_done:                     ; IX -> the song (grid_open)
        ld a,(resolution_requirement)   ; 1 too with no filed pattern: then
        ld b,a                          ; allows refuses every k
        ld a,(ix+4)
        call byte_divide                ; C = d / R
        ld b,c                          ; B = k, from the largest
.candidate:
        ld a,b
        cp 2
        jr c,.own
        ld a,c
        push bc
        call byte_divide                ; Z if k divides d / R; carry always
        ld a,b
        call z,song_resolution_allows   ; carry unless k is allowed
        pop bc
        jr nc,.found
        dec b
        jr .candidate
.found: ld a,(ix+4)                     ; (IX from allows, B = k)
        call byte_divide                ; C = d / k
        ld a,c
        ld (resolution_divisions),a
        ld e,a
        ret
.own:   ld a,b                          ; k = 1 (R divides d): the song's own
        ld (resolution_factor),a
        jr .found

; song_resolution_allows: A = k (2 or more, dividing d), IX -> the song
; (song_resolution_lowest's candidates). Carry unless the
; passes (p + 1) × k - 1 fit 16 bits (left in resolution_passes) and one
; scan finds every pattern's length a multiple of k and every hit on a
; division at a multiple of k.
song_resolution_allows:
        ld (resolution_factor),a
        ld hl,(SONG_STORED_PASSES)
        call tempo_for_lowered_resolution
        ret c
        ld (resolution_passes),hl       ; for song_resolution_lower
        call song_pattern_area
        ex de,hl                        ; HL -> the patterns, BC = their bytes
        ld a,b
        or c
        scf
        ret z                           ; no patterns: never lowered
        ld a,(resolution_factor)
        dec a
        ld e,a
        ld d,0                          ; D = divisions to the next coarse one
.byte:  ld a,(hl)
        inc hl
        or a
        jr z,.empty
        inc d
        dec d
        scf
        ret nz                          ; a hit, or a length, between coarse divisions
        rla
        jr c,.next                      ; a terminator: the next pattern starts at 0
.empty: dec d
        jp p,.next
        ld d,e                          ; k - 1 to the next
.next:  dec bc
        ld a,b
        or c
        jr nz,.byte
        ret

; grid_set_step_code: A = step code: the open pattern's step length; its
; hits stay where they are in time. If the song can't
; make the code, its resolution is raised to lcm(d, r) first; if that
; passes 32, it is lowered as clean up would and then raised. Carry, reason:
; a raise refused after a lowering leaves the song lowered, which changes
; nothing heard or seen. The grid is open again either way. No carry: B =
; 1 if the resolution changed, else 0.
grid_set_step_code:
        ld (resolution_code),a
        call step_code_requirement      ; B = r
        jp c,pattern_refused
        ld a,(grid_pattern_number)      ; raising and lowering open others
        ld (resolution_pattern_number),a
        ld a,(grid_beat_divisions)
        ld e,a
        call least_common_multiple      ; keeps B and E
        jr c,.lower_first
        cp e
        ld b,0
        jr z,.write                     ; r divides d
.raise: ld e,a
        call resolution_undo_open
        call song_resolution_raise
        jr c,.reopen
        ld b,1
.write: push bc
        ld a,(resolution_pattern_number)
        call pattern_locate             ; HL + BC -> the terminator
        ld a,(resolution_code)
        call terminator_store_step_code ; (carry clear)
        jr .reopen_with_flags
.lower_first:
        push bc
        call song_resolution_lowest     ; E
        pop bc
        ld a,e
        call least_common_multiple      ; keeps B and E
        jr c,.refused
        call resolution_undo_open
        push af
        call song_resolution_lower      ; can't fail
        pop af
        jr .raise
.refused:
        ld a,EDIT_NOT_POSSIBLE
        scf
.reopen:
        push bc
.reopen_with_flags:
        push af
        ld a,(resolution_pattern_number)
        call grid_open
        pop af
        pop bc
        ret

; resolution_undo_open: before a raise or lower, which changes every
; pattern: the undo copy becomes the whole song (it was the pattern).
; Keeps AF, BC, DE.
resolution_undo_open:
        push af
        push bc
        push de
        call undo_open_whole_song
        pop de
        pop bc
        pop af
        ret

resolution_divisions:       db 0        ; the new divisions per beat
resolution_factor:          db 0        ; k
resolution_code:            db 0        ; grid_set_step_code's code
resolution_requirement:     db 0        ; R, 1 before the first pattern
resolution_pattern_number:  db 0        ; grid_set_step_code's pattern
resolution_growth:          dw 0        ; the bytes a raise adds
resolution_passes:          dw 0        ; the new stored passes
