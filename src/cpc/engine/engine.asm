; =============================================================================
; SpecDrum MX playback engine for the Amstrad CPC (see ENGINE.md)
;
; The Spectrum engine's design (src/spectrum/engine/engine.asm) with the
; CPC's timing and ports: one loop mixes three channels into the DAC and,
; between samples, runs one short task of a fixed length. What it plays is
; tools/engine_model.py's render().
;
; Time is in microseconds: the Gate Array stretches every instruction to a
; whole number of them. A pass is 8 samples and four passes are a superframe
; of 32 slots, 1,578 us: a sample every 49.3 us on average, 20,279 Hz.
;
;   slot:     0      1      2      3     4      5      6      7
;   pass 0:  chanA  chanB  chanC  tick  fetch  key    idle   bg1
;   pass 1:  chanA  chanB  chanC  tick  fetch  idle   idle   bg2
;   pass 2:  chanA  chanB  chanC  tick  fetch  idle   idle   bg3
;   pass 3:  chanA  chanB  chanC  tick  fetch  idle   bg4    ctl
;
; A slot is MIX (20 us), its task, and RET (3 us). Slots 0-3 are 49 us and
; slot 4 is 50 us in every pass, as their tasks are shared by all four.
; Slots 5-7 are 49, 49, 50 in passes 0 and 2 and 49, 50, 50 in passes 1
; and 3. The comment on each path gives its microseconds before the padding.
;
; SP walks slot_table, so each RET goes on to the next slot, and the stack
; can't be used inside the loop. Interrupts are off.
;
; Registers while the loop runs:
;   BC', DE', HL'  sample pointers for channels A, B, C
;   B              the DAC port's high byte ($FF AmDrum, $EF printer port)
;   C              INVERSE_BITS, for the tasks that draw (live.asm)
;   D              trigger requests: a division byte the channel tasks act on
;   E              the next division byte (peeked at IX)
;   IY             passes left before the next division
;   IX             pattern read pointer
;   HL, A          scratch
;
; The includer defines KIT_BASE: the page-aligned kit, voices 2,3,4,5,6,7,8,1
; as on tape. For the AmDrum voice 1 is stored with its sign bit flipped
; (XOR $80), which puts the DAC's offset in the data. For the Digiblaster it
; is stored as it is: the CPC inverts bit 7 of the printer port.
; =============================================================================

DAC_AMDRUM          equ 0
DAC_DIGIBLASTER     equ 1

MIX_MICROSECONDS    equ 20
RET_MICROSECONDS    equ 3

PPI_PORT_A          equ $F4             ; high bytes of the PPI's ports
PPI_PORT_C          equ $F6
PPI_CONTROL         equ $F7
PSG_KEYBOARD_REGISTER equ 14
PSG_SELECT_REGISTER equ $C0             ; port C: the sound chip latches port A
PSG_READ            equ $40             ; port C: the sound chip drives port A
PPI_PORT_A_INPUT    equ $92             ; control: ports A and B in, C out
PPI_PORT_A_OUTPUT   equ $82             ; control: the firmware's setting

; The slot table is built when play starts, in 512 bytes of the screen's RAM
; that it doesn't show (ui/screen.asm)
slot_table          equ $E600
SLOT_TABLE_BYTES    equ 512
PASS_SLOTS          equ 8
SLOT_TABLE_PASSES   equ 16              ; four superframes; live play's is eight
        ASSERT SLOT_TABLE_PASSES * 2 * PASS_SLOTS * 2 == SLOT_TABLE_BYTES

BACKGROUND_LIST_ENDED equ $FF
PREVIEW_IDLE_SCANS  equ 40              ; of 6.3 ms: a quarter of a second
TEMPO_UP            equ $01             ; the arrows' bits in keyboard line 0
TEMPO_DOWN          equ $04
TEMPO_KEYS          equ TEMPO_UP | TEMPO_DOWN

; ---- kit layout -------------------------------------------------------------
V2_PG               equ KIT_BASE >> 8
V3_PG               equ V2_PG + 12
V4_PG               equ V3_PG + 12
V5_PG               equ V4_PG + 12
V6_PG               equ V5_PG + 8
V7_PG               equ V6_PG + 8
V8_PG               equ V7_PG + 12
V1_PG               equ V8_PG + 12

        ASSERT (KIT_BASE & $FF) == 0

; ---- MIX: one sample out (20 us) --------------------------------------------
        MACRO MIX
        exx                             ; 1
        ld a,(bc)                       ; 2   channel A
        add a,(hl)                      ; 2   channel C
        ex de,hl                        ; 1
        add a,(hl)                      ; 2   channel B
        inc hl                          ; 2
        ex de,hl                        ; 1
        inc bc                          ; 2
        inc hl                          ; 2
        exx                             ; 1
        out (c),a                       ; 4   = 20
        ENDM

; ---- SPEND microseconds: does nothing for that long, in few bytes. Loses HL
; and the flags.
        MACRO SPEND microseconds
          DUP (microseconds) / 3
            add hl,hl                   ; 3
          EDUP
          DUP (microseconds) % 3
            nop                         ; 1
          EDUP
        ENDM

; ---- NEXT_SLOT length, used: fill a slot of `length` us whose task has used
; `used` of them, then on to the next slot.
        MACRO NEXT_SLOT length, used
        ASSERT (length) - MIX_MICROSECONDS - RET_MICROSECONDS - (used) >= 0
        SPEND (length) - MIX_MICROSECONDS - RET_MICROSECONDS - (used)
        ret
        ENDM

; ---- channel slots (49 us): start a voice if D asks for one on this channel,
; else go back to silence when the voice has finished.
        MACRO T_CHAN mask, rhi, rlo, endvar, silence_page, silence_low
        ld a,d                          ; 1
        and mask                        ; 2
        jr nz,.trigger                  ; 2/3
        ld a,(endvar)                   ; 4
        exx                             ; 1
        cp rhi                          ; 1
        jr z,.end                       ; 2/3
        exx                             ; 1   = 14: still playing
        NEXT_SLOT 49, 14
.trigger:                               ; 6
        ld l,a                          ; 1
        ld h,high trigger_pages         ; 2
        ld a,(hl)                       ; 2   the page after the voice
        ld (endvar),a                   ; 4
          IF mask == $01
        dec l                           ; 1   its first page: below for A
          ELSE
        inc l                           ; 1   above for B and C
          ENDIF
        ld a,(hl)                       ; 2
        exx                             ; 1
        ld rhi,a                        ; 1
        ld rlo,0                        ; 2
        exx                             ; 1   = 23
        NEXT_SLOT 49, 23
.end:                                   ; 14
        ld rhi,silence_page             ; 2
        ld rlo,silence_low                        ; 2
        exx                             ; 1
        ld a,silence_page               ; 2
        ld (endvar),a                   ; 4   = 25
        NEXT_SLOT 49, 25
        ENDM

; =============================================================================
; Entry points
; =============================================================================

; engine_select_dac: A = DAC_AMDRUM or DAC_DIGIBLASTER. Call before playing.
engine_select_dac:
        ld bc,$FF80                     ; B = port, C = channel A's silence
        or a
        jr z,.store
        ld bc,$EF00
.store: ld a,b
        ld (dac_port_high),a
        ld (dac_port_high_exit),a
        ld a,c
        ld (dac_silence),a
        ld hl,silence_a
        ld b,8
.fill:  ld (hl),a
        inc hl
        djnz .fill
        ret

; engine_set_stop_key: D = keyboard line, E = that key's bit mask (0: none).
; The line has to be one the engine scans: 0, 1, 2 or 5 to 8.
engine_set_stop_key:
        ld a,d
        add a,low engine_key_lines
        ld (stop_key_address),a
        ld (stop_key_address_continuing),a
        ld a,high engine_key_lines
        ld (stop_key_address + 1),a
        ld (stop_key_address_continuing + 1),a
        ld a,e
        ld (stop_key_mask),a
        ld (stop_key_mask_continuing),a
        ret

; engine_play_song: HL = song image (the SpecDrum's layout, absolute
; pointers). Plays the song list once, or until the stop key. The drum keys
; play over it.
; engine_run_song: the same from list entry BC (from 0, less than the list's
; length).
; engine_run_list: HL = a list as a song's (loops, pattern address; a 0 ends
; it), DE = passes per division, BC = where it goes on when it ends (the same
; list loops it for ever).
; engine_run_preview: plays the drum keys that are down and any pressed after,
; until none has been down for a quarter of a second. Returns A = the drum
; (1-8) triggered last, or 0.
; Each returns with interrupts off, and has used every register, the alternate
; set included.
engine_play_song:
        ld bc,0
engine_run_song:
        ld (engine_first_step),bc
        ld e,(hl)
        inc hl
        ld d,(hl)                       ; DE -> pattern directory
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)                       ; BC = stored tempo
        inc bc                          ; a division lasts that + 1 passes
        push bc
        inc hl
        inc hl
        ld l,(hl)                       ; directory entries, 3 bytes each
        ld h,0
        ld b,h
        ld c,l
        add hl,hl
        add hl,bc
        add hl,de                       ; HL -> song list
        ld bc,(engine_first_step)
        add hl,bc
        add hl,bc
        add hl,bc
        pop de                          ; DE = passes per division
        ld bc,tail_list
engine_run_list:
        di
        ld (engine_stack_pointer),sp
        ld (engine_passes),de
        ld (engine_restart),bc
        xor a
        ld (preview_ends),a
        ld a,(hl)                       ; loops of the first entry
        or a
        jp z,engine_return              ; empty list
        dec a
        ld (engine_repeats),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)                       ; DE = first pattern
        inc hl
        ld (engine_next_entry),hl
        ld iy,2                         ; one pass of lead, as the Spectrum's
        jr engine_start_playing

engine_run_preview:
        di
        ld (engine_stack_pointer),sp
        ld a,1
        ld (preview_ends),a
        ld hl,0
        ld (engine_passes),hl           ; 65,536 passes of silence a division
        ld hl,preview_list
        ld (engine_restart),hl
        ld (engine_next_entry),hl
        ld a,255
        ld (engine_repeats),a
        ld de,preview_pattern
        ld iy,0

; DE = the first pattern, IY = passes until its first division
engine_start_playing:
        ld (engine_next_pattern),de
        push de
        pop ix
        call engine_build_slot_table
        ld a,1                          ; work out the pattern after the first
        ld (engine_background),a
        xor a
        ld (engine_exit_requested),a
        ld (division_fired),a
        ld (tempo_direction),a
        ld (gathered_trigger),a
        ld (pending_trigger),a
        ld (last_trigger),a
        ld hl,engine_key_lines
        ld b,engine_key_lines_end - engine_key_lines
.clear_keys:
        ld (hl),a
        inc hl
        djnz .clear_keys
        ld a,PREVIEW_IDLE_SCANS
        ld (preview_idle_scans),a
        ld a,high silence_a
        ld (engine_end_a),a
        ld a,high silence_bc
        ld (engine_end_b),a
        ld (engine_end_c),a

        ; the sound chip drives the keyboard's lines onto PPI port A, which is
        ; an input while the engine runs
        ld bc,PPI_PORT_A * 256 + PSG_KEYBOARD_REGISTER
        out (c),c
        ld bc,PPI_PORT_C * 256 + PSG_SELECT_REGISTER
        out (c),c
        ld bc,PPI_PORT_C * 256
        out (c),c
        ld bc,PPI_CONTROL * 256 + PPI_PORT_A_INPUT
        out (c),c

        exx
        ld bc,silence_a
        ld de,silence_bc
        ld hl,silence_bc
        exx
        ld bc,INVERSE_BITS              ; the port's low byte is of no account
dac_port_high equ $ - 1
        ld de,0
        ld a,0                          ; not 0 only for live play going on
live_resuming equ $ - 1
        or a
        call nz,live_restore
        ld sp,slot_table
        ret

; engine_build_slot_table: slot_table from the tasks at engine_slot_tasks.
engine_build_slot_table:
        ld hl,slot_tasks
engine_slot_tasks equ $ - 2
        ld de,slot_table
        ld a,SLOT_TABLE_PASSES
engine_slot_table_passes equ $ - 1
.pass:  push hl
        ld hl,slot_common_tasks
        ld bc,SLOT_COMMON_BYTES
        ldir
        pop hl
        ld c,PASS_SLOTS * 2 - SLOT_COMMON_BYTES
        ldir
        dec a
        jr nz,.pass
        ret

engine_stop:
        ld c,0
dac_silence equ $ - 1
        ld b,0
dac_port_high_exit equ $ - 1
        out (c),c
        ld bc,PPI_CONTROL * 256 + PPI_PORT_A_OUTPUT
        out (c),c
        ld bc,PPI_PORT_C * 256
        out (c),c
engine_return:
        ld sp,(engine_stack_pointer)
        ld hl,slot_tasks                ; unless engine_run_live asks for its own
        ld (engine_slot_tasks),hl
        ld a,SLOT_TABLE_PASSES
        ld (engine_slot_table_passes),a
        ld a,(preview_ends)
        or a
        ret z
        ; the drum of the last trigger, the lowest if it was a chord
        ld a,(last_trigger)
        ld e,a
        ld a,1
        bit 0,e
        ret nz
        ld a,e
        and $0E
        jr z,.channel_c
        ld a,2
        bit 3,e
        ret z
        inc a                           ; 3: code $08
        bit 1,e
        ret z
        inc a                           ; 4: code $0E
        ret
.channel_c:
        ld a,e
        rrca
        rrca
        rrca
        rrca
        and $07
        ret z
        add a,4
        ret

; =============================================================================
; The tasks
; =============================================================================

slot_channel_a:
        MIX
        T_CHAN $01, b, c, engine_end_a, high silence_a, low silence_a
slot_channel_b:
        MIX
        T_CHAN $0E, d, e, engine_end_b, high silence_bc, low silence_bc
slot_channel_c:
        MIX
        T_CHAN $70, h, l, engine_end_c, high silence_bc, low silence_bc

; ---- tick (49 us): count passes; at a division boundary hand the next
; division to the channel tasks and step past it.
slot_tick:
        MIX
        dec iy                          ; 3
        ld a,iyh                        ; 2
        or iyl                          ; 2
        jr z,.fire                      ; 2/3
        ld hl,pending_trigger           ; 3   what the drum keys asked for
        ld a,(hl)                       ; 2
        ld d,a                          ; 1
        ld (hl),0                       ; 3
        or a                            ; 1
        jr z,.none                      ; 2/3
        ld (last_trigger),a             ; 4   = 25
        NEXT_SLOT 49, 25
.none:                                  ; 22
        NEXT_SLOT 49, 22
.fire:                                  ; 10
        ld iy,0                         ; 4   the operand is engine_passes
engine_passes equ $ - 2                 ; passes per division as played
        ld d,e                          ; 1
        inc ix                          ; 3
        ld a,TEMPO_KEYS                 ; 2   the tempo keys get a turn
        ld (division_fired),a           ; 4   = 24
        NEXT_SLOT 49, 24

; ---- fetch (50 us): keep E = the division at IX. At a terminator jump to the
; pattern worked out in advance, and ask for the one after it.
slot_fetch:
        MIX
        ld a,(ix+0)                     ; 5
        or a                            ; 1
        jp m,.terminator                ; 3
        ld e,a                          ; 1   = 10
        NEXT_SLOT 50, 10
.terminator:                            ; 9
        ld ix,(engine_next_pattern)     ; 6
        ld a,(ix+0)                     ; 5
        ld e,a                          ; 1
        ld a,1                          ; 2
        ld (engine_background),a        ; 4   = 27
        NEXT_SLOT 50, 27

; ---- the keyboard: three tasks a line, in the spare slots ----------------
; The scan task reads a line into engine_key_lines. The next keeps what is
; newly down since last time, and the one after adds those drums to
; gathered_trigger. Once every line has been read, commit hands that to tick as
; pending_trigger, so keys pressed together start together.

; scan (49 us): select the line and read it
        MACRO KEY_SCAN line
        ld b,PPI_PORT_C                 ; 2
        ld a,$40 | line                 ; 2   read the sound chip
        out (c),a                       ; 4
        ld a,(dac_port_high)            ; 4
        ld b,a                          ; 1
        ld a,PPI_PORT_A                 ; 2
        in a,(0)                        ; 3   the port's high byte is A
        cpl                             ; 1   1 = down
        ld (engine_key_lines + line),a         ; 4   = 23
        NEXT_SLOT 49, 23
        ENDM

; newly down (49 us): the new keys are left turned `turn` bits to the right
; (-1: one to the left), which puts the line's drum keys from bit 1 up
        MACRO KEY_EDGES line, turn_instruction, turns
        ld hl,engine_key_lines + line          ; 3
        ld a,(engine_key_lines_before + line)  ; 4
        cpl                             ; 1
        and (hl)                        ; 2
          DUP turns
        turn_instruction                ; 1 each, at most 3
          EDUP
        ld (keys_newly_down),a          ; 4
        ld a,(hl)                       ; 2
        ld (engine_key_lines_before + line),a  ; 4   = 20 + turns
        NEXT_SLOT 49, 20 + turns
        ENDM

; merge (49 us): the new keys index a table of pairs: what of gathered_trigger
; to keep, and the codes to add
        MACRO KEY_MERGE table, mask
        ld a,(keys_newly_down)          ; 4
        and mask                        ; 2
        add a,low table                 ; 2
        ld l,a                          ; 1
        ld h,high table                 ; 2
        ld a,(gathered_trigger)         ; 4
        and (hl)                        ; 2
        inc l                           ; 1
        or (hl)                         ; 2
        ld (gathered_trigger),a         ; 4   = 24
        NEXT_SLOT 49, 24
        ENDM

slot_scan_0:
        MIX
        KEY_SCAN 0
slot_edges_0:
        MIX
        KEY_EDGES 0, rrca, 3
slot_scan_1:
        MIX
        KEY_SCAN 1
slot_edges_1:
        MIX
        KEY_EDGES 1, rrca, 1
slot_scan_2:
        MIX
        KEY_SCAN 2
slot_edges_2:
        MIX
        KEY_EDGES 2, rrca, 3
slot_scan_5:
        MIX
        KEY_SCAN 5
slot_edges_5:
        MIX
        KEY_EDGES 5, rlca, 1
slot_scan_6:
        MIX
        KEY_SCAN 6
slot_edges_6:
        MIX
        KEY_EDGES 6, rlca, 1
slot_scan_7:
        MIX
        KEY_SCAN 7
slot_edges_7:
        MIX
        KEY_EDGES 7, rlca, 1
slot_scan_8:
        MIX
        KEY_SCAN 8
slot_edges_8:
        MIX
        KEY_EDGES 8, rlca, 1
slot_merge_0:
        MIX
        KEY_MERGE merge_line_0, $06
slot_merge_1:
        MIX
        KEY_MERGE merge_line_1, $3E
slot_merge_2:
        MIX
        KEY_MERGE merge_line_2, $02
slot_merge_5:
        MIX
        KEY_MERGE merge_line_5, $06
slot_merge_6:
        MIX
        KEY_MERGE merge_line_6, $06
slot_merge_7:
        MIX
        KEY_MERGE merge_line_7, $06
slot_merge_8:
        MIX
        KEY_MERGE merge_line_8, $06

; ---- tempo (50 us, three of them): UP held takes a pass off each division,
; DOWN adds one, once for each division, within the original's limits
slot_tempo_read:
        MIX
        ld hl,division_fired            ; 3   TEMPO_KEYS or 0
        ld a,(hl)                       ; 2
        ld (hl),0                       ; 3
        ld hl,engine_key_lines + 0      ; 3
        and (hl)                        ; 2
        ld (tempo_direction),a          ; 4   = 17
        NEXT_SLOT 50, 17
slot_tempo_faster:
        MIX
        ld a,(tempo_direction)          ; 4
        dec a                           ; 1   TEMPO_UP is 1
        jr nz,.not_asked                ; 2/3
        ld hl,(engine_passes)           ; 5
        ld a,l                          ; 1
        sub 9                           ; 2
        ld a,h                          ; 1
        sbc a,0                         ; 2
        jr c,.fastest                   ; 2/3   8 passes or fewer
        dec hl                          ; 2
        ld (engine_passes),hl           ; 5   = 27
        NEXT_SLOT 50, 27
.not_asked:                             ; 8
        NEXT_SLOT 50, 8
.fastest:                               ; 21
        NEXT_SLOT 50, 21
slot_tempo_slower:
        MIX
        ld a,(tempo_direction)          ; 4
        cp TEMPO_DOWN                   ; 2
        jr nz,.not_asked                ; 2/3
        ld hl,(engine_passes)           ; 5
        ld a,h                          ; 1
        cp 9                            ; 2
        jr nc,.slowest                  ; 2/3
        inc hl                          ; 2
        ld (engine_passes),hl           ; 5   = 25
        NEXT_SLOT 50, 25
.not_asked:                             ; 9
        NEXT_SLOT 50, 9
.slowest:                               ; 19
        NEXT_SLOT 50, 19

; ---- commit (49 us): the whole matrix has been read
slot_commit:
        MIX
        ld hl,gathered_trigger          ; 3
        ld a,(hl)                       ; 2
        or a                            ; 1
        jr z,.none                      ; 2/3
        ld (pending_trigger),a          ; 4
        ld (hl),0                       ; 3   = 15
        NEXT_SLOT 49, 15
.none:                                  ; 9
        NEXT_SLOT 49, 9

; ---- watch (49 us, three of them): while a drum key is down a preview goes on
slot_watch_top_row:
        MIX
        ld hl,engine_key_lines + 5             ; 3   lines 5 to 8, bits 0 and 1
        ld a,(hl)                       ; 2
        inc l                           ; 1
        or (hl)                         ; 2
        inc l                           ; 1
        or (hl)                         ; 2
        inc l                           ; 1
        or (hl)                         ; 2
        and $03                         ; 2
        jr z,.none                      ; 2/3
        ld a,PREVIEW_IDLE_SCANS         ; 2
        ld (preview_idle_scans),a       ; 4   = 24
        NEXT_SLOT 49, 24
.none:                                  ; 19
        NEXT_SLOT 49, 19
slot_watch_keypad:
        MIX
        ld a,(engine_key_lines + 0)            ; 4
        and $30                         ; 2
        ld l,a                          ; 1
        ld a,(engine_key_lines + 1)            ; 4
        and $7C                         ; 2
        or l                            ; 1
        jr z,.none                      ; 2/3
        ld a,PREVIEW_IDLE_SCANS         ; 2
        ld (preview_idle_scans),a       ; 4   = 22
        NEXT_SLOT 49, 22
.none:                                  ; 17
        NEXT_SLOT 49, 17
; the last: f4, then count down, and end a preview that has been quiet
slot_watch_end:
        MIX
        ld hl,preview_idle_scans        ; 3
        ld a,(engine_key_lines + 2)            ; 4
        and $10                         ; 2
        jr nz,.held                     ; 2/3
        dec (hl)                        ; 3
        jr nz,.going                    ; 2/3
        ld (hl),1                       ; 3   stays at its end
        ld a,(preview_ends)             ; 4   0 while a song plays
        ld (engine_exit_requested),a    ; 4   = 27
        NEXT_SLOT 50, 27
.held:                                  ; 12
        ld (hl),PREVIEW_IDLE_SCANS      ; 3   = 15
        NEXT_SLOT 50, 15
.going:                                 ; 17
        NEXT_SLOT 50, 17

slot_idle_49:
        MIX
        NEXT_SLOT 49, 0
slot_idle_50:
        MIX
        NEXT_SLOT 50, 0

; ---- bg1..bg4: work out the pattern after the one that just started -------
; engine_background: 0 idle, 1 asked (by fetch), 2 read the list entry,
; 3 entry read, BACKGROUND_LIST_ENDED restart the list.

; bg1 (50 us): repeat the pattern while it has loops left
slot_background_1:
        MIX
        ld a,(engine_background)        ; 4
        inc a                           ; 1
        jr z,.restart                   ; 2/3
        cp 2                            ; 2
        jr nz,.idle                     ; 2/3
        ld hl,engine_repeats            ; 3
        ld a,(hl)                       ; 2
        or a                            ; 1
        jr z,.need                      ; 2/3
        dec (hl)                        ; 3   the same pattern again
        inc hl                          ; 2   engine_background
        ld (hl),0                       ; 3   = 27
        NEXT_SLOT 50, 27
.need:                                  ; 20
        inc hl                          ; 2
        ld (hl),2                       ; 3   = 25: read the next entry
        NEXT_SLOT 50, 25
.idle:                                  ; 12
        NEXT_SLOT 50, 12
.restart:                               ; 8
        ld hl,(engine_restart)          ; 5
        ld (engine_next_entry),hl       ; 5
        ld a,2                          ; 2
        ld (engine_background),a        ; 4   = 24
        NEXT_SLOT 50, 24

; bg2 (50 us): read the loop count of the next list entry
slot_background_2:
        MIX
        ld a,(engine_background)        ; 4
        cp 2                            ; 2
        jr nz,.skip                     ; 2/3
        ld hl,(engine_next_entry)       ; 5
        ld a,(hl)                       ; 2
        sub 1                           ; 2   loops - 1; carry: the list ended
        jr c,.ended                     ; 2/3
        ld l,a                          ; 1
        ld h,3                          ; 2
        ld (engine_repeats),hl          ; 5   = 27: and engine_background = 3
        NEXT_SLOT 50, 27
.ended:                                 ; 20
        ld (engine_background),a        ; 4   = 24: A = BACKGROUND_LIST_ENDED
        NEXT_SLOT 50, 24
.skip:                                  ; 9
        NEXT_SLOT 50, 9
        ASSERT BACKGROUND_LIST_ENDED == $FF

; bg3 (50 us): the entry's pattern becomes the next pattern
slot_background_3:
        MIX
        ld a,(engine_background)        ; 4
        cp 3                            ; 2
        jr nz,.skip                     ; 2/3
        ld hl,(engine_next_entry)       ; 5
        inc hl                          ; 2
        ld a,(hl)                       ; 2
        inc hl                          ; 2
        ld h,(hl)                       ; 2
        ld l,a                          ; 1
        ld (engine_next_pattern),hl     ; 5   = 27
        NEXT_SLOT 50, 27
.skip:                                  ; 9
        NEXT_SLOT 50, 9

; bg4 (50 us): step to the following entry; done
slot_background_4:
        MIX
        ld hl,engine_background         ; 3
        ld a,(hl)                       ; 2
        sub 3                           ; 2   A = 0 when it goes
        jr nz,.skip                     ; 2/3
        ld (hl),a                       ; 2   idle
        ld hl,(engine_next_entry)       ; 5
        inc hl                          ; 2
        inc hl                          ; 2
        inc hl                          ; 2
        ld (engine_next_entry),hl       ; 5   = 27
        NEXT_SLOT 50, 27
.skip:                                  ; 10
        NEXT_SLOT 50, 10

; ---- ctl (50 us): stop on the stop key or at the end of the song, else go
; round the slot table again
slot_control_continuing:
        MIX
        ld a,(engine_exit_requested)    ; 4
        or a                            ; 1
        jp nz,engine_stop               ; 3
        ld a,(engine_key_lines)         ; 4   the stop key's line
stop_key_address_continuing equ $ - 2
        and 0                           ; 2
stop_key_mask_continuing equ $ - 1
        jp nz,engine_stop               ; 3
        ld a,ixh                        ; 2
        cp high exit_pattern            ; 2
        jp z,engine_stop                ; 3   = 24
        NEXT_SLOT 50, 24

; the last of the table: the same, then round again
slot_control:
        MIX
        ld a,(engine_exit_requested)    ; 4
        or a                            ; 1
        jp nz,engine_stop               ; 3
        ld a,(engine_key_lines)         ; 4
stop_key_address equ $ - 2
        and 0                           ; 2
stop_key_mask equ $ - 1
        jp nz,engine_stop               ; 3
        ld a,ixh                        ; 2
        cp high exit_pattern            ; 2
        jp z,engine_stop                ; 3
        ld sp,slot_table                ; 3   = 27
        NEXT_SLOT 50, 27

        INCLUDE "cpc/engine/live.asm"

; =============================================================================
; Data
; =============================================================================

; Four superframes of four passes. Each superframe has six spare slots of 49
; us and one of 50, where the keyboard's tasks go, so every line is read once
; in four superframes: 16 passes, 6.3 ms.
; Only the three last slots of each pass are listed. engine_build_slot_table puts
; the five that every pass starts with before them.
        MACRO SUPERFRAME spare_1, spare_2, spare_3, long_spare, spare_4, spare_5, spare_6, last_task
        dw spare_1, spare_2, slot_background_1
        dw spare_3, long_spare, slot_background_2
        dw spare_4, spare_5, slot_background_3
        dw spare_6, slot_background_4, last_task
        ENDM

slot_common_tasks:
        dw slot_channel_a, slot_channel_b, slot_channel_c, slot_tick, slot_fetch
SLOT_COMMON_BYTES equ $ - slot_common_tasks
slot_tasks:
        SUPERFRAME slot_scan_0, slot_edges_0, slot_merge_0, slot_tempo_read, slot_scan_1, slot_edges_1, slot_merge_1, slot_control_continuing
        SUPERFRAME slot_scan_2, slot_edges_2, slot_merge_2, slot_tempo_faster, slot_scan_5, slot_edges_5, slot_merge_5, slot_control_continuing
        SUPERFRAME slot_scan_6, slot_edges_6, slot_merge_6, slot_tempo_slower, slot_scan_7, slot_edges_7, slot_merge_7, slot_control_continuing
        SUPERFRAME slot_scan_8, slot_edges_8, slot_merge_8, slot_watch_end, slot_watch_top_row, slot_watch_keypad, slot_commit, slot_control

; Live play's: eight superframes, 12.6 ms. The first four read the keyboard,
; and every second one counts the divisions for the head. The packs and the
; commands come after their lines' scans, so that a key held since before play
; is seen in the first round.
slot_tasks_live:
        SUPERFRAME slot_scan_0, slot_edges_0, slot_merge_0, slot_tempo_read, slot_scan_1, slot_edges_1, slot_merge_1, slot_live_commands_0_1
        SUPERFRAME slot_scan_2, slot_edges_2, slot_merge_2, slot_live_follow, slot_scan_5, slot_edges_5, slot_merge_5, slot_tempo_faster
        SUPERFRAME slot_scan_6, slot_edges_6, slot_merge_6, slot_live_pack_uyrt, slot_scan_7, slot_edges_7, slot_merge_7, slot_live_pack_ew
        SUPERFRAME slot_scan_8, slot_edges_8, slot_merge_8, slot_live_follow, slot_scan_4, slot_scan_9, slot_commit, slot_live_commands_6_7
        SUPERFRAME slot_live_edit, slot_live_head, slot_live_edit, slot_tempo_slower, slot_live_edit, slot_live_head, slot_live_edit, slot_live_pack_qi
        SUPERFRAME slot_live_edit, slot_live_head, slot_live_edit, slot_live_follow, slot_live_head, slot_live_edit, slot_live_head, slot_live_commands_4_5
        SUPERFRAME slot_live_edit, slot_live_head, slot_live_edit, slot_live_latch, slot_live_edit, slot_live_head, slot_live_edit, slot_live_commands_8_9
        SUPERFRAME slot_live_edit, slot_live_head, slot_live_select, slot_live_follow, slot_live_edit, slot_live_head, slot_live_edit, slot_live_control

engine_stack_pointer:   dw 0
engine_repeats:         db 0            ; plays left of the current entry
engine_background:      db 0            ; must follow engine_repeats
engine_exit_requested:  db 0
engine_end_a:           db 0            ; page where each channel's voice ends
engine_end_b:           db 0            ; must follow
engine_end_c:           db 0
engine_next_pattern:    dw 0
engine_next_entry:      dw 0            ; the next list entry's loop count
engine_restart:         dw tail_list    ; where the list goes on when it ends
engine_first_step:      dw 0
preview_ends:           db 0            ; 1 while a preview plays
preview_idle_scans:     db 0            ; scans left with no drum key down
gathered_trigger:       db 0            ; codes from the keys, during a scan
pending_trigger:        db 0            ; the same once the scan is over
division_fired:         db 0            ; TEMPO_KEYS once a division has started
tempo_direction:        db 0            ; TEMPO_UP, TEMPO_DOWN or neither
last_trigger:           db 0
keys_newly_down:        db 0

; a preview's song: silence, round and round
preview_list:
        db 255
        dw preview_pattern
        db 0
preview_pattern:
        ds 8, 0
        db $80                          ; the end of the pattern

; What a line's newly pressed drum keys add to gathered_trigger. For every set
; of them, a pair: the bits to keep, and the codes. Where two drums share a
; channel, the lower one plays.
        LUA ALLPASS
        local codes = {1, 2, 8, 14, 16, 32, 48, 64}
        local channel_masks = {1, 14, 14, 14, 112, 112, 112, 112}
        -- drums: the drum of each bit of the table's index, 0 for none
        function merge_table(drums)
            for index = 0, 2 ^ #drums - 1 do
                local taken, mask, code, chosen = {}, 0, 0, {}
                for bit = 1, #drums do
                    if math.floor(index / 2 ^ (bit - 1)) % 2 == 1 and drums[bit] > 0 then
                        chosen[#chosen + 1] = drums[bit]
                    end
                end
                table.sort(chosen)
                for _, drum in ipairs(chosen) do
                    local channel = channel_masks[drum]
                    if not taken[channel] then
                        taken[channel] = true
                        mask = mask + channel
                        code = code + codes[drum]
                    end
                end
                sj.add_byte(255 - mask)
                sj.add_byte(code)
            end
        end
        ENDLUA

        ALIGN 256
engine_key_lines:              ds 10           ; as last scanned, 1 = down
engine_key_lines_before:       ds 10
engine_key_lines_end:
merge_line_0:           ; bits 4-5: f6, f3
        LUA ALLPASS
        merge_table({6, 3})
        ENDLUA
merge_line_1:           ; bits 2-6: f7, f8, f5, f1, f2
        LUA ALLPASS
        merge_table({7, 8, 5, 1, 2})
        ENDLUA
merge_line_2:           ; bit 4: f4
        LUA ALLPASS
        merge_table({4})
        ENDLUA
merge_line_5:           ; bits 0-1: 8, 7
        LUA ALLPASS
        merge_table({8, 7})
        ENDLUA
merge_line_6:           ; 6, 5
        LUA ALLPASS
        merge_table({6, 5})
        ENDLUA
merge_line_7:           ; 4, 3
        LUA ALLPASS
        merge_table({4, 3})
        ENDLUA
merge_line_8:           ; 1, 2
        LUA ALLPASS
        merge_table({1, 2})
        ENDLUA
        ASSERT low $ <= $80 && high $ == high engine_key_lines
        ds $80 - (low $)

; Live play's tables, in the rest of the page (live.asm says what they hold)
live_steps:
        MACRO LIVE_STEP latch_bit, step
        db latch_bit, 0, 0, 0, LIVE_FIRST_CELL + (step) * 6, LIVE_KEYS_ROW_LOW + LIVE_FIRST_CELL + (step) * 6, 0, 0
        ENDM
        LIVE_STEP $40, 0
        LIVE_STEP $20, 1
        LIVE_STEP $10, 2
        LIVE_STEP $04, 3
        LIVE_STEP $08, 4
        LIVE_STEP $02, 5
        LIVE_STEP $01, 6
        LIVE_STEP $80, 7
        MACRO LIVE_DRUM code, channel, row
        db code, channel, high (SCREEN_TOP + $0800 + (row) * 64), low ((row) * 64)
        ENDM
live_drums:
        LIVE_DRUM 1, $01, 4
        LIVE_DRUM 2, $0E, 6
        LIVE_DRUM 8, $0E, 7
        LIVE_DRUM 14, $0E, 8
        LIVE_DRUM 16, $70, 10
        LIVE_DRUM 32, $70, 11
        LIVE_DRUM 48, $70, 12
        LIVE_DRUM 64, $70, 13
        ASSERT $ - live_drums == 8 * LIVE_DRUM_BYTES && low end_pattern != $70

; After a song's own list: one silent division (so the last division gets its
; full length), which runs on into exit_pattern, and ctl stops there.
tail_list:
        db 1
        dw end_pattern
        db 255
        dw exit_pattern
        db 0

; Division code -> the page after the voice (at the code) and the voice's
; first page (next to it: below for channel A, above for B and C). Codes no
; song holds play silence.
        ALIGN 256
trigger_pages:
        db V1_PG, V1_PG + 8             ; codes 0 (start of 1) and 1: voice 1
        db V2_PG + 12, V2_PG            ; 2: voice 2
        db high silence_bc, high silence_bc, high silence_bc, high silence_bc
        db V3_PG + 12, V3_PG            ; 8: voice 3
        db high silence_bc, high silence_bc, high silence_bc, high silence_bc
        db V4_PG + 12, V4_PG            ; 14: voice 4
        db V5_PG + 8, V5_PG             ; 16: voice 5
        ds 14, high silence_bc
        db V6_PG + 8, V6_PG             ; 32: voice 6
        ds 14, high silence_bc
        db V7_PG + 12, V7_PG            ; 48: voice 7
        ds 14, high silence_bc
        db V8_PG + 12, V8_PG            ; 64: voice 8
        ds 62, high silence_bc          ; to code 127
        ASSERT $ == trigger_pages + 128

; A silent channel reads 8 bytes, and its task points it back at their start
; every pass. Channel A's carry the DAC's offset (engine_select_dac).
silence_a:
        ds 8, $80

live_head_spans:
        ds LIVE_HEAD_SPANS_BYTES

; end_pattern is the last byte of its page, so that stepping past it lands on
; the next page: exit_pattern, which is also the silence of channels B and C.
        ds 255 - (low $), 0
end_pattern:
        db 0
silence_bc:
exit_pattern:
        ds 8, 0
engine_end:
