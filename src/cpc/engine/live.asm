; =============================================================================
; Editing a pattern while it plays (docs/ENGINE.md, "Live editing")
;
; Live play's slot table is eight superframes. Besides the keyboard and tempo
; tasks it runs:
;   the step keys   packed into a byte, and the newly pressed ones latched
;   the editor      slot_live_edit: takes a latched key, puts the selected drum
;                   on its step or takes it off, and draws the cells of the
;                   drum's channel; with no key to take, moves the highlight
;                   to the selected drum's name
;   the play head   slot_live_head: the key under the step playing is inverse
; The last two are chains of phases. The slot jumps to the phase's routine,
; which may name the next one. A phase uses only A and HL, takes C = $F0 (the
; bits that turn text inverse), lasts at most 23 us, and ends in RET, so that
; the page can finish the editor's work after play has stopped (live_finish).
;
; The page fills in live_steps, live_head_spans and live_drum before play. They
; and live_drums are in gaps between engine.asm's tables.
; =============================================================================

PHASE_MICROSECONDS  equ 49 - MIX_MICROSECONDS - RET_MICROSECONDS - 3
SCREEN_TOP          equ $C000
INVERSE_BITS        equ $F0             ; a bright pixel and a black one differ by them

; live_steps: for each step of the page, from the first:
;   +0 its key's bit in live_step_latch
;   +1 the address of its first division; high byte 0 if the pattern has ended
;   +3 the low byte of the address after its last division
;   +4 its cells' first byte in a screen row
;   +5 the low byte of its key's address on the screen
;   +6 the channels to draw again in its cells (live_record.asm)
; The page fills in +1 to +3; the rest but +6 is always the same.
LIVE_STEP_BYTES     equ 8
LIVE_STEP_UNDRAWN   equ 6
LIVE_STEPS_BYTES    equ 8 * LIVE_STEP_BYTES
; live_drums: for each drum, its code, its channel's bits, and its row of the
; grid: the high byte of the address of pixel line 1, and the low byte
LIVE_DRUM_BYTES     equ 4
; live_head_spans: the pattern in stretches, in the order they play: how many
; divisions (1-127), and the low byte of the address of the key the head is on
; for that long, 0 for none
LIVE_HEAD_SPANS_BYTES equ 48
LIVE_HEAD_SPAN_MAXIMUM equ 96
LIVE_FIRST_CELL     equ 8 * 2           ; column 8; the steps are 3 columns apart
LIVE_KEYS_ROW       equ 14              ; the step keys' row of the screen
LIVE_KEYS_ROW_LOW   equ low (LIVE_KEYS_ROW * 64)

; ---- KEEP_IN_PAGE size: what follows, up to `size` bytes, is in one page
        MACRO KEEP_IN_PAGE size
          IF (low $) + (size) > 256
            ALIGN 256
          ENDIF
        ENDM

; ---- END_PHASE used: the end of a phase that has used `used` us
        MACRO END_PHASE used
        ASSERT PHASE_MICROSECONDS - (used) >= 0
        SPEND PHASE_MICROSECONDS - (used)
        ret
        ENDM

; ---- the end of a phase, naming the next: EDIT_NEXT and HEAD_NEXT (8 us), or
; EDIT_NEXT_NEAR and HEAD_NEXT_NEAR (6 us) for a phase in the same page
        MACRO EDIT_NEXT following, used
        ld hl,following                     ; 3
        ld (live_edit_phase),hl         ; 5
        END_PHASE (used) + 8
        ENDM
        MACRO EDIT_NEXT_NEAR following, used
        ASSERT high (following) == high $
        ld a,low following                  ; 2
        ld (live_edit_phase),a          ; 4
        END_PHASE (used) + 6
        ENDM
        MACRO HEAD_NEXT_NEAR following, used
        ASSERT high (following) == high $
        ld a,low following                  ; 2
        ld (live_head_phase),a          ; 4
        END_PHASE (used) + 6
        ENDM
        MACRO HEAD_NEXT following, used
        ld hl,following                 ; 3
        ld (live_head_phase),hl         ; 5
        END_PHASE (used) + 8
        ENDM

; engine_run_live: engine_run_list with the live table: HL = the list, DE =
; passes per division, BC = where it goes on. The list has one pattern. If
; live_recording is not 0 it records (live_record.asm).
engine_run_live:
        push hl
        inc hl
        ld a,(hl)
        ld (live_follow_seen),a         ; the pattern's address, low byte
        inc hl
        ld h,(hl)
        ld l,a
        ld (record_pattern_start),hl
        ld hl,slot_tasks_live
        ld a,(live_recording)
        or a
        jr z,.tasks
        push de
        push bc
        call record_prepare
        pop bc
        pop de
        ld hl,record_watch
        ld (live_record_phase),hl
        ld hl,slot_tasks_record
.tasks: ld (engine_slot_tasks),hl
        ld hl,edit_find
        ld (edit_take_after),hl
        ld a,SLOT_TABLE_PASSES * 2
        ld (engine_slot_table_passes),a
        ld hl,edit_pick
        ld (live_edit_phase),hl
        ld hl,highlight_check
        ld (live_idle_phase),hl
        ld hl,head_watch
        ld (live_head_phase),hl
        ld a,low live_head_spans
        ld (head_span),a
        ld a,(live_drum)
        ld (live_drum_shown),a
        ld a,1
        ld (live_head_left),a           ; the first span starts with a division
        ld a,$FF
        ld (live_step_keys_before),a    ; a key held already does nothing
        xor a
        ld (live_command_keys),a
        ld (live_commands_awaited),a
        ld (live_divisions_started),a
        ld (live_highlight_drum),a
        ld hl,live_cleared
.clear: ld (hl),a
        inc l
        bit 3,l                         ; live_cleared starts at a multiple of 8
        jr z,.clear
        pop hl
        jp engine_run_list

; live_finish: after live play: makes the edits whose keys were taken or
; latched when it stopped. Returns live_edited, not 0 if a step was changed.
live_finish:
        ld a,(live_recording)
        or a
        call nz,record_finish
        ld c,INVERSE_BITS
.phase: ld hl,(live_edit_phase)
        ld de,edit_pick
        or a
        sbc hl,de
        add hl,de
        jr nz,.run
        ld a,(live_step_latch)
        or a
        ld a,(live_edited)
        ret z
.run:   call .jump
        jr .phase
.jump:  jp (hl)

; =============================================================================
; The keys. The step keys are packed: bit 0 U, 1 Y, 2 R, 3 T, 4 E, 5 W, 6 Q,
; 7 I.
; =============================================================================

slot_live_pack_uyrt:                    ; 50 us
        MIX
        ld a,(engine_key_lines + 5)     ; 4
        and $0C                         ; 2
        rrca                            ; 1
        rrca                            ; 1
        ld l,a                          ; 1
        ld a,(engine_key_lines + 6)     ; 4
        and $0C                         ; 2
        or l                            ; 1
        ld (live_step_keys),a           ; 4   = 20
        NEXT_SLOT 50, 20
slot_live_pack_ew:                      ; 50 us
        MIX
        ld a,(engine_key_lines + 7)     ; 4
        and $0C                         ; 2
        rlca                            ; 1
        rlca                            ; 1
        ld hl,live_step_keys            ; 3
        or (hl)                         ; 2
        ld (hl),a                       ; 2   = 15
        NEXT_SLOT 50, 15
slot_live_pack_qi:                      ; 50 us
        MIX
        ld a,(engine_key_lines + 4)     ; 4
        and $08                         ; 2
        rlca                            ; 1
        ld l,a                          ; 1
        ld a,(engine_key_lines + 8)     ; 4
        and $08                         ; 2
        or l                            ; 1
        rlca                            ; 1
        rlca                            ; 1
        rlca                            ; 1
        ld hl,live_step_keys            ; 3
        or (hl)                         ; 2
        ld (hl),a                       ; 2   = 25
        NEXT_SLOT 50, 25
slot_live_latch:                        ; 50 us
        MIX
        ld a,(live_step_keys)           ; 4
        ld l,a                          ; 1
        ld a,(live_step_keys_before)    ; 4
        cpl                             ; 1
        and l                           ; 1
        ld h,a                          ; 1   H = newly down
        ld a,l                          ; 1
        ld (live_step_keys_before),a    ; 4
        ld a,(live_step_latch)          ; 4
        or h                            ; 1
        ld (live_step_latch),a          ; 4   = 26
        NEXT_SLOT 50, 26
slot_scan_4:
        MIX
        KEY_SCAN 4
slot_scan_9:
        MIX
        KEY_SCAN 9

; ---- commands (50 us, four of them): the keys that stop play, for the page to
; act on: all it knows but the drums, the step keys and the tempo's
        MACRO LIVE_COMMANDS first_line, first_mask, second_line, second_mask
        MIX
        ld a,(engine_key_lines + first_line) ; 4
        and first_mask                  ; 2
        ld l,a                          ; 1
        ld a,(engine_key_lines + second_line) ; 4
        and second_mask                 ; 2
        or l                            ; 1
        ld hl,live_command_keys         ; 3
        or (hl)                         ; 2
        ld (hl),a                       ; 2   = 21
        NEXT_SLOT 50, 21
        ENDM
LIVE_COMMANDS_LINE_0 equ $02            ; RIGHT
LIVE_COMMANDS_LINE_1 equ $81            ; LEFT f0
LIVE_COMMANDS_LINE_4 equ $61            ; 0 K M
LIVE_COMMANDS_LINE_5 equ $F0            ; H J N SPACE
LIVE_COMMANDS_LINE_6 equ $F0            ; G F B V
LIVE_COMMANDS_LINE_7 equ $D0            ; S C X
LIVE_COMMANDS_LINE_8 equ $A4            ; ESC A Z
LIVE_COMMANDS_LINE_9 equ $80            ; DEL
slot_live_commands_0_1:
        LIVE_COMMANDS 0, LIVE_COMMANDS_LINE_0, 1, LIVE_COMMANDS_LINE_1
slot_live_commands_4_5:
        LIVE_COMMANDS 4, LIVE_COMMANDS_LINE_4, 5, LIVE_COMMANDS_LINE_5
slot_live_commands_6_7:
        LIVE_COMMANDS 6, LIVE_COMMANDS_LINE_6, 7, LIVE_COMMANDS_LINE_7
slot_live_commands_8_9:
        LIVE_COMMANDS 8, LIVE_COMMANDS_LINE_8, 9, LIVE_COMMANDS_LINE_9

; ---- select (49 us): the drum played last, the lowest of a chord, is the
; selected one
slot_live_select:
        MIX
        ld a,(last_trigger)             ; 4
        or a                            ; 1
        jr z,.none                      ; 2/3
        rrca                            ; 1
        jr c,.channel_a                 ; 2/3
        rlca                            ; 1
        ld l,a                          ; 1
        and $0E                         ; 2
        jr z,.channel_c                 ; 2/3
        ld l,a                          ; 1
        ld h,$0E                        ; 2
        ld (live_drum),hl               ; 5   = 24
        NEXT_SLOT 49, 24
.none:                                  ; 8
        NEXT_SLOT 49, 8
.channel_a:                             ; 11
        ld hl,$0101                     ; 3
        ld (live_drum),hl               ; 5   = 19
        NEXT_SLOT 49, 19
.channel_c:                             ; 17   L = the code
        ld h,$70                        ; 2
        ld (live_drum),hl               ; 5   = 24
        NEXT_SLOT 49, 24

; ---- follow (50 us): count the divisions as they start, for the head. It
; runs every 8 passes, and a division is at least that long.
slot_live_follow:
        MIX
        ld a,ixl                        ; 2
        ld hl,live_follow_seen          ; 3
        cp (hl)                         ; 2
        jr z,.same                      ; 2/3
        ld (hl),a                       ; 2
        inc l                           ; 1
        inc (hl)                        ; 3   live_divisions_started  = 15
        NEXT_SLOT 50, 15
.same:                                  ; 10
        NEXT_SLOT 50, 10

slot_live_edit:
        MIX
        jp edit_pick                    ; 3
live_edit_phase equ $ - 2
slot_live_head:
        MIX
        jp head_watch                   ; 3
live_head_phase equ $ - 2

; ---- the last of the live table (50 us): stop if a command key has gone down
; since there was none, or else go round again
slot_live_control:
        MIX
        ld hl,live_command_keys         ; 3
        ld a,(hl)                       ; 2
        ld (hl),0                       ; 3
        inc l                           ; 1   live_commands_awaited
        or a                            ; 1
        jr z,.none                      ; 2/3
        ld a,(hl)                       ; 2
        ld (hl),0                       ; 3
        or a                            ; 1
        jp nz,live_stop                 ; 3
        ld sp,slot_table                ; 3   = 24
        NEXT_SLOT 50, 24
.none:                                  ; 13
        ld (hl),1                       ; 3
        ld sp,slot_table                ; 3   = 19
        NEXT_SLOT 50, 19

; Stop, and keep what live_restore needs to go on
live_stop:
        ld (live_resume_registers),de
        ld (live_resume_registers + 2),ix
        ld (live_resume_registers + 4),iy
        exx
        ld (live_resume_registers + 6),bc
        ld (live_resume_registers + 8),de
        ld (live_resume_registers + 10),hl
        exx
        ld hl,(engine_end_a)
        ld (live_resume_registers + 12),hl
        ld a,(engine_end_c)
        ld (live_resume_registers + 14),a
        jp engine_stop

; live_restore: engine_start_playing calls this last when live_resuming is not
; 0: play goes on where it stopped, the drums still sounding. The page may have
; changed the address of the next division, live_resume_address, and says where
; in live_head_spans the division that was playing is.
live_restore:
        exx
        ld bc,(live_resume_registers + 6)
        ld de,(live_resume_registers + 8)
        ld hl,(live_resume_registers + 10)
        exx
        ld hl,(live_resume_registers + 12)
        ld (engine_end_a),hl
        ld a,(live_resume_registers + 14)
        ld (engine_end_c),a
        ld iy,(live_resume_registers + 4)
        ld ix,(live_resume_address)
        ld a,ixl
        ld (live_follow_seen),a
        ld hl,(live_resume_span)        ; and live_resume_left
        ld a,l
        ld (head_span),a
        ld a,h
        ld (live_head_left),a
        ld hl,head_span_key             ; which draws the head
        ld (live_head_phase),hl
        ld de,(live_resume_registers)   ; a division may be about to sound
        ret
live_resume_registers:  ds 15           ; DE, IX, IY, BC', DE', HL', the voices' ends
live_resume_address     equ live_resume_registers + 2
live_resume_span:       db 0            ; the low byte of a span's address
live_resume_left:       db 0            ; must follow: the divisions left of it

; =============================================================================
; The editor: a step
; =============================================================================

; Look at the key of one step each time. With none latched, look for a step to
; draw again, and go on with the highlight.
edit_pick:
        ld a,(live_step_latch)          ; 4
        or a                            ; 1
        jr z,edit_pick_none                      ; 2/3
        ld hl,live_steps                ; 3   goes round the 8
edit_entry equ $ - 2
        and (hl)                        ; 2
        jr nz,edit_pick_found                    ; 2/3
        ld a,l                          ; 1
        add a,LIVE_STEP_BYTES           ; 2
        res 6,a                         ; 2   from the last back to the first
        ld (edit_entry),a               ; 4   = 23
        END_PHASE 23
edit_pick_found:                                 ; 15
        EDIT_NEXT edit_take, 15
edit_pick_none:                                  ; 8
        EDIT_NEXT edit_undrawn, 8
        ASSERT low live_steps == $80 && LIVE_STEPS_BYTES == $40

; Has recording changed one of the steps? Look at one each time, and draw the
; cells of one channel.
        KEEP_IN_PAGE 144
edit_undrawn:
        ld hl,live_steps + LIVE_STEP_UNDRAWN ; 3   goes round the 8
edit_undrawn_entry equ $ - 2
        ld a,(hl)                       ; 2
        or a                            ; 1
        jr nz,edit_undrawn_found        ; 2/3
        ld a,l                          ; 1
        add a,LIVE_STEP_BYTES           ; 2
        res 6,a                         ; 2
        ld (edit_undrawn_entry),a       ; 4   = 17
        EDIT_NEXT_NEAR edit_undrawn_none, 17
edit_undrawn_none:
        ld hl,(live_idle_phase)         ; 5
        ld (live_edit_phase),hl         ; 5   = 10
        END_PHASE 10
edit_undrawn_found:                     ; 9
        rrca                            ; 1
        jr c,edit_undrawn_found_a       ; 2/3
        rrca                            ; 1
        jr c,edit_undrawn_found_b       ; 2/3 = 15
        EDIT_NEXT_NEAR edit_undrawn_c, 15
edit_undrawn_found_a:                   ; 13
        EDIT_NEXT_NEAR edit_undrawn_a, 13
edit_undrawn_found_b:                   ; 16
        EDIT_NEXT_NEAR edit_undrawn_b, 16
        MACRO EDIT_UNDRAWN_CHANNEL channel
        ld hl,(edit_undrawn_entry)      ; 5
        ld a,channel                    ; 2
        ld (live_edit_drum + 1),a       ; 4
        cpl                             ; 1
        and (hl)                        ; 2
        ld (hl),a                       ; 2   = 16
        EDIT_NEXT_NEAR edit_undrawn_aim, 16
        ENDM
edit_undrawn_a:
        EDIT_UNDRAWN_CHANNEL $01
edit_undrawn_b:
        EDIT_UNDRAWN_CHANNEL $0E
edit_undrawn_c:
        EDIT_UNDRAWN_CHANNEL $70
edit_undrawn_aim:
        ld a,(edit_undrawn_entry)       ; 4
        sub LIVE_STEP_UNDRAWN           ; 2
        ld (edit_entry),a               ; 4   = 10
        EDIT_NEXT edit_undrawn_draw, 10
edit_undrawn_draw:
        ld hl,paint_channel             ; 3   there is nothing to find or set
        ld (edit_take_after),hl         ; 5   = 8
        EDIT_NEXT edit_take_channel, 8

; The key is taken from the latch, and the step's and the drum's details go
; into the phases that need them.
edit_take:
        ld hl,(edit_entry)              ; 5
        ld a,(hl)                       ; 2
        ld hl,live_step_latch           ; 3
        xor (hl)                        ; 2
        ld (hl),a                       ; 2   = 14
        EDIT_NEXT edit_take_drum, 14
edit_take_drum:
        ld hl,(live_drum)               ; 5
        ld (live_edit_drum),hl          ; 5
        ld a,l                          ; 1
        ld (edit_set_code),a            ; 4   = 15
        EDIT_NEXT edit_take_code, 15
edit_take_code:
        ld a,(live_edit_drum)           ; 4
        ld (edit_find_code),a           ; 4
        xor a                           ; 1
        ld (live_edit_was_on),a         ; 4   = 13
        EDIT_NEXT edit_take_channel, 13
        KEEP_IN_PAGE 32
edit_take_channel:
        ld a,(live_edit_drum + 1)       ; 4
        ld (edit_find_channel),a        ; 4
        ld (paint_first_channel),a      ; 4
        ld (paint_later_channel),a      ; 4   = 16
        EDIT_NEXT_NEAR edit_take_other_channels, 16
edit_take_other_channels:
        ld a,(live_edit_drum + 1)       ; 4
        cpl                             ; 1
        ld (edit_set_kept),a            ; 4
        ld (edit_remove_kept),a         ; 4   = 13
        EDIT_NEXT edit_take_entry, 13
edit_take_entry:
        ld a,(edit_entry)               ; 4
        inc a                           ; 1
        ld (edit_entry_address),a       ; 4
        add a,2                         ; 2
        ld (edit_entry_end),a           ; 4   = 15
        EDIT_NEXT edit_take_address, 15
edit_take_address:
        ld hl,(live_steps + 1)          ; 5   the low byte is the entry's
edit_entry_address equ $ - 2
        ld a,h                          ; 1
        or a                            ; 1
        jr z,edit_take_address_ended                     ; 2/3
        ld (live_edit_start),hl         ; 5   = 14
        EDIT_NEXT edit_take_position, 14
edit_take_address_ended:                                 ; 10   after the end of the pattern
        EDIT_NEXT edit_pick, 10
edit_take_position:
        ld hl,(live_edit_start)         ; 5
        ld (edit_search_position),hl           ; 5
        ld a,h                          ; 1   never 0
        ld (live_edited),a              ; 4   = 15
        EDIT_NEXT edit_take_end, 15
edit_take_end:
        ld a,(live_steps + 3)           ; 4
edit_entry_end equ $ - 2
        ld (edit_find_end),a            ; 4
        ld (paint_later_end),a          ; 4   = 12
        EDIT_NEXT edit_take_column, 12
edit_take_column:
        ld a,(edit_entry_end)           ; 4
        inc a                           ; 1
        ld l,a                          ; 1
        ld h,high live_steps            ; 2
        ld a,(hl)                       ; 2
        ld (paint_column),a             ; 4
        ld hl,edit_find                 ; 3   or paint_channel
edit_take_after equ $ - 2
        ld (live_edit_phase),hl         ; 5   = 22
        END_PHASE 22

; Look for the drum in one division each time, and take it out.
        KEEP_IN_PAGE 56
edit_find:
        ld hl,0                         ; 3
edit_search_position equ $ - 2
        ld a,l                          ; 1
        cp 0                            ; 2
edit_find_end equ $ - 1
        jr z,edit_find_finished                       ; 2/3
        ld a,(hl)                       ; 2
        and 0                           ; 2
edit_find_channel equ $ - 1
        cp 0                            ; 2
edit_find_code equ $ - 1
        jr z,edit_find_here                      ; 2/3
        inc hl                          ; 2
        ld (edit_search_position),hl           ; 5   = 23
        END_PHASE 23
edit_find_here:                                  ; 17
        EDIT_NEXT_NEAR edit_remove, 17
edit_find_finished:                                   ; 9
        EDIT_NEXT edit_decide, 9
edit_remove:                            ; edit_find goes on from the same division
        ld hl,(edit_search_position)           ; 5
        ld a,(hl)                       ; 2
        and 0                           ; 2
edit_remove_kept equ $ - 1
        ld (hl),a                       ; 2
        ld a,h                          ; 1   never 0
        ld (live_edit_was_on),a         ; 4   = 16
        EDIT_NEXT_NEAR edit_find, 16
edit_decide:
        ld a,(live_edit_was_on)         ; 4
        or a                            ; 1
        jr nz,edit_decide_was_on                   ; 2/3   = 7
        EDIT_NEXT edit_set, 7
edit_decide_was_on:                                ; 8
        EDIT_NEXT paint_channel, 8

; It was nowhere in the step: it goes on the first division, in place of any
; drum of its channel.
edit_set:
        ld hl,(live_edit_start)         ; 5
        ld a,(hl)                       ; 2
        and 0                           ; 2
edit_set_kept equ $ - 1
        or 0                            ; 2
edit_set_code equ $ - 1
        ld (hl),a                       ; 2   = 13
        EDIT_NEXT paint_channel, 13

; =============================================================================
; The editor: the step's cells, for each drum of the channel. A cell is 4 bytes
; wide, and its first and last pixel lines are always blank. The others are
; three pairs of equal lines, of which the outer two are the same.
; =============================================================================

paint_channel:
        ld a,(live_edit_drum + 1)       ; 4   $01, $0E or $70: from drum 1, 2 or 5
        and $14                         ; 2   that drum's place in live_drums
        add a,low live_drums            ; 2
        ld (live_paint_entry),a         ; 4   = 12
        EDIT_NEXT paint_drum, 12
paint_drum:
        ld hl,(live_paint_entry)        ; 5
        ld a,(hl)                       ; 2
        ld (paint_first_code),a         ; 4
        ld (paint_later_code),a         ; 4   = 15
        EDIT_NEXT paint_start, 15
paint_start:
        ld hl,(live_edit_start)         ; 5
        inc hl                          ; 2
        ld (paint_position),hl          ; 5   = 12
        EDIT_NEXT paint_first, 12

; A drum on the first division is a hit, a later one is off the grid.
paint_first:
        ld hl,(live_edit_start)         ; 5
        ld a,(hl)                       ; 2
        and 0                           ; 2
paint_first_channel equ $ - 1
        cp 0                            ; 2
paint_first_code equ $ - 1
        jr z,paint_first_here                      ; 2/3   = 13
        EDIT_NEXT paint_later, 13
paint_first_here:                                  ; 14
        EDIT_NEXT paint_hit, 14
        KEEP_IN_PAGE 128
paint_later:
        ld hl,0                         ; 3
paint_position equ $ - 2
        ld a,l                          ; 1
        cp 0                            ; 2
paint_later_end equ $ - 1
        jr z,paint_later_finished                       ; 2/3
        ld a,(hl)                       ; 2
        and 0                           ; 2
paint_later_channel equ $ - 1
        cp 0                            ; 2
paint_later_code equ $ - 1
        jr z,paint_later_here                      ; 2/3
        inc hl                          ; 2
        ld (paint_position),hl          ; 5   = 23
        END_PHASE 23
paint_later_here:                                  ; 17
        EDIT_NEXT_NEAR paint_off_grid, 17
paint_later_finished:                                   ; 9
        EDIT_NEXT paint_empty, 9

; Which phases give the outer lines' bytes, and the middle ones'
        MACRO PAINT_CELL outer_lines, middle_lines
        ld a,low outer_lines            ; 2
        ld (paint_outer_top),a          ; 4
        ld (paint_outer_bottom),a       ; 4
        ld a,low middle_lines           ; 2
        ld (paint_middle),a             ; 4   = 16
        EDIT_NEXT_NEAR paint_aim, 16
        ENDM
paint_hit:
        PAINT_CELL paint_solid, paint_solid
paint_off_grid:
        PAINT_CELL paint_solid, paint_outline
paint_empty:
        PAINT_CELL paint_blank, paint_dots

paint_aim:
        ld hl,(live_paint_entry)        ; 5
        inc l                           ; 1
        inc l                           ; 1
        inc l                           ; 1
        ld a,(hl)                       ; 2
        add a,0                         ; 2
paint_column equ $ - 1
        ld (paint_left),a               ; 4   = 16
        EDIT_NEXT_NEAR paint_aim_right, 16
paint_aim_right:
        ld a,(paint_left)               ; 4
        add a,2                         ; 2
        ld (paint_right),a              ; 4   = 10
        EDIT_NEXT paint_aim_line, 10
        KEEP_IN_PAGE 160
paint_aim_line:
        ld hl,(live_paint_entry)        ; 5
        inc l                           ; 1
        inc l                           ; 1
        ld a,(hl)                       ; 2
        ld (paint_left + 1),a           ; 4
        ld (paint_right + 1),a          ; 4   = 17
        ld a,0                          ; 2
paint_outer_top equ $ - 1
        ld (live_edit_phase),a          ; 4   = 23
        END_PHASE 23

; The bytes of a pair of lines, a word for each half
        MACRO PAINT_BYTES outer_half, other_half
        ld hl,outer_half                    ; 3
        ld (paint_left_bytes),hl        ; 5
        ld hl,other_half                    ; 3
        ld (paint_right_bytes),hl       ; 5   = 16
        EDIT_NEXT_NEAR paint_line, 16
        ENDM
paint_solid:
        PAINT_BYTES $F030, $C0F0
paint_outline:
        PAINT_BYTES $0030, $C000
paint_blank:
        PAINT_BYTES $0000, $0000
paint_dots:
        PAINT_BYTES $1000, $0080

PAINT_PAIR_OFFSET equ 32
paint_line:
        ld hl,0                         ; 3
paint_left_bytes equ $ - 2
        ld (SCREEN_TOP),hl              ; 5
paint_left equ $ - 2
        ld hl,0                         ; 3
paint_right_bytes equ $ - 2
        ld (SCREEN_TOP),hl              ; 5   = 16
paint_right equ $ - 2
        EDIT_NEXT_NEAR paint_advance, 16
        ds PAINT_PAIR_OFFSET - ($ - paint_line)
; The next pair of lines: the middle, the lower outer one, or none
paint_pair:
        ld a,(paint_left + 1)           ; 4
        cp $E0                          ; 2   lines 3 and 4 are $D8 to $E7
        jr c,paint_pair_middle                    ; 2/3
        cp $F0                          ; 2
        jr nc,paint_pair_done                     ; 2/3   = 12
        ld a,0                          ; 2
paint_outer_bottom equ $ - 1
        ld (live_edit_phase),a          ; 4   = 18
        END_PHASE 18
paint_pair_middle:                                ; 9
        ld a,0                          ; 2
paint_middle equ $ - 1
        ld (live_edit_phase),a          ; 4   = 15
        END_PHASE 15
paint_pair_done:                                  ; 13
        EDIT_NEXT paint_next, 13
; Down a pixel line. Line 1 is $C8 to $CF, so bit 3 is set at a pair's first.
paint_advance:
        ld hl,paint_left + 1            ; 3
        ld a,(hl)                       ; 2
        add a,high $0800                ; 2
        ld (hl),a                       ; 2
        ld (paint_right + 1),a          ; 4
        and $08                         ; 2
        rlca                            ; 1
        rlca                            ; 1
        add a,low paint_line            ; 2   paint_line or paint_pair
        ld (live_edit_phase),a          ; 4   = 23
        END_PHASE 23
        ASSERT $08 * 4 == PAINT_PAIR_OFFSET && paint_pair == paint_line + PAINT_PAIR_OFFSET
        ASSERT high paint_pair == high paint_line

paint_next:
        ld a,(live_paint_entry)         ; 4
        add a,LIVE_DRUM_BYTES           ; 2
        ld (live_paint_entry),a         ; 4   = 10
        EDIT_NEXT paint_next_check, 10
paint_next_check:
        ld hl,(live_paint_entry)        ; 5
        inc l                           ; 1
        ld a,(live_edit_drum + 1)       ; 4
        cp (hl)                         ; 2   (the byte after the table is no channel's)
        jr nz,paint_next_check_done                     ; 2/3   = 14
        EDIT_NEXT paint_drum, 14
paint_next_check_done:                                  ; 15
        EDIT_NEXT edit_pick, 15

; =============================================================================
; The editor: the selected drum's name is inverse. The new name is inverted,
; then the old one. After each pixel line edit_pick looks at the step keys.
; =============================================================================
HIGHLIGHT_NAME_BYTES equ 14             ; 7 characters

highlight_check:
        ld a,(live_drum)                ; 4
        ld hl,live_drum_shown           ; 3
        cp (hl)                         ; 2
        jr z,highlight_check_same                      ; 2/3
        inc l                           ; 1
        ld (hl),a                       ; 2   live_highlight_drum  = 14
        EDIT_NEXT highlight_find, 14
highlight_check_same:                                  ; 12
        EDIT_NEXT edit_pick, 12
highlight_find:
        ld hl,live_drums                ; 3   goes round the 8
highlight_entry equ $ - 2
        ld a,(live_highlight_drum)      ; 4
        cp (hl)                         ; 2
        jr z,highlight_find_found                     ; 2/3
        ld a,l                          ; 1
        add a,LIVE_DRUM_BYTES           ; 2
        res 5,a                         ; 2   from the last back to the first
        ld (highlight_entry),a          ; 4   = 20
        END_PHASE 20
highlight_find_found:                                 ; 12
        EDIT_NEXT highlight_aim, 12
        ASSERT low live_drums == $C0 && 8 * LIVE_DRUM_BYTES == $20
highlight_aim:
        ld hl,(highlight_entry)         ; 5
        inc l                           ; 1
        inc l                           ; 1
        inc l                           ; 1
        ld a,(hl)                       ; 2
        ld (live_highlight_address),a   ; 4   = 14
        EDIT_NEXT highlight_aim_line, 14
highlight_aim_line:
        ld hl,(highlight_entry)         ; 5
        inc l                           ; 1
        inc l                           ; 1
        ld a,(hl)                       ; 2
        sub high $0800                  ; 2   pixel line 0
        ld (live_highlight_address + 1),a ; 4 = 15
        EDIT_NEXT highlight_start, 15
highlight_start:
        ld hl,highlight_invert          ; 3
        ld (live_idle_phase),hl         ; 5   = 8
        EDIT_NEXT highlight_invert, 8

        KEEP_IN_PAGE 56
highlight_invert:
        ld hl,(live_highlight_address)  ; 5
        ld a,(hl)                       ; 2
        xor c                           ; 1
        ld (hl),a                       ; 2
        inc l                           ; 1
        ld a,(hl)                       ; 2
        xor c                           ; 1
        ld (hl),a                       ; 2   = 16
        EDIT_NEXT_NEAR highlight_along, 16
highlight_along:
        ld a,(live_highlight_address)   ; 4
        add a,2                         ; 2
        ld (live_highlight_address),a   ; 4
        and $0F                         ; 2   a row starts at a multiple of 64
        cp HIGHLIGHT_NAME_BYTES         ; 2
        jr z,highlight_along_end                       ; 2/3   = 16
        EDIT_NEXT_NEAR highlight_invert, 16
highlight_along_end:                                   ; 17
        EDIT_NEXT_NEAR highlight_line_end, 17
highlight_line_end:
        ld a,(live_highlight_address)   ; 4
        and $C0                         ; 2
        ld (live_highlight_address),a   ; 4   = 10
        EDIT_NEXT highlight_next_line, 10
highlight_next_line:
        ld a,(live_highlight_address + 1) ; 4
        add a,high $0800                ; 2
        jr c,highlight_next_line_done                      ; 2/3
        ld (live_highlight_address + 1),a ; 4 = 12
        EDIT_NEXT edit_pick, 12
highlight_next_line_done:                                  ; 9
        EDIT_NEXT highlight_done, 9
highlight_done:
        ld a,(live_highlight_second)    ; 4
        xor 1                           ; 2
        ld (live_highlight_second),a    ; 4
        jr z,highlight_done_both                      ; 2/3   = 12
        EDIT_NEXT highlight_swap, 12
highlight_done_both:                                  ; 13
        EDIT_NEXT highlight_rest, 13
highlight_swap:
        ld hl,(live_drum_shown)         ; 5   and live_highlight_drum
        ld a,h                          ; 1
        ld h,l                          ; 1
        ld l,a                          ; 1
        ld (live_drum_shown),hl         ; 5   = 13
        EDIT_NEXT highlight_find, 13
highlight_rest:
        ld hl,highlight_check           ; 3
        ld (live_idle_phase),hl         ; 5   = 8
        EDIT_NEXT edit_pick, 8

; =============================================================================
; The play head
; =============================================================================

; Take the divisions that have started, off what is left of the span
head_watch:
        ld hl,live_divisions_started    ; 3
        ld a,(hl)                       ; 2
        or a                            ; 1
        jr z,head_watch_none                      ; 2/3
        ld (hl),0                       ; 3
        ld (head_started),a             ; 4   = 15
        HEAD_NEXT head_count, 15
head_watch_none:                                  ; 9
        END_PHASE 9
head_count:
        ld a,(live_head_left)           ; 4
        sub 0                           ; 2
head_started equ $ - 1
        ld (live_head_left),a           ; 4
        dec a                           ; 1
        jp m,head_count_over                      ; 3   = 14: none left, or fewer
        HEAD_NEXT head_watch, 14
head_count_over:
        HEAD_NEXT head_span_start, 14
; The next span: more than one if the head is behind
head_span_start:
        ld hl,live_head_spans           ; 3
head_span equ $ - 2
        ld a,(hl)                       ; 2
        ld hl,live_head_left            ; 3
        add a,(hl)                      ; 2
        ld (hl),a                       ; 2   = 12
        HEAD_NEXT head_span_key, 12
head_span_key:
        ld hl,(head_span)               ; 5
        inc l                           ; 1
        ld a,(hl)                       ; 2
        ld (live_head_key),a            ; 4   = 12
        HEAD_NEXT head_span_next, 12
        KEEP_IN_PAGE 40
head_span_next:
        ld a,(head_span)                ; 4
        add a,2                         ; 2
        cp low live_head_spans          ; 2
live_head_spans_end_low equ $ - 1       ; from the page
        jr z,head_span_next_last                      ; 2/3
        ld (head_span),a                ; 4   = 14
        HEAD_NEXT head_span_check, 14
head_span_next_last:                                  ; 11
        ld a,low live_head_spans        ; 2
        ld (head_span),a                ; 4   = 17
        HEAD_NEXT_NEAR head_span_check, 17
head_span_check:
        ld a,(live_head_left)           ; 4
        dec a                           ; 1
        jp m,head_span_check_over                      ; 3   = 8
        HEAD_NEXT head_invert, 8
head_span_check_over:
        HEAD_NEXT head_span_start, 8

; Invert the key in live_head_key, then the one that was inverse before
head_invert:
        ld a,(live_head_key)            ; 4
        or a                            ; 1
        jr z,head_invert_none                      ; 2/3
        ld (head_line_0),a              ; 4
        ld (head_line_1),a              ; 4   = 15
        HEAD_NEXT head_invert_aim, 15
head_invert_none:                                  ; 8
        HEAD_NEXT head_invert_end, 8
        KEEP_IN_PAGE 52
head_invert_aim:
        ld a,(live_head_key)            ; 4
        ld (head_line_2),a              ; 4
        ld (head_line_3),a              ; 4
        ld (head_line_4),a              ; 4   = 16
        HEAD_NEXT_NEAR head_invert_aim_lower, 16
head_invert_aim_lower:
        ld a,(live_head_key)            ; 4
        ld (head_line_5),a              ; 4
        ld (head_line_6),a              ; 4
        ld (head_line_7),a              ; 4   = 16
        HEAD_NEXT_NEAR head_invert_line_0, 16

        MACRO HEAD_INVERT_LINE pixel_line, following_line
        ld hl,SCREEN_TOP + (pixel_line) * $0800 + LIVE_KEYS_ROW * 64 ; 3
        ld a,(hl)                       ; 2
        xor c                           ; 1
        ld (hl),a                       ; 2
        inc l                           ; 1
        ld a,(hl)                       ; 2
        xor c                           ; 1
        ld (hl),a                       ; 2   = 14
        HEAD_NEXT following_line, 14
        ENDM
HEAD_LINE_OPERAND equ 1
head_invert_line_0:
        HEAD_INVERT_LINE 0, head_invert_line_1
head_invert_line_1:
        HEAD_INVERT_LINE 1, head_invert_line_2
head_invert_line_2:
        HEAD_INVERT_LINE 2, head_invert_line_3
head_invert_line_3:
        HEAD_INVERT_LINE 3, head_invert_line_4
head_invert_line_4:
        HEAD_INVERT_LINE 4, head_invert_line_5
head_invert_line_5:
        HEAD_INVERT_LINE 5, head_invert_line_6
head_invert_line_6:
        HEAD_INVERT_LINE 6, head_invert_line_7
head_invert_line_7:
        HEAD_INVERT_LINE 7, head_invert_end
head_line_0 equ head_invert_line_0 + HEAD_LINE_OPERAND
head_line_1 equ head_invert_line_1 + HEAD_LINE_OPERAND
head_line_2 equ head_invert_line_2 + HEAD_LINE_OPERAND
head_line_3 equ head_invert_line_3 + HEAD_LINE_OPERAND
head_line_4 equ head_invert_line_4 + HEAD_LINE_OPERAND
head_line_5 equ head_invert_line_5 + HEAD_LINE_OPERAND
head_line_6 equ head_invert_line_6 + HEAD_LINE_OPERAND
head_line_7 equ head_invert_line_7 + HEAD_LINE_OPERAND

head_invert_end:
        ld a,(live_head_second)         ; 4
        xor 1                           ; 2
        ld (live_head_second),a         ; 4
        jr z,head_invert_end_both                      ; 2/3   = 12
        HEAD_NEXT head_swap, 12
head_invert_end_both:                                  ; 13
        HEAD_NEXT head_watch, 13
head_swap:
        ld hl,(live_head_shown)         ; 5   and live_head_key
        ld a,h                          ; 1
        ld h,l                          ; 1
        ld l,a                          ; 1
        ld (live_head_shown),hl         ; 5   = 13
        HEAD_NEXT head_invert, 13

; =============================================================================
; Variables. engine_run_live clears those from live_cleared.
; =============================================================================
live_recording:         db 0            ; from the page: not 0 to record
live_drum:              dw $0101        ; the selected drum: its code, its channel's bits
live_edit_drum:         dw 0            ; the same for the step being edited
live_edit_start:        dw 0            ; that step's first division
live_edit_was_on:       db 0            ; not 0 once the drum was found in it
live_paint_entry:       dw live_drums   ; the drum being drawn: always in live_drums
live_idle_phase:        dw 0            ; the editor's with no step key latched
live_highlight_address: dw 0
live_step_keys_before:  db 0
live_head_left:         db 0            ; divisions left of the head's span
        ALIGN 8                         ; for INC L
live_drum_shown:        db 0            ; the code of the drum whose name is inverse
live_highlight_drum:    db 0            ; must follow: the name being inverted, 0 if none has been
live_follow_seen:       db 0            ; IX as last seen, low byte
live_divisions_started: db 0            ; must follow: since the head last looked
live_command_keys:      db 0            ; not 0: a command key is down
live_commands_awaited:  db 0            ; must follow: 1 once none has been down
        ALIGN 8
live_cleared:
live_head_shown:        db 0            ; the key inverse now, or 0
live_head_key:          db 0            ; must follow: the key being inverted
live_step_keys:         db 0            ; down at the last scan
live_step_latch:        db 0            ; pressed, and not taken yet
live_edited:            db 0            ; not 0 once a step has been changed
live_highlight_second:  db 0            ; 1 while the old name is turned back
live_head_second:       db 0            ; and the old key
        ASSERT $ - live_cleared <= 8
        ds live_cleared + 8 - $
