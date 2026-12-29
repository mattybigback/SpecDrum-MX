; =============================================================================
; Patterns of the current song
;
; A song's patterns are numbered 1-64 by their directory entry. Entry n holds
; the pattern's address and its beats per bar; beats per bar 0 means the slot
; is empty, and then the address is where the pattern would go. Patterns lie
; in memory in number order, so an empty slot points at the next filed
; pattern (or at the directory if there is none). A pattern is one byte per
; division (bit 7 clear) and a terminator (bit 7 set) whose low bits are kept
; as they are, for byte-exact files.
;
; Every routine keeps that layout, so songs stay loadable by the original.
; Carry set means the operation could not be done and nothing changed.
; =============================================================================

MAX_PATTERNS    equ 64
MAX_DIVISIONS   equ 1023                ; the original's limit
        ASSERT PATTERN_BYTES_MAXIMUM == MAX_DIVISIONS + 1  ; memmap.asm's scratch area
MAX_BEATS_PER_BAR equ 32
PATTERN_TERMINATOR equ $80              ; bit 7 ends a pattern; MX's own has no step code

; Why an edit was refused (A, with carry, where a routine says "reason").
EDIT_NOT_POSSIBLE  equ 1
EDIT_OUT_OF_MEMORY equ 2

; The format of a new pattern in a song with no pattern to copy it from:
; 16 steps in 4/4, of the first step length the song can make
; (pattern_defaults). The code is for when there's no song at all.
PATTERN_DEFAULT_STEPS          equ 16
PATTERN_DEFAULT_STEP_CODE      equ 2
PATTERN_DEFAULT_BEATS_PER_BAR  equ 4

; pattern_find: A = pattern number (1-64) -> HL = start, BC = divisions,
; DE -> directory entry, A = beats per bar, Z if the slot is empty (then
; BC = 0). Carry if there is no current song or the number is 0 or beyond
; the directory. Leaves IX = the song.
pattern_find:
        call pattern_entry_find
        ret c
        ld bc,0
        ret z
        push hl
.scan:  bit 7,(hl)
        jr nz,.found
        inc hl
        inc bc
        jr .scan
.found: pop hl                          ; NZ from BIT, NC from pattern_entry_find
        ret

; pattern_entry_find: pattern_find without measuring the pattern: HL =
; start, DE -> entry, A = beats per bar, Z if empty, carry as pattern_find.
; Corrupts BC. Leaves IX = the song.
pattern_entry_find:
        ld (pattern_number),a
        call song_directory
        ret c
        dec a
        cp b
        ccf
        ret c                           ; 0 (-> 255) or beyond the count
        ld e,a
        call list_entry_address         ; HL -> the entry
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)                       ; beats per bar
        dec hl
        dec hl
        ex de,hl                        ; HL = start, DE -> entry
        or a                            ; Z if empty, NC
        ret

; pattern_locate: pattern_find, keeping the results in pattern_start and
; pattern_length. Carry if the slot is empty too.
pattern_locate:
        call pattern_find
        ret c
        scf
        ret z
        ld (pattern_start),hl
        ld (pattern_length),bc
        or a
        ret

; Set up song_insert_bytes / song_remove_bytes for a change inside the
; located pattern: the later directory entries and every pointer from the
; next pattern on move. DE = a position in the pattern -> HL -> it, BC =
; edit_count.
pattern_after_me:
        ld a,(pattern_number)
        ld (edit_first_entry),a         ; entries after this one (0-based)
        ld hl,(pattern_start)
        push hl
        ld bc,(pattern_length)
        add hl,bc
        inc hl                          ; where the next pattern starts
        ld (edit_threshold),hl
        pop hl
        add hl,de
        ld bc,(edit_count)
        ret

; pattern_store: file a pattern. A = pattern number (1-64), HL = source
; (BC divisions followed by a terminator byte), BC = divisions (1-1023),
; E = beats per bar (1-32). Replaces the pattern if the slot is filed.
; The directory grows if the number is past its end. The source must not be
; inside the song store. Carry, reason (nothing changed).
pattern_store:
        push hl
        call pattern_reserve            ; HL -> the pattern, BC = divisions
        pop de
        ret c
        ex de,hl
        inc bc
        ldir
        ret                             ; (carry clear from pattern_reserve)

; pattern_reserve: A = pattern number (1-64), BC = divisions (1-1023),
; E = beats per bar (1-32) -> HL -> the pattern: BC zero divisions and a
; $80 terminator. A filed slot is resized in place, so the song steps that
; play it go on playing it; an empty one gets the pattern where it points.
; The directory grows if the number is past its end. BC is kept. Carry,
; reason (nothing changed).
pattern_reserve:
        call .check_arguments
        ld a,EDIT_NOT_POSSIBLE
        ret c
        ; room needed: new directory entries, plus the pattern (all of it if
        ; the slot is empty, the growth if it is filed)
        ld a,(pattern_number)
        call pattern_find               ; IX -> the song; Z if empty
        ld hl,(edit_count)
        jr c,.past_directory
        jr z,.whole                     ; empty slot (A = 0: no new entries)
        xor a                           ; no new entries (carry clear)
        sbc hl,bc                       ; growth
        jr c,.enough                    ; it shrinks
        jr .room
.past_directory:                        ; A = the number - 1 (pattern_entry_find)
        sub (ix+5)
        inc a                           ; the new entries
        ld e,a
        ld d,0
        add hl,de
        add hl,de
        add hl,de                       ; 3 bytes each
.whole: inc hl                          ; and the whole pattern
.room:  push hl
        call store_free                 ; keeps A; carry clear
        pop bc
        sbc hl,bc
        ld e,a
        ld a,EDIT_OUT_OF_MEMORY
        ret c                           ; not enough
        ld a,e
.enough:                                ; A = the new entries
        ; grow the directory: new empty entries at its end
        or a
        jr z,.filed
        push af
        call list_start                 ; HL = the end of the directory
        ld de,(SONG_DIRECTORY_POINTER)  ; empty slots point at the directory
        ld a,(pattern_number)
        ld (ix+5),a                     ; (store_grow moves only what follows)
        pop af
        push de
        push hl
        push af
        ld c,a
        add a,a
        add a,c
        ld c,a
        ld b,0                          ; 3 bytes each (at most 192)
        call store_grow                 ; no pointer points into the directory
        pop bc                          ; B = the new entries
        pop hl
        pop de
.new:   ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (hl),0
        inc hl
        djnz .new
.filed: ld a,(pattern_number)
        call pattern_locate             ; HL = the start, BC = the length;
        jr c,.empty                     ; carry if empty
        ; replace: resize the old pattern to the new length at its start,
        ; as all of it is cleared below
        push hl
        push bc
        call pattern_after_me           ; BC = edit_count
        pop hl
        or a
        sbc hl,bc                       ; length - new length
        ld b,h
        ld c,l
        pop hl                          ; the start
        jr z,.clear
        jr nc,.remove
        xor a
        sub c
        ld c,a
        sbc a,a
        sub b
        ld b,a                          ; new length - length
        jr .insert
.remove:
        call song_remove_bytes
        jr .clear
.empty: ; insert the whole pattern where the slot points
        ld (pattern_start),hl
        ld a,(pattern_number)
        ld (edit_first_entry),a
        ld (edit_threshold),hl
        ld bc,(edit_count)
        inc bc
.insert:
        call song_insert_bytes          ; (room checked)
.clear: ; the start hasn't moved: clear the pattern, then the entry
        ld hl,(pattern_start)
        ld bc,(edit_count)
        call divisions_clear
        ld (hl),PATTERN_TERMINATOR
        ld a,(pattern_number)
        call pattern_entry_find         ; HL = the start, DE -> the entry, NC
        inc de
        inc de
        ld a,(edit_beats)
        ld (de),a
        ld bc,(edit_count)
        ret

; Argument checks for pattern_reserve: carry if wrong. Leaves IX = the song.
.check_arguments:
        ld (pattern_number),a
        ld (edit_count),bc
        dec a
        cp MAX_PATTERNS
        ccf
        ret c                           ; pattern 0 or over 64
        ld a,e
        ld (edit_beats),a
        dec a
        cp MAX_BEATS_PER_BAR
        ccf
        ret c                           ; beats per bar 0 or over 32
        ld h,b
        ld l,c
        dec hl
        ld de,-MAX_DIVISIONS
        add hl,de
        ret c                           ; divisions 0 or over 1,023
        jp current_song_ix              ; carry if there is no song

; pattern_erase: A = pattern. Every step that plays it is removed from the
; song list, then the pattern; its slot becomes empty and keeps pointing where
; it was (now at the next pattern). The original does the same, but misses a
; step that directly follows one it removed, leaving it pointing at the next
; pattern; here every such step goes. Carry if the slot is already empty.
pattern_erase:
        call pattern_locate             ; HL = the start, DE -> the entry
        ret c
        push de
        ex de,hl
        call list_remove_pattern        ; (only the list moves)
        call pattern_after_me
        pop de
        inc de
        inc de
        xor a
        ld (de),a                       ; beats per bar 0 = empty
        ld hl,(pattern_start)
        ld bc,(pattern_length)
        inc bc
        jp song_remove_bytes            ; (carry clear)

; pattern_copy_to: A = source, C = destination (1-64, not the source): the
; destination becomes a copy of the source (divisions, the terminator with
; its step code, beats per bar). A filed destination is resized in place,
; so the song steps that play it go on playing it. Carry, reason.
pattern_copy_to:
        cp c
        jr z,pattern_refused
        ld b,a
        push bc                         ; B = source, C = destination
        call pattern_locate             ; BC = divisions, A = beats per bar
        pop hl                          ; H = source, L = destination
        jr c,pattern_refused            ; no source, or it is empty
        push hl
        ld e,a
        ld a,l
        call pattern_reserve            ; HL -> the destination
        pop bc                          ; B = source
        ret c
        ex de,hl
        ld a,b                          ; memory has moved: finds the source again
        ; fall through

; pattern_copy: A = pattern, DE = destination: copies its divisions and
; terminator. BC = divisions, A = beats per bar. Carry if the slot is empty.
pattern_copy:
        push de
        call pattern_locate
        pop de
        ret c
        push bc
        inc bc
        ldir
        pop bc
        ret                             ; A = beats per bar, NC (pattern_locate)

; pattern_create: A = an empty pattern number (1-64), C = steps (1 or more),
; D = step code, E = beats per bar (1-32): steps × the code's step length
; of empty divisions, the code in the terminator. Carry, reason: the slot
; is filed, the song can't make the code at its resolution, past 1,023
; divisions, or no room.
pattern_create:
        push de                         ; D = step code, E = beats per bar
        push bc
        call pattern_find               ; IX -> the song; Z if empty
        pop bc
        pop de
        jr c,.slot_free                 ; past the directory (or refused below)
        jr nz,pattern_refused           ; filed
.slot_free:
        ld a,d
        push de
        ld e,(ix+4)
        call step_code_divisions        ; A = divisions per step, keeps BC
        pop de
        jr c,pattern_refused
        push de
        ld l,c
        ld h,0
        call multiply_hl_a              ; HL = steps × s, at most 12,240
        ld b,h
        ld c,l
        pop de                          ; E = beats per bar
        push de
        ld a,(pattern_number)
        call pattern_reserve            ; HL -> the pattern, BC = divisions
        pop de
        ret c
        ld a,d
        jp terminator_store_step_code

; The checks pattern_insert_divisions and pattern_delete_divisions share:
; A = pattern, DE = position, BC = how many -> HL = how many, BC = the
; pattern's length, A = EDIT_NOT_POSSIBLE. Carry if the slot is empty or
; there are none.
pattern_division_edit_check:
        ld (edit_position),de
        ld (edit_count),bc
        call pattern_locate
        ld hl,(edit_count)
        jr c,pattern_refused
        ld a,h
        or l
        ld a,EDIT_NOT_POSSIBLE
        ret nz
        ; fall through
pattern_refused:
        ld a,EDIT_NOT_POSSIBLE
        scf
        ret

; pattern_insert_divisions: A = pattern, DE = position (0 to its length),
; BC = how many (1 or more). The new divisions are empty (0). Carry,
; reason: the slot is empty, the position is past the end or the pattern
; would pass 1,023 divisions (EDIT_NOT_POSSIBLE), or there isn't room.
pattern_insert_divisions:
        call pattern_division_edit_check
        ret c
        add hl,bc                       ; new length
        ld de,-(MAX_DIVISIONS + 1)
        add hl,de
        ret c                           ; past 1,023 divisions
        ld h,b
        ld l,c
        ld de,(edit_position)
        sbc hl,de                       ; (carry clear)
        ret c                           ; position past the end
        call pattern_after_me           ; HL -> the position, BC = how many
        push hl
        call song_insert_bytes          ; keeps BC
        pop hl
        ld a,EDIT_OUT_OF_MEMORY
        ret c
        ; fall through
; divisions_clear: HL -> the first, BC = how many (1 or more): zeroes them.
; HL -> just past them. Carry clear.
divisions_clear:
        ld (hl),0
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,divisions_clear
        ret

; pattern_delete_divisions: A = pattern, DE = position, BC = how many (1 or
; more). At least one division must be left. Carry if not possible, A =
; EDIT_NOT_POSSIBLE.
pattern_delete_divisions:
        call pattern_division_edit_check
        ret c
        ex de,hl                        ; DE = how many
        ld h,b
        ld l,c
        sbc hl,de                       ; length - how many (carry clear)
        ret c
        ld de,(edit_position)
        sbc hl,de                       ; what is left after the run
        ret c                           ; it runs past the end
        jr nz,.delete                   ; something left after it
        sbc hl,de                       ; HL = 0, NC: Z if the position is 0
        scf
        ret z                           ; would delete them all
.delete:
        call pattern_after_me           ; HL -> the position, BC = how many
        jp song_remove_bytes            ; (carry clear)

; pattern_defaults: A = the pattern whose format a new one copies, or 0 ->
; C = steps, D = step code, E = beats per bar: the model's, its steps at
; most grid_length_maximum. With no model (A = 0 or an empty slot) the
; song's own default: the format of its first filed pattern, so a song in
; 6/8 makes its new patterns in 6/8. A song with no pattern at all gives
; PATTERN_DEFAULT_STEPS in 4/4 of the first step length its resolution
; can make, in step_code_infer's order (1/16 in a song MX made). Opens the
; model in the grid. Never refuses; carry clear.
pattern_defaults:
        call grid_open
        jr nc,.model
        xor a
.first_filed:
        inc a
        cp MAX_PATTERNS + 1
        jr z,.no_pattern
        push af
        call grid_open
        pop bc                          ; B = the number tried
        ld a,b
        jr c,.first_filed
.model: call grid_length_maximum
        ld c,a
        ld hl,(grid_step_count)
        ld a,h
        or a
        jr nz,.steps_capped
        ld a,l
        cp c
        jr nc,.steps_capped
        ld c,a
.steps_capped:
        ld a,(grid_beats_per_bar)
        ld e,a
        ld a,(grid_step_code)
        jr .format
.no_pattern:
        call current_song_ix
        ld a,PATTERN_DEFAULT_STEP_CODE  ; no song: anything will do
        jr c,.code
        ld e,(ix+4)                     ; divisions per beat
        ld bc,1                         ; one division, so (HL) is never read:
        call step_code_infer            ; the first candidate it can make
.code:  ld c,PATTERN_DEFAULT_STEPS
        ld e,PATTERN_DEFAULT_BEATS_PER_BAR
.format:
        ld d,a
        or a
        ret

; pattern_number_at_address: DE = an address -> A = the filed pattern
; (1-64) that starts there. Carry if none. Keeps BC, DE. Corrupts IX.
pattern_number_at_address:
        push bc
        push de
        call song_directory
        pop de
        call nc,pattern_directory_search
        pop bc
        ret

; HL -> B directory entries, DE = pattern address. During song_check
; these addresses still use the file's base. Compare them without
; following them. A = pattern number, carry if absent.
pattern_directory_search:
        ld c,1
        inc b
        jr .count                       ; cleaning up can leave an empty directory
.entry: ld a,(hl)
        inc hl
        cp e
        ld a,(hl)
        inc hl
        jr nz,.next
        cp d
        jr nz,.next
        ld a,(hl)                       ; beats per bar: 0 for an empty slot
        or a
        ld a,c
        ret nz                          ; (carry clear from OR)
.next:  inc hl
        inc c
.count: djnz .entry
        scf
        ret

pattern_number: db 0
pattern_start:  dw 0
pattern_length: dw 0
edit_position:  dw 0
edit_count:     dw 0
edit_beats:     db 0
