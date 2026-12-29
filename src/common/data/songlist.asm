; =============================================================================
; The current song's list of steps (Edit Song)
;
; After the directory: one entry per step, [loops (1-255), pattern address],
; then a 0. Steps refer to patterns by address, as in the original, and only
; to filed patterns. Steps are numbered from 0 here (from 1 on screen).
;
; The editor adds steps up to MAX_STEPS. A song from the original can have
; more (its own limit is only on moving through the list), so lengths are
; 16-bit and longer lists load, play and save; steps past 255 just can't be
; reached by number. Carry set means the operation could not be done and
; nothing changed.
; =============================================================================

MAX_STEPS       equ 255

; list_start: HL -> the current song's first step. Carry if there is no
; current song. Leaves IX = the song. Corrupts A, BC, DE.
list_start:
        call song_directory
        ret c
        ld e,b
; Both directory entries and list steps take three bytes.
list_entry_address:                     ; HL += 3 x E
        ld d,0
        add hl,de
        add hl,de
        add hl,de
        ret

; HL = number of steps, DE -> first step. Carry if there is no song.
list_length:
        call list_start
        ret c
        push hl
        ld bc,3
        ld de,-1
.count: inc de
        ld a,(hl)
        add hl,bc
        or a
        jr nz,.count
        pop hl
        ex de,hl
        ret                             ; (carry clear from OR)

; Look up a step for editing (A) or reading (HL, including imported
; steps past 255). HL -> the step. Carry at or past the end, or no song.
list_step:
        ld l,a
        ld h,0
list_step_find:
        push hl
        call list_start
        pop de
        ret c
.step:  ld a,(hl)
        or a
        scf
        ret z                           ; the end: no such step
        ld a,d
        or e
        ret z                           ; carry clear
        inc hl
        inc hl
        inc hl
        dec de
        jr .step

; HL = step number (from 0) -> B = loops, C = the pattern number it
; plays. Carry if there's no such step.
list_step_read:
        call list_step_find
        ret c
        ld b,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        call pattern_number_at_address  ; keeps B
        ld c,a
        ret

; list_pattern_address: C = pattern number (1-64) -> DE = its address.
; Carry unless that slot is filed. Leaves pattern_start and pattern_length
; (pattern_locate).
list_pattern_address:
        ld a,c
        call pattern_locate
        ex de,hl
        ret

; list_step_arguments: A = step, B = loops, C = pattern number, for
; list_insert and list_set: kept in step_number, step_loops and
; step_pattern. Carry if the loops are 0 or the pattern isn't filed.
list_step_arguments:
        ld (step_number),a
        ld a,b
        ld (step_loops),a
        or a
        scf
        ret z
        call list_pattern_address
        ld (step_pattern),de
        ret

; list_insert: insert a step before step A (A = list_length appends).
; B = loops (1-255), C = pattern number. Carry if the list already has
; MAX_STEPS steps, A is past its end, the loops are 0, the pattern isn't
; filed or there isn't room.
list_insert:
        call list_step_arguments
        ret c
        call list_length
        ret c
        ASSERT MAX_STEPS == 255
        ld a,h
        or a
        scf
        ret nz                          ; full
        ld a,l
        inc a
        ret z                           ; full (carry still set)
        dec a
        ld hl,step_number
        cp (hl)
        ret c                           ; past the end
        ld a,(hl)
        ex de,hl                        ; start from list_length
        ld e,a
        call list_entry_address
        push hl
        ld bc,3
        call store_grow                 ; no pointer points into the list
        pop hl
        ret c
        jr list_write

; list_set: step A gets B loops (1-255) and pattern number C. Carry if A is
; not a step, B is 0 or the pattern isn't filed.
list_set:
        call list_step_arguments
        ret c
        ld a,(step_number)
        call list_step
        ret c
        ; fall through

; list_write: write step_loops and step_pattern at HL. Carry clear, as
; both its callers come with it.
list_write:
        ex de,hl
        ld hl,step_loops
        ld bc,3
        ldir
        ret

; list_delete: remove step A. Carry if A is not a step.
list_delete:
        call list_step
        ret c
        ; fall through

; list_remove_step: remove the step at HL. Carry clear.
list_remove_step:
        ld bc,3
        jp store_shrink                 ; no pointer points into the list

; list_remove_pattern: remove every step that plays the pattern at DE.
list_remove_pattern:
        push de
        call list_start
        jr c,.done
        dec hl
.next:  inc hl
.scan:  ld a,(hl)
        or a
        jr z,.done
        pop de
        push de
        inc hl
        ld a,(hl)
        inc hl
        cp e
        jr nz,.next
        ld a,(hl)
        cp d
        jr nz,.next
        dec hl
        dec hl                          ; HL -> the step again
        push hl
        call list_remove_step           ; the next step moves down to HL
        pop hl
        jr .scan
.done:  pop de
        ret

step_number:    db 0
step_loops:     db 0
step_pattern:   dw 0
        ASSERT step_pattern == step_loops + 1
