; =============================================================================
; Realtime record (docs/ENGINE.md, "Realtime record"): live play with a slot
; table of its own, slot_tasks_record. The drums played go on the nearest step,
; and 9 held takes the selected drum off the divisions as they come round.
;
; A press waits as long again as its step had played, or until the next step
; starts, whichever is first. Then it goes on the first division of the step
; playing, which has already sounded, so the drum isn't heard twice.
;
; Time is counted in slot_record_follow, every 8 passes. The rest is a chain of
; phases, as the editor's (live.asm). A mark in live_steps asks the editor to
; draw a step's cells again.
;
; This file is assembled for unshown pieces of the screen's RAM, where
; record_install copies it. Include it after live.asm, where that code can stay
; until then.
; =============================================================================

RECORD_STEP_CODE    equ $F600           ; 512 bytes
RECORD_WAIT_CODE    equ $C780           ; 128: the attributes end there
RECORD_WRITE_CODE   equ $CF80           ; 128: the same
RECORD_TABLE        equ $DF00           ; 256: after the font
RECORD_SLOTS_CODE   equ $EE00           ; 512
RECORD_TIME_PASSES_SHIFT equ 3          ; a unit of record_time is 8 passes
RECORD_TIME_BEHIND  equ 1               ; how far a step's start is seen late, less a press's
RECORD_ERASE_NONE   equ $FF             ; no drum's code
KEY_LINE_4_NINE     equ $02
KEY_LINE_0_F9       equ $08

        MACRO RECORD_NEXT following, used
        ld hl,following                 ; 3
        ld (live_record_phase),hl       ; 5
        END_PHASE (used) + 8
        ENDM
        MACRO RECORD_NEXT_NEAR following, used
        ASSERT high (following) == high $
        ld a,low following              ; 2
        ld (live_record_phase),a        ; 4
        END_PHASE (used) + 6
        ENDM

; record_install: puts the code in its places.
record_install:
        ld hl,record_in_file
        MACRO RECORD_INSTALL place, size
        ld de,place
        ld bc,size
        ldir
        ENDM
        RECORD_INSTALL RECORD_STEP_CODE, RECORD_STEP_CODE_BYTES
        RECORD_INSTALL RECORD_WAIT_CODE, RECORD_WAIT_CODE_BYTES
        RECORD_INSTALL RECORD_WRITE_CODE, RECORD_WRITE_CODE_BYTES
        RECORD_INSTALL RECORD_TABLE, RECORD_TABLE_BYTES
        RECORD_INSTALL RECORD_SLOTS_CODE, RECORD_SLOTS_CODE_BYTES
        ret

record_in_file:
        DISP RECORD_STEP_CODE
; =============================================================================
; The recorder: which step is playing
; =============================================================================
record_watch:
        ld hl,live_divisions_started    ; 3
        ld a,(hl)                       ; 2
        or a                            ; 1
        jr z,record_watch_none          ; 2/3
        ld (hl),0                       ; 3
        ld (record_started),a           ; 4   = 15
        RECORD_NEXT_NEAR record_count, 15
record_watch_none:                      ; 9
        RECORD_NEXT record_wait, 9
record_count:
        ld a,(record_step_left)         ; 4
        ld hl,record_started            ; 3
        sub (hl)                        ; 2
        ld (record_step_left),a         ; 4
        dec a                           ; 1
        jp m,record_count_over          ; 3   = 17: none left, or fewer
        RECORD_NEXT_NEAR record_erased_check, 17
record_count_over:
        RECORD_NEXT_NEAR record_step_start, 17

; A step has started: a press that waits is for it
record_step_start:
        xor a                           ; 1
        ld (record_deadline_low),a      ; 4
        ld (record_deadline_high),a     ; 4
        ld hl,RECORD_TIME_BEHIND        ; 3
        ld (record_time),hl             ; 5   = 17
        RECORD_NEXT_NEAR record_step_advance, 17
record_step_advance:
        ld hl,(record_step_address)     ; 5
        ld a,l                          ; 1
        add a,0                         ; 2
record_step_divisions equ $ - 1         ; from the page
        ld l,a                          ; 1
        jr nc,record_step_advance_store ; 2/3
        inc h                           ; 1
record_step_advance_store:              ; 12
        ld (record_step_address),hl     ; 5   = 17
        RECORD_NEXT_NEAR record_step_end, 17
record_step_end:
        ld hl,(record_step_address)     ; 5
        ld a,l                          ; 1
        sub 0                           ; 2
record_end_low equ $ - 1
        ld a,h                          ; 1
        sbc a,0                         ; 2
record_end_high equ $ - 1
        jr nc,record_step_end_passed    ; 2/3 = 13
        RECORD_NEXT_NEAR record_step_place, 13
record_step_end_passed:                 ; 14
        RECORD_NEXT_NEAR record_step_first, 14
record_step_place:
        ld hl,(record_step_entry)       ; 5
        ld a,l                          ; 1
        add a,LIVE_STEP_BYTES           ; 2
        ld l,a                          ; 1
        jr nc,record_step_place_store   ; 2/3
        inc h                           ; 1
record_step_place_store:                ; 12
        ld (record_step_entry),hl       ; 5   = 17
        RECORD_NEXT_NEAR record_step_length, 17
record_step_first:
        ld hl,0                         ; 3
record_pattern_start equ $ - 2          ; from engine_run_live
        ld (record_step_address),hl     ; 5
        ld hl,0                         ; 3
record_first_entry equ $ - 2
        ld (record_step_entry),hl       ; 5   = 16
        RECORD_NEXT_NEAR record_step_length, 16
; The pattern's last step may be short
record_step_length:
        ld a,(record_step_address)      ; 4
        cp 0                            ; 2
record_last_step_low equ $ - 1
        jr nz,record_step_length_whole  ; 2/3
        ld a,(record_step_address + 1)  ; 4
        cp 0                            ; 2
record_last_step_high equ $ - 1
        jr nz,record_step_length_whole_late ; 2/3 = 16
        RECORD_NEXT_NEAR record_step_last, 16
record_step_length_whole:               ; 9
        RECORD_NEXT_NEAR record_step_whole, 9
record_step_length_whole_late:          ; 17
        RECORD_NEXT_NEAR record_step_whole, 17

        MACRO RECORD_STEP_LEFT divisions_operand, behind
        ld hl,record_step_left          ; 3
        ld a,(hl)                       ; 2
        add a,0                         ; 2
divisions_operand equ $ - 1
        ld (hl),a                       ; 2
        dec a                           ; 1
        jp m,behind                     ; 3   = 13: that step is over too
        RECORD_NEXT record_erased_check, 13
behind:
        RECORD_NEXT record_step_start, 13
        ENDM
record_step_whole:
        RECORD_STEP_LEFT record_step_whole_divisions, record_step_whole_over
record_step_last:
        RECORD_STEP_LEFT record_step_last_divisions, record_step_last_over

; Draw the step again if the division that has started, or the one after, which
; may have been reached already, had the drum taken off
record_erased_check:
        ld hl,record_erased             ; 3
        ld a,(hl)                       ; 2
        or a                            ; 1
        jr z,record_erased_check_none   ; 2/3
        dec (hl)                        ; 3   = 11
        RECORD_NEXT record_erased_mark, 11
record_erased_check_none:               ; 9
        RECORD_NEXT record_wait, 9

; =============================================================================
; The slots of the record table: the time, taking the drum off, and what is
; pressed
; =============================================================================
; ---- follow (50 us, every 8 passes): slot_live_follow, and the time
slot_record_follow:
        MIX
        ld a,ixl                        ; 2
        ld hl,live_follow_seen          ; 3
        cp (hl)                         ; 2
        jr z,.same                      ; 2/3
        ld (hl),a                       ; 2
        inc l                           ; 1
        inc (hl)                        ; 3   live_divisions_started
        ld hl,(record_time)             ; 5
        inc hl                          ; 2
        ld (record_time),hl             ; 5   = 27
        NEXT_SLOT 50, 27
.same:                                  ; 10
        ld hl,(record_time)             ; 5
        inc hl                          ; 2
        ld (record_time),hl             ; 5   = 22
        NEXT_SLOT 50, 22

; ---- erase (49 us, every 8 passes): take the drum off the next division. E
; is that division, as fetch has just read it.
slot_record_erase:
        MIX
        ld a,e                          ; 1
        and 0                           ; 2
record_erase_channel equ $ - 1
        cp RECORD_ERASE_NONE            ; 2
record_erase_code equ $ - 1
        jr nz,slot_record_erase_no      ; 2/3
        ld a,e                          ; 1
        and 0                           ; 2
record_erase_kept equ $ - 1
        ld e,a                          ; 1
        ld (ix+0),a                     ; 5
        ld hl,record_erased             ; 3
        ld (hl),2                       ; 3   = 22
        NEXT_SLOT 49, 22
slot_record_erase_no:                   ; 8
        NEXT_SLOT 49, 8

; ---- erase watch and aim (50 us): the selected drum goes while 9 is held
slot_record_erase_watch:
        MIX
        ld a,(engine_key_lines + 4)     ; 4
        and KEY_LINE_4_NINE             ; 2
        ld l,a                          ; 1
        ld a,(engine_key_lines + 0)     ; 4
        and KEY_LINE_0_F9               ; 2
        or l                            ; 1
        jr z,.up                        ; 2/3
        ld a,(live_drum)                ; 4
        ld (record_erase_code),a        ; 4   = 24
        NEXT_SLOT 50, 24
.up:                                    ; 17
        ld a,RECORD_ERASE_NONE          ; 2
        ld (record_erase_code),a        ; 4   = 23
        NEXT_SLOT 50, 23
slot_record_erase_aim:
        MIX
        ld a,(live_drum + 1)            ; 4
        ld (record_erase_channel),a     ; 4
        cpl                             ; 1
        ld (record_erase_kept),a        ; 4   = 13
        NEXT_SLOT 50, 13

; ---- commit (49 us): slot_commit, and what was pressed in this scan
slot_record_commit:
        MIX
        ld hl,gathered_trigger          ; 3
        ld a,(hl)                       ; 2
        or a                            ; 1
        jr z,.none                      ; 2/3
        ld (pending_trigger),a          ; 4
        ld (hl),0                       ; 3
        ld (record_pressed),a           ; 4   = 19
        NEXT_SLOT 49, 19
.none:                                  ; 9
        ld (record_pressed),a           ; 4   = 13
        NEXT_SLOT 49, 13
RECORD_STEP_CODE_BYTES equ $ - RECORD_STEP_CODE
        ASSERT RECORD_STEP_CODE_BYTES <= 512
        ENT

        DISP RECORD_WAIT_CODE
record_erased_mark:
        ld a,(record_erase_channel)     ; 4
        ld (record_mark_channels),a     ; 4
        ld (live_edited),a              ; 4   = 12
        RECORD_NEXT record_mark, 12
; Is the step on the page?
record_mark:
        ld hl,(record_step_entry)       ; 5
        ld a,h                          ; 1
        or a                            ; 1
        jr nz,record_mark_no            ; 2/3
        ld a,l                          ; 1
        and low -LIVE_STEPS_BYTES       ; 2
        jr nz,record_mark_no_late       ; 2/3 = 14
        RECORD_NEXT record_mark_step, 14
record_mark_no:                         ; 10
        RECORD_NEXT record_wait, 10
record_mark_no_late:                    ; 15
        RECORD_NEXT record_wait, 15
record_mark_step:
        ld a,(record_step_entry)        ; 4
        add a,low live_steps + LIVE_STEP_UNDRAWN ; 2
        ld l,a                          ; 1
        ld h,high live_steps            ; 2
        ld a,(hl)                       ; 2
        or 0                            ; 2
record_mark_channels equ $ - 1
        ld (hl),a                       ; 2   = 15
        RECORD_NEXT record_wait, 15

; =============================================================================
; The recorder: the drums that wait
; =============================================================================
record_wait:
        ld a,(record_waiting)           ; 4
        or a                            ; 1
        jr z,record_wait_none           ; 2/3 = 7
        RECORD_NEXT record_due, 7
record_wait_none:                       ; 8
        RECORD_NEXT record_watch, 8
record_due:
        ld hl,(record_time)             ; 5
        ld a,l                          ; 1
        sub 0                           ; 2
record_deadline_low equ $ - 1
        ld a,h                          ; 1
        sbc a,0                         ; 2
record_deadline_high equ $ - 1
        jr nc,record_due_now            ; 2/3 = 13
        RECORD_NEXT record_watch, 13
record_due_now:                         ; 14
        RECORD_NEXT record_take, 14
RECORD_WAIT_CODE_BYTES equ $ - RECORD_WAIT_CODE
        ASSERT RECORD_WAIT_CODE_BYTES <= 128
        ENT

        DISP RECORD_WRITE_CODE
; Write them in place of any drum of their channels
record_take:
        ld a,(record_waiting)           ; 4
        ld (record_write_codes),a       ; 4
        ld (record_taken),a             ; 4
        xor a                           ; 1
        ld (record_waiting),a           ; 4   = 17
        RECORD_NEXT_NEAR record_channel_c, 17
record_channel_c:
        ld a,(record_taken)             ; 4
        and $70                         ; 2
        jr z,record_channel_c_none      ; 2/3
        ld a,$70                        ; 2
        jr record_channel_c_store       ; 3   = 13
record_channel_c_none:                  ; 9
        SPEND 4
record_channel_c_store:                 ; 13
        ld (record_mark_channels),a     ; 4   = 17
        RECORD_NEXT_NEAR record_channel_b, 17
record_channel_b:
        ld a,(record_taken)             ; 4
        and $0E                         ; 2
        jr z,record_channel_b_none      ; 2/3
        ld hl,record_mark_channels      ; 3
        ld a,(hl)                       ; 2
        or $0E                          ; 2
        ld (hl),a                       ; 2   = 17
        RECORD_NEXT_NEAR record_channel_a, 17
record_channel_b_none:                  ; 9
        RECORD_NEXT record_channel_a, 9
record_channel_a:
        ld a,(record_taken)             ; 4
        and $01                         ; 2
        ld hl,record_mark_channels      ; 3
        or (hl)                         ; 2
        ld (hl),a                       ; 2   = 13
        RECORD_NEXT record_channels_kept, 13
record_channels_kept:
        ld a,(record_mark_channels)     ; 4
        cpl                             ; 1
        ld (record_write_kept),a        ; 4
        ld (live_edited),a              ; 4   = 13, and never 0
        RECORD_NEXT record_write, 13
record_write:
        ld hl,(record_step_address)     ; 5
        ld a,(hl)                       ; 2
        and 0                           ; 2
record_write_kept equ $ - 1
        or 0                            ; 2
record_write_codes equ $ - 1
        ld (hl),a                       ; 2   = 13
        RECORD_NEXT record_mark, 13

RECORD_WRITE_CODE_BYTES equ $ - RECORD_WRITE_CODE
        ASSERT RECORD_WRITE_CODE_BYTES <= 128
        ENT

; Eight superframes, as slot_tasks_live. No step keys and no play head: their
; time is the recorder's. A follow, and an erase right after a fetch, come every
; 8 passes. The commands come after their lines' scans, so that a key held since
; before play is seen in the first round.
        DISP RECORD_TABLE
slot_tasks_record:
        SUPERFRAME slot_scan_0, slot_edges_0, slot_merge_0, slot_tempo_read, slot_record_erase, slot_scan_1, slot_record_phase, slot_live_commands_0_1
        SUPERFRAME slot_edges_1, slot_merge_1, slot_scan_2, slot_record_follow, slot_edges_2, slot_merge_2, slot_record_phase, slot_record_erase_watch
        SUPERFRAME slot_scan_5, slot_edges_5, slot_merge_5, slot_tempo_faster, slot_record_erase, slot_scan_6, slot_record_phase, slot_record_erase_aim
        SUPERFRAME slot_edges_6, slot_merge_6, slot_scan_7, slot_record_follow, slot_edges_7, slot_merge_7, slot_record_phase, slot_live_commands_6_7
        SUPERFRAME slot_scan_8, slot_edges_8, slot_merge_8, slot_tempo_slower, slot_record_erase, slot_record_commit, slot_record_phase, slot_record_stamp
        SUPERFRAME slot_scan_4, slot_scan_9, slot_record_merge_a, slot_record_follow, slot_live_select, slot_live_edit, slot_record_phase, slot_live_commands_4_5
        SUPERFRAME slot_record_merge_b, slot_live_edit, slot_live_edit, slot_record_merge_c, slot_record_erase, slot_live_edit, slot_record_phase, slot_live_commands_8_9
        SUPERFRAME slot_live_edit, slot_live_edit, slot_live_edit, slot_record_follow, slot_live_edit, slot_live_edit, slot_record_phase, slot_live_control

record_started:         db 0            ; the divisions being counted
record_step_left:       db 0            ; divisions until the next step starts
record_step_address:    dw 0            ; the step playing
record_step_entry:      dw 0            ; its place in live_steps, from the start; past it off the page
record_time:            dw 0            ; since the step started
record_pressed:         db 0            ; the drums of the last scan
record_waiting:         db 0            ; the drums not written yet
record_taken:           db 0            ; those being written
record_erased:          db 0            ; divisions to look at for the drum taken off
record_page_step:       dw 0            ; from the page: the number of its first step
record_pattern_end:     dw 0            ; from the page: the terminator's address
RECORD_TABLE_BYTES equ $ - RECORD_TABLE
        ASSERT RECORD_TABLE_BYTES <= 256
        ENT

        DISP RECORD_SLOTS_CODE
; =============================================================================
; The slots of the record table: what is pressed waits
; =============================================================================
; ---- stamp (50 us, before the merges): with nothing waiting, when a press
; would be due
slot_record_stamp:
        MIX
        ld a,(record_waiting)           ; 4
        or a                            ; 1
        jr nz,.waiting                  ; 2/3
        ld hl,(record_time)             ; 5
        add hl,hl                       ; 3
        ld a,l                          ; 1
        ld (record_deadline_low),a      ; 4
        ld a,h                          ; 1
        ld (record_deadline_high),a     ; 4   = 25
        NEXT_SLOT 50, 25
.waiting:                               ; 8
        NEXT_SLOT 50, 8

; ---- merge (49 or 50 us, one a channel): what was pressed joins what waits, the
; later drum in place of an earlier one of its channel
        MACRO RECORD_MERGE channel, length
        MIX
        ld a,(record_pressed)           ; 4
        and channel                     ; 2
        jr z,.none                      ; 2/3
        ld l,a                          ; 1
        ld a,(record_waiting)           ; 4
        and low ~(channel)              ; 2
        or l                            ; 1
        ld (record_waiting),a           ; 4   = 20
        NEXT_SLOT length, 20
.none:                                  ; 9
        NEXT_SLOT length, 9
        ENDM
slot_record_merge_a:
        RECORD_MERGE $01, 49
slot_record_merge_b:
        RECORD_MERGE $0E, 49
slot_record_merge_c:
        RECORD_MERGE $70, 50

slot_record_phase:
        MIX
        jp record_watch                 ; 3
live_record_phase equ $ - 2

; =============================================================================
; Before and after recording
; =============================================================================

; record_prepare: works out which step is playing. DE = passes per division.
; The page has filled in record_page_step, record_pattern_end and
; record_step_divisions, and engine_run_live record_pattern_start.
record_prepare:
        DUP RECORD_TIME_PASSES_SHIFT
        srl d
        rr e
        EDUP
        ld (record_division_time),de
        ld hl,(record_page_step)
        add hl,hl
        add hl,hl
        add hl,hl
        ASSERT LIVE_STEP_BYTES == 8
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
        ld (record_first_entry),hl
        push hl
        pop iy
        ld bc,(record_pattern_start)
        push bc
        pop ix
        ld h,b
        ld l,c
        ld a,(live_resuming)
        or a
        jr z,.next
        ld hl,(live_resume_address)
.next:  or a
        sbc hl,bc                       ; the next division's place
        jr nz,.playing
        ld hl,(record_pattern_end)      ; the last division is playing, or about to
        sbc hl,bc
.playing:
        dec hl
        ld a,(record_step_divisions)
        ld (record_step_whole_divisions),a
        ld c,a
        ld b,0
        ld de,LIVE_STEP_BYTES
.step:  or a
        sbc hl,bc
        jr c,.found
        add ix,bc
        add iy,de
        jr .step
.found: add hl,bc                       ; L = divisions into the step
        ld (record_step_address),ix
        ld (record_step_entry),iy
        push hl
        ld de,(record_pattern_end)
        ld a,e
        ld (record_end_low),a
        ld a,d
        ld (record_end_high),a
.last:  push ix
        pop hl
        add hl,bc
        or a
        sbc hl,de
        jr nc,.last_found
        add ix,bc
        jr .last
.last_found:
        ld a,c
        sub l
        ld (record_step_last_divisions),a
        ld a,ixl
        ld (record_last_step_low),a
        ld a,ixh
        ld (record_last_step_high),a
        ; how many divisions until the next step starts
        ld de,(record_step_address)
        push ix
        pop hl
        or a
        sbc hl,de
        ld a,(record_step_last_divisions)
        jr z,.length
        ld a,c
.length:
        pop bc
        sub c
        ld (record_step_left),a
        ; how long the step has played: its divisions so far, less what is
        ; left of this one
        ld b,c
        inc b
        ld de,(record_division_time)
        ld hl,0
.time:  add hl,de
        djnz .time
        ld a,(live_resuming)
        or a
        jr z,.store_time
        push hl
        call record_time_to_division
        ex de,hl
        pop hl
        sbc hl,de                       ; (carry clear)
        jr nc,.store_time
        ld hl,0
.store_time:
        ld (record_time),hl
        ret

; HL = the time until the next division, as live play stopped. Carry clear.
record_time_to_division:
        ld hl,(live_resume_registers + 4)
        DUP RECORD_TIME_PASSES_SHIFT
        srl h
        rr l
        EDUP
        or a
        ret

; record_finish: after recording has stopped: writes the drums that still wait,
; and forgets the key and the marks.
; Call it before live_finish.
record_finish:
        ld hl,(live_record_phase)
        ld de,record_watch
        or a
        sbc hl,de
        add hl,de
        jr nz,.run
        ld a,(live_divisions_started)
        or a
        jr nz,.run
        ld a,(record_waiting)
        or a
        jr z,.marks
        ; which step is nearest? Compare twice the time at the press with how
        ; long the step lasts.
        call record_time_to_division
        ld de,(record_division_time)
        ld a,(record_step_left)
        ld b,a
.division:
        dec b
        jr z,.compare
        add hl,de
        jr .division
.compare:
        ld de,(record_time)
        add hl,de
        ex de,hl
        ld a,(record_deadline_low)
        ld l,a
        ld a,(record_deadline_high)
        ld h,a
        or a
        sbc hl,de
        ld hl,record_step_start
        jr nc,.run
        xor a
        ld (record_deadline_low),a
        ld (record_deadline_high),a
        ld hl,record_wait
.run:   call .jump
        jr record_finish
.jump:  jp (hl)
.marks: ld a,RECORD_ERASE_NONE          ; 9 may be let go before play goes on
        ld (record_erase_code),a
        ld hl,live_steps + LIVE_STEP_UNDRAWN
        ld b,8
.mark:  ld (hl),0                       ; the page draws the grid
        ld a,l
        add a,LIVE_STEP_BYTES
        ld l,a
        djnz .mark
        ret
record_division_time:   dw 0            ; passes per division, in units of record_time
RECORD_SLOTS_CODE_BYTES equ $ - RECORD_SLOTS_CODE
        ASSERT RECORD_SLOTS_CODE_BYTES <= 512
        ENT
