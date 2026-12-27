; =============================================================================
; SpecDrum MX playback engine
;
; One loop does everything while sound plays: it mixes three channels into
; the DAC and, between samples, runs one short task. Every task takes a fixed
; number of T-states whatever path it takes, so the samples are evenly spaced
; and the tempo is exact. Nothing else runs: interrupts are off.
;
; Timing. A "pass" is 8 samples, 1381 T: the same as the original program
; measured in a simulator, so songs keep their tempo and kits their pitch
; (20,276 Hz at 3.5 MHz). Four passes make a "superframe" of 32 slots. Each
; slot is MIX (67 T) followed by one task:
;
;   slot:     0      1      2      3     4      5        6        7
;   pass 0:  chanA  chanB  chanC  tick  fetch  scan     apply    bg1
;   pass 1:  chanA  chanB  chanC  tick  fetch  tempo_a  tempo_b  bg2
;   pass 2:  chanA  chanB  chanC  tick  fetch  scan     apply    bg3
;   pass 3:  chanA  chanB  chanC  tick  fetch  idle     bg4      ctl
;
; Previews use slot_record_capture in place of bg1 and bg3. Recording
; takes two such groups of four passes. See record_slot_patches.
;
; Slots 0-4 take 106 T (173 T between samples), slots 5-7 105 T (172 T),
; except pass 1: 103/105/107. The comment on each task gives its T-states;
; tools/tests/test_engine.py checks every interval in the simulator, and
; test_engine_paths.py times every path of every task on its own.
;
; Threading. Each task is written once, as a routine that does MIX and then
; the task, and every path through it ends in RET (see NEXT_SLOT). While the
; loop runs, SP points into slot_table, the 32 or 64 routine addresses in slot
; order, so each RET goes on to the next slot; ctl, the last, points SP back
; at the start. So a new task costs one routine and its table entries, not a
; copy per pass. The price: the stack can't be used inside the loop, and an
; NMI while sound plays overwrites a table entry, so eng_start puts the
; table back each time (see ENGINE.md).
;
; Registers while the loop runs:
;   BC', DE', HL'  sample pointers for channels A, B, C
;   BC             $00DF, the DAC port (OUT (C),A, see platform/spectrum.asm)
;   D              trigger requests: a division byte the channel tasks act on
;   E              the next division byte (peeked at IX)
;   IY             passes left before the next division
;   IX             pattern read pointer
;   SP             -> the next slot's entry in slot_table
;   HL, A, AF'     scratch (HL and AF' carry a key from scan to apply)
;
; Channel A only ever plays voice 1, and voice 1's samples are kept in RAM
; with the sign bit flipped (XOR $80, see kit_flip_voice1). That folds the
; DAC's +$80 offset into the data and saves an ADD in every sample. Channel
; A's silence is therefore $80s.
;
; A channel's pointer reaches the end of its voice exactly at a channel-task
; slot, because voices are whole pages and the task runs every 8 samples. A
; silent channel reads 8 bytes of silence, and its task points it back at
; their start every pass, so silence takes 8 bytes, not a page.
; =============================================================================

; ---- PAD n: exactly n T-states of nothing (may change A and F) -------------
; Every n works except 1, 2, 3, 5 and 6.
        MACRO PAD n
_pad_remainder = (n) % 4
          IF (n) == 0
          ELSEIF (n) < 0
            DISPLAY "PAD: path too long by ", /D, -(n)
            ERROR "PAD: path too long"
          ELSEIF _pad_remainder == 0
            DUP (n) / 4
              nop
            EDUP
          ELSEIF _pad_remainder == 3
            cp 0                        ; 7
            DUP ((n) - 7) / 4
              nop
            EDUP
          ELSEIF _pad_remainder == 1 && (n) >= 9
            ld a,i                      ; 9
            DUP ((n) - 9) / 4
              nop
            EDUP
          ELSEIF _pad_remainder == 2 && (n) >= 10
            jp $+3                      ; 10
            DUP ((n) - 10) / 4
              nop
            EDUP
          ELSE
            DISPLAY "PAD: cannot make ", /D, n, " T"
            ERROR "PAD: unsupported length"
          ENDIF
        ENDM

; ---- MIX: one sample out (67 T) ---------------------------------------------
        MACRO MIX
        exx                             ; 4
        ld a,(bc)                       ; 7   channel A (pre-biased)
        add a,(hl)                      ; 7   channel C
        ex de,hl                        ; 4
        add a,(hl)                      ; 7   channel B
        inc hl                          ; 6
        ex de,hl                        ; 4
        inc bc                          ; 6
        inc hl                          ; 6
        exx                             ; 4
        out (c),a                       ; 12  = 67
        ENDM

; ---- NEXT_SLOT n: n T-states of padding, then on to the next slot ----------
; Every task path ends here. The jump is a RET (10 T): SP walks slot_table,
; so the RET takes the address of the next slot's routine. n + 10 T in all.
; Use one jump (10 T) for pads that fit the shared endings in tables.asm.
; The NOPs before each ending give the other lengths modulo 4. Shorter
; pads and anything outside those runs use PAD directly. May change AF.
        MACRO NEXT_SLOT n
        ASSERT (n) == 0 || (n) == 4 || (n) >= 7
          IF (n) % 4 == 2 && (n) >= 10 && (n) <= 70
            jp pad_return - ((n) - 10) / 4
          ELSEIF (n) % 4 == 1 && (n) >= 17 && (n) <= 65
            jp pad_seven - ((n) - 17) / 4
          ELSEIF (n) % 4 == 3 && (n) >= 19 && (n) <= 55
            jp pad_nine - ((n) - 19) / 4
          ELSEIF (n) % 4 == 3 && (n) >= 59 && (n) <= 79
            PAD 9
            jp pad_return - ((n) - 19) / 4
          ELSEIF (n) % 4 == 0 && (n) >= 20 && (n) <= 68
            jp pad_ten - ((n) - 20) / 4
          ELSE
            PAD n
            ret
          ENDIF
        ENDM

; ---- channel slots (106 T): start a voice if D asks for one on this
; channel, else switch to silence when the voice has finished.
        MACRO T_CHAN mask, rhi, rlo, endvar, silpg, sillo
        ld a,d                          ; 4
        and mask                        ; 7
        jr nz,.trig                     ; 7/12
        ld a,(endvar)                   ; 13
        exx                             ; 4
        cp rhi                          ; 4
        jr z,.end                       ; 7/12
        exx                             ; 4   = 50: still playing
        NEXT_SLOT 106 - 10 - 50
.trig:                                  ; 23
        ld l,a                          ; 4
        ld h,TRIG_HI                    ; 7
        ld a,(hl)                       ; 7   page after the voice
        ld (endvar),a                   ; 13
          IF mask == $01
        dec l                           ; 4   its first page: below for A
          ELSE
        inc l                           ; 4   above for B and C
          ENDIF
        ld a,(hl)                       ; 7
        exx                             ; 4
        ld rhi,a                        ; 4
        ld rlo,0                        ; 7
        exx                             ; 4   = 84
        NEXT_SLOT 106 - 10 - 84
.end:                                   ; 51
        ld rhi,silpg                    ; 7
        ld rlo,sillo                    ; 7
        exx                             ; 4
        ld a,silpg                      ; 7
        ld (endvar),a                   ; 13  = 89
        NEXT_SLOT 106 - 10 - 89
        ENDM

IDLE_N          equ 160                 ; superframes: 160 x 4 x 1381 T = 0.25 s
BG_LIST_ENDED   equ $FF                 ; eng_bg: the song list ran out

; =============================================================================
; The loop: one routine per task, each MIX then the task, ending in RET.
; While the loop runs SP points into slot_table, so each RET goes to the
; next slot. ctl, the last slot, points SP back at the start.
; =============================================================================

; Two recording tasks fill the page before the aligned slot table. Tasks
; may go anywhere above $8000; the patch lists are in setup.asm.
slot_record_erase_aim:
        MIX
        ld hl,(last_drum_action_address) ; 16
        ld a,(hl)                       ; 7
        cpl                             ; 4
        ld (record_erase_channel_mask),a ; 13
        res 5,l                         ; 8
        ld a,(hl)                       ; 7
        ld (record_erase_or_value),a    ; 13  = 68
        NEXT_SLOT 105 - 10 - 68

; Recording needs the tempo pair only once every eight passes: the second
; pair's slots rest here, and in the next one keep the erase task's address.
; (The border is red all through recording: record_prepare sets it.)
slot_record_commit:
        MIX
        ld a,(KT_ROW4)                  ; 13
        cpl                             ; 4
        and $FF                         ; 7
record_zero_previous equ $ - 1
        and 1                           ; 7
        ld hl,eng_exit                  ; 10
        or (hl)                         ; 7 preserve K
        ld (hl),a                       ; 7
        ld a,(KT_ROW4)                  ; 13
        ld (record_zero_previous),a     ; 13 = 81
        NEXT_SLOT 12

; Keep all 64 entries on one page so the patch list needs only low bytes.
        ALIGN 256
slot_table:
        SLOT_ORDER
        dw slot_control
slot_table_second_half:
SLOT_TABLE_SIZE equ slot_table_second_half - slot_table
        ASSERT SLOT_TABLE_SIZE == 64
        ds SLOT_TABLE_SIZE             ; the other four passes when recording
slot_table_end:
        ASSERT slot_table == ENGINE_BASE + $200 ; the tasks above still fit

; Outside a take the second half is free: the tape routines (io/*.asm) keep
; their header and working bytes there. Nothing plays during a tape
; operation, and none of them is needed after it, except tape_header's
; group byte, which the load and save page reads straight after a voice
; load fails (load_save_status_print).
tape_header             equ slot_table_second_half      ; a kit or voice header (KIT_HDR_LEN bytes)
        ASSERT tape_header + KIT_HDR_LEN <= slot_table_end

sf_loop:
slot_channel_a:
        MIX
        T_CHAN $01, b, c, eng_endA, SILENCE_A_PG, SILENCE_A_LO
slot_channel_b:
        MIX
        T_CHAN $0E, d, e, eng_endB, SILENCE_BC_PG, SILENCE_BC_LO
slot_channel_c:
        MIX
        T_CHAN $70, h, l, eng_endC, SILENCE_BC_PG, SILENCE_BC_LO

; ---- tick (106 T): count passes; at a division boundary hand the next
; division to the channel tasks (D) and step past it.
;
; SYNCRO's pulse out: every pass that doesn't fire a division writes port
; $FE, with MIC high when the next pass fires one and low otherwise. So MIC
; is high from the tick of the pass before a division to the tick of the
; pass after it: 2 passes, 2,762 T. The AND's operand (tick_mic_mask) is
; MIC_BIT when playing and 0 in a preview or recording, so neither sends a
; pulse. A held key can keep a preview going past its 65,536-pass division
; (25.86 s): that division still fires, replaying preview_pat. The OR's
; operand is the border's colour
; (tick_border_colour: 0, black, except red all through realtime record),
; in the place of a pad, so the border costs nothing. The fire path writes
; no port (it has 4 T spare). While SYNCRO follows a clock, slot_tick_follow
; takes this task's place and nothing is sent.
MIC_BIT         equ $08                 ; port $FE bit 3
EAR_BIT         equ $40                 ; port $FE bit 6, as read
BORDER_RED      equ 2
        MACRO TASK_TICK
        dec iy                          ; 10
        ld a,iyh                        ; 8
        or iyl                          ; 8
        jr z,.fire                      ; 7/12
        ld d,0                          ; 7   = 40: nothing new this pass
        ld a,iyl                        ; 8
        dec a                           ; 4
        or iyh                          ; 8   Z: IY = 1, a division fires next pass
        sub 1                           ; 7   carry only then
        sbc a,a                         ; 4   $FF then, else 0
        and MIC_BIT                     ; 7   beeper off; the operand is
tick_mic_mask   equ $ - 1               ; tick_mic_mask (0 in a preview)
        or 0                            ; 7   the operand is tick_border_colour
tick_border_colour equ $ - 1
        out (PORT_ULA),a                ; 11  = 96
        NEXT_SLOT 106 - 10 - 96
.fire:                                  ; 38
        ld iy,0                         ; 14  the operand is eng_passes
eng_passes      equ $ - 2               ; passes per division as played (stored + 1)
        ld d,e                          ; 4
        inc ix                          ; 10
        ld a,(KT_ROW6)                  ; 13  tempo keys, read once per division
        ld (eng_tdir),a                 ; 13  = 92
        NEXT_SLOT 106 - 10 - 92
        ENDM
slot_tick:
        MIX
        TASK_TICK

; ---- tick while SYNCRO follows a clock on EAR (106 T): takes slot_tick's
; place in slot_table (eng_start, slot_table_replace). A division fires on
; each rising edge of EAR, read once a pass, unless the lockout is still
; counting. IYH = EAR_BIT if EAR was low on the last pass, else 0; IYL =
; passes of lockout left. A lockout of L passes leaves at least L + 1
; passes between followed divisions. An edge inside the lockout is lost
; (IYH already has the new level). It mustn't shorten the lockout. Sends
; no pulse; the tempo keys do nothing (eng_tdir isn't latched).
FOLLOW_LOCKOUT_PASSES_PLAYING equ 6    ; 7 passes: a 128K master at 8 passes, on a 48K
FOLLOW_LOCKOUT_PASSES_TRACKED equ 7    ; 8 passes: one division a superframe
        MACRO TASK_TICK_FOLLOW
        xor a                           ; 4   port high byte 0: ULA contention only
        in a,(PORT_ULA)                 ; 11
        cpl                             ; 4
        and EAR_BIT                     ; 7   A = EAR_BIT: EAR low now
        cp iyh                          ; 8   carry: low before, high now
        ld iyh,a                        ; 8   = 42
        ld a,iyl                        ; 8
        dec a                           ; 4   preserves carry; negative only from 0
        jp p,.locked                    ; 10
        jr nc,.no_edge                  ; 7/12
.fire:                                  ; 71
        ld d,e                          ; 4
        inc ix                          ; 10
        ld iyl,0                        ; 11  = 96  the operand is follow_lockout_passes
follow_lockout_passes equ $ - 1
        NEXT_SLOT 106 - 10 - 96
.locked:                                ; 64
        ld iyl,a                        ; 8
        ld d,0                          ; 7   = 79
        NEXT_SLOT 106 - 10 - 79
.no_edge:                               ; 76
        ld d,0                          ; 7   = 83
        NEXT_SLOT 106 - 10 - 83
        ENDM
slot_tick_follow:
        MIX
        TASK_TICK_FOLLOW

; ---- fetch (106 T): keep E = the division at IX. At a terminator jump to
; the next pattern (worked out in advance by bg1-bg4) and ask for the one
; after it. Patterns are never empty, so the byte peeked there is a division.
        MACRO TASK_FETCH
        ld a,(ix+0)                     ; 19
        or a                            ; 4
        jp m,.term                      ; 10
        ld e,a                          ; 4   = 37
        NEXT_SLOT 106 - 10 - 37
.term:                                  ; 33
        ld ix,(eng_nextpat)             ; 20
        ld a,(ix+0)                     ; 19
        ld e,a                          ; 4
        ld a,1                          ; 7
        ld (eng_bg),a                   ; 13  = 96
        NEXT_SLOT 106 - 10 - 96
        ENDM
slot_fetch:
        MIX
        TASK_FETCH

; ---- scan (105 T): read the next keyboard half-row; leaves HL -> its state
; byte and A' = keys newly pressed (bits set).
        MACRO TASK_KEY_SCAN
        ld hl,KT_COUNTER                ; 10
        ld a,(hl)                       ; 7
        rlca                            ; 4   next row
        ld (hl),a                       ; 7
        ld l,a                          ; 4
        in a,(PORT_ULA)                 ; 11  A = row (high byte of the port)
        or $E0                          ; 7   r = now, active low
        ex af,af'                       ; 4
        ld a,(hl)                       ; 7   p = before
        cpl                             ; 4
        ex af,af'                       ; 4
        ld (hl),a                       ; 7   store r
        ex af,af'                       ; 4
        or (hl)                         ; 7   ~p | r
        cpl                             ; 4   = p & ~r: down now, up before
        ex af,af'                       ; 4   = 95
        NEXT_SLOT 105 - 10 - 95
        ENDM
slot_key_scan:
        MIX
        TASK_KEY_SCAN

; ---- apply (105 T): must follow scan. Applies the action of that row's
; newly pressed keys to D (see act_and in tables.asm).
        MACRO TASK_KEY_APPLY
        ld a,l                          ; 4
        xor ROW_BASE_XOR                ; 7
        ld l,a                          ; 4   -> the row's action base
        ex af,af'                       ; 4   A = newly pressed bits
        or (hl)                         ; 7
        ld l,a                          ; 4
        ld h,ACTION_PAGE_HI             ; 7
        ld a,d                          ; 4
        and (hl)                        ; 7   AND mask
        res 5,l                         ; 8   OR value, 32 bytes below
        or (hl)                         ; 7
        ld d,a                          ; 4   = 67
        ld a,(record_waiting_or_value)  ; 13  Z in F' tells capture to start a timer
        or a                            ; 4   HL still points at the action's OR byte
        ex af,af'                       ; 4   = 88
        NEXT_SLOT 105 - 10 - 88
        ENDM
slot_key_apply:
        MIX
        TASK_KEY_APPLY

; ---- bg1..bg4: work out the pattern after the one that just started ------
; eng_bg: 0 idle, 1 asked (by fetch), 2 read list entry, 3 entry read,
; BG_LIST_ENDED: restart it. The steps run in passes 0, 1, 2, 3 in turn.

; bg1 (105 T): repeat the pattern while it has loops left
        MACRO TASK_BACKGROUND_1
        ld a,(eng_bg)                   ; 13
        dec a                           ; 4
        jr nz,.other                    ; 7/12
        ld hl,eng_reps                  ; 10
        ld a,(hl)                       ; 7
        or a                            ; 4
        jr z,.need                      ; 7/12
        dec (hl)                        ; 11  same pattern again
        inc l                           ; 4   eng_bg
        ld (hl),0                       ; 10  = 77
        NEXT_SLOT 105 - 10 - 77
.need:                                  ; 57
        inc l                           ; 4
        ld (hl),2                       ; 10  = 71: read the next entry
        NEXT_SLOT 105 - 10 - 71
.other:                                 ; 29
        cp BG_LIST_ENDED - 1            ; 7
        jr nz,.idle                     ; 7/12
        ld hl,(eng_restart)             ; 16
        ld (eng_lpp),hl                 ; 16
        ld a,2                          ; 7
        ld (eng_bg),a                   ; 13  = 95
        NEXT_SLOT 105 - 10 - 95
.idle:                                  ; 48
        NEXT_SLOT 105 - 10 - 48
        ENDM
slot_background_1:
        MIX
        TASK_BACKGROUND_1

; bg2 (107 T): read the loop count of the next list entry
        MACRO TASK_BACKGROUND_2
        ld a,(eng_bg)                   ; 13
        cp 2                            ; 7
        jr nz,.skip                     ; 7/12
        ld hl,(eng_lpp)                 ; 16  -> entry + 1
        dec hl                          ; 6
        ld a,(hl)                       ; 7
        sub 1                           ; 7   loops - 1; carry: 0 = end of the list
        jr c,.end                       ; 7/12
        ld l,a                          ; 4
        ld h,3                          ; 7
        ld (eng_reps),hl                ; 16  reps = loops - 1, eng_bg = 3
        NEXT_SLOT 107 - 10 - 97
.end:                                   ; 75
        ld (eng_bg),a                   ; 13  A = $FF = BG_LIST_ENDED
        NEXT_SLOT 107 - 10 - 88
.skip:                                  ; 32
        NEXT_SLOT 107 - 10 - 32
        ASSERT BG_LIST_ENDED == $FF
        ENDM
slot_background_2:
        MIX
        TASK_BACKGROUND_2

; bg3 (105 T): the entry's pattern becomes the next pattern
        MACRO TASK_BACKGROUND_3
        ld a,(eng_bg)                   ; 13
        cp 3                            ; 7
        jr z,.go                        ; 7/12
        NEXT_SLOT 105 - 10 - 27
.go:                                    ; 32
        ld hl,(eng_lpp)                 ; 16
        ld a,(hl)                       ; 7
        inc hl                          ; 6
        ld h,(hl)                       ; 7
        ld l,a                          ; 4
        ld (eng_nextpat),hl             ; 16  = 88
        NEXT_SLOT 105 - 10 - 88
        ENDM
slot_background_3:
        MIX
        TASK_BACKGROUND_3

; bg4 (105 T): step to the following entry; done
        MACRO TASK_BACKGROUND_4
        ld a,(eng_bg)                   ; 13
        sub 3                           ; 7   A = 0 when it goes
        jr z,.go                        ; 7/12
        NEXT_SLOT 105 - 10 - 27
.go:                                    ; 32
        ld hl,(eng_lpp)                 ; 16
        inc hl                          ; 6
        inc hl                          ; 6
        inc hl                          ; 6
        ld (eng_lpp),hl                 ; 16
        ld (eng_bg),a                   ; 13  = 95: idle
        NEXT_SLOT 105 - 10 - 95
        ENDM
slot_background_4:
        MIX
        TASK_BACKGROUND_4

; ---- tempo_a (103 T) + tempo_b (105 T): once per division, L held = one
; pass slower (eng_passes up to $900), ENTER held = one pass faster (down to
; 8). The original's limits are stored values of 7 and $900.
; tempo_a leaves the new value in HL for tempo_b.
        MACRO TASK_TEMPO_READ
        ld hl,(eng_passes)              ; 16
        ld a,(eng_tdir)                 ; 13
        rra                             ; 4   carry = ENTER up
        jr nc,.faster                   ; 7/12
        rra                             ; 4   carry = L up
        jr c,.none                      ; 7/12
        ld a,h                          ; 4
        cp 9                            ; 7
        jr nc,.max                      ; 7/12
        inc hl                          ; 6   = 75
        NEXT_SLOT 103 - 10 - 75
.max:                                   ; 74
        NEXT_SLOT 103 - 10 - 74
.none:                                  ; 56
        NEXT_SLOT 103 - 10 - 56
.min:                                   ; 79
        NEXT_SLOT 103 - 10 - 79
.faster:                                ; 45
        ld a,l                          ; 4
        sub 9                           ; 7
        ld a,h                          ; 4
        sbc a,0                         ; 7
        jr c,.min                       ; 7/12   passes <= 8
        dec hl                          ; 6   = 80
        NEXT_SLOT 103 - 10 - 80
        ENDM
slot_tempo_read:
        MIX
        TASK_TEMPO_READ

        MACRO TASK_TEMPO_WRITE
        ld (eng_passes),hl              ; 16
        ld a,$FF                        ; 7
        ld (eng_tdir),a                 ; 13  = 36: no tempo key until the next division
        ld hl,record_events             ; 10  prepare the flags for record_track
        ld a,(hl)                       ; 7
        add a,a                         ; 4   C: division, NZ: terminator
        ex af,af'                       ; 4   = 61
        NEXT_SLOT 105 - 10 - 61
        ENDM
slot_tempo_write:
        MIX
        TASK_TEMPO_WRITE

; ---- idle (105 T): in preview mode, stop once no key has been down for
; IDLE_N superframes (longer than the longest voice). It reads all eight
; half-rows at once (port high byte 0), live: the scan's state bytes can't
; serve, as this slot would only ever see the rows scanned in pass 2, never
; those of pass 0 (keys 6-8 among them). The IN waits under contention, as
; the scan's does.
        MACRO TASK_IDLE
        xor a                           ; 4   every half-row
        in a,(PORT_ULA)                 ; 11
        or $E0                          ; 7   EAR and the unused bits high
        inc a                           ; 4   0: no key down
        jr nz,.held                     ; 7/12
        ld hl,eng_idle                  ; 10
        dec (hl)                        ; 11
        jr z,.timeout                   ; 7/12
        NEXT_SLOT 105 - 10 - 61
.held:                                  ; 38
        ld a,IDLE_N                     ; 7
        ld (eng_idle),a                 ; 13  = 58
        NEXT_SLOT 105 - 10 - 58
.timeout:                               ; 66
        ld a,0                          ; 7   the operand is eng_mode: only
eng_mode        equ $ - 1               ; preview mode (1) stops here
        ld (eng_exit),a                 ; 13  = 86
        ASSERT (105 - 11 - 86) % 4 == 0 ; PAD as NOPs: Z must survive
        PAD 105 - 11 - 86
        ret z                           ; 11  = 105 (Z still set by dec (hl))
        ENDM
slot_idle:
        MIX
        TASK_IDLE

; ---- Realtime recording ----------------------------------------------------
; IX always points at the NEXT division. Remember a tick until pass 1,
; including when IX wraps. Bit 7 of E travels through the tick into D
; (all three channel masks ignore it). At most one tick can be pending.
RECORD_MINIMUM_STORED_PASSES equ 7
RECORD_EVENT_DIVISION   equ $80
RECORD_EVENT_TERMINATOR equ 1

        MACRO TASK_FETCH_RECORD
        ld a,(ix+0)                     ; 19
        or a                            ; 4
        jp m,.terminator                ; 10
        or RECORD_EVENT_DIVISION        ; 7
        ld e,a                          ; 4
        ld a,d                          ; 4
        and RECORD_EVENT_DIVISION       ; 7
        ld hl,record_events             ; 10
        or (hl)                         ; 7
        ld (hl),a                       ; 7   = 79
        NEXT_SLOT 106 - 10 - 79
.terminator:                            ; 33  last division fired this pass
        ld ix,0                         ; 14
record_pattern_start_address equ $ - 2
        ld a,(0)                        ; 13
record_first_division_address equ $ - 2
        ld e,a                          ; 4
        set 7,e                         ; 8
        ld a,RECORD_EVENT_DIVISION | RECORD_EVENT_TERMINATOR ; 7
        ld (record_events),a            ; 13  = 92
        NEXT_SLOT 106 - 10 - 92
        ENDM
slot_fetch_record:
        MIX
        TASK_FETCH_RECORD

; Capture the key action at HL, including the no-op. Only the first
; pending press starts the race between elapsed time and the next step.
; The two drum rows are scanned just two passes apart, so each capture
; has its own accept before the other row can overwrite it.
        MACRO TASK_RECORD_CAPTURE
        set 5,l                         ; 8   address of the AND mask
        ld (record_incoming_address),hl ; 16
        ld a,(hl)                       ; 7
        inc a                           ; 4   $FF: no drum
        jr z,.none                      ; 7/12
        ld (last_drum_action_address),hl ; 16  for erase or preview selection
        ex af,af'                       ; 4   Z from key_apply: nothing waiting
        jr nz,.merge                    ; 7/12
        ld hl,0                         ; 10
record_superframes_into_step equ $ - 2
        ld (record_waiting_countdown),hl ; 16 = 95
        NEXT_SLOT 105 - 10 - 95
.none:                                  ; 47
        NEXT_SLOT 105 - 10 - 47
.merge:                                 ; 74
        NEXT_SLOT 105 - 10 - 74
        ENDM
slot_record_capture:
        MIX
        TASK_RECORD_CAPTURE

; Compose the waiting action with this one. Applying the incoming mask to
; BOTH bytes makes the later drum win within its channel.
slot_record_accept:
        MIX
        ld hl,0                         ; 10
record_incoming_address equ $ - 2
        ld a,(record_waiting_and_mask)   ; 13
        and (hl)                        ; 7
        ld (record_waiting_and_mask),a   ; 13
        ld a,(record_waiting_or_value)  ; 13
        and (hl)                        ; 7
        res 5,l                         ; 8
        or (hl)                         ; 7
        ld (record_waiting_or_value),a  ; 13  = 91
        NEXT_SLOT 105 - 10 - 91

; After tempo_write, HL -> record_events and F' describes it. Count down
; the divisions to the next step. Keep the address ONE PAST its start.
; On the last division IX has already wrapped, so use the terminator's
; address if that division starts a step (including every step at s = 1).
        MACRO TASK_RECORD_TRACK
        ld (hl),b                       ; 7   B = 0 throughout the loop
        inc l                           ; 4   record_step_position
        ex af,af'                       ; 4   get Z back after INC
        jr nc,.idle                     ; 7/12
        jr nz,.last                     ; 7/12
        dec (hl)                        ; 11
        jp nz,.inside                   ; 10
        ld (hl),1                       ; 10
record_step_divisions equ $ - 1
        ld (record_step_next_division_address),ix ; 20
        inc hl                          ; 6   record_step_start_state
        inc (hl)                        ; 11  = 97
        NEXT_SLOT 107 - 10 - 97
.last:                                  ; 34
        ld a,(hl)                       ; 7
        dec a                           ; 4
        jr nz,.partial                  ; 7/12
        inc l                           ; 4   position stays at 1 for the next loop
        inc (hl)                        ; 11
        ld hl,0                         ; 10
record_pattern_end_address equ $ - 2
        ld (record_step_next_division_address),hl ; 16 = 93
        NEXT_SLOT 107 - 10 - 93
.partial:                               ; 57
        ld (hl),1                       ; 10  = 67
        NEXT_SLOT 107 - 10 - 67
.inside:                                ; 50
        NEXT_SLOT 107 - 10 - 50
.idle:                                  ; 27
        NEXT_SLOT 107 - 10 - 27
        ENDM
slot_record_track:
        MIX
        TASK_RECORD_TRACK

; Count in groups of eight passes. A step boundary wins even on a tie:
; pass zero to resolve, and start counting the first interval of the step.
        MACRO TASK_RECORD_TIMER
        ld hl,record_step_start_state   ; 10
        ld a,(hl)                       ; 7
        ld (hl),0                       ; 10
        or a                            ; 4
        jp nz,.start                    ; 10
        ld hl,(record_superframes_into_step) ; 16
        inc hl                          ; 6
        ld (record_superframes_into_step),hl ; 16
        ld hl,(record_waiting_countdown) ; 16 = 95
        NEXT_SLOT 105 - 10 - 95
.start:                                 ; 41
        cp RECORD_BEFORE_FIRST_STEP     ; 7
        jr z,.before_first_division     ; 7/12
        ld hl,1                         ; 10
        ld (record_superframes_into_step),hl ; 16
        dec hl                          ; 6   = 87
        NEXT_SLOT 105 - 10 - 87
.before_first_division:                  ; 60  preview now, commit after the first division
        ld (hl),a                       ; 7
        ld hl,1                         ; 10  = 77
        NEXT_SLOT 105 - 10 - 77
        ENDM
slot_record_timer:
        MIX
        TASK_RECORD_TIMER

; HL from timer. If time is up, pass the OR value to write and signal
; whether there is a hit in F'.
        MACRO TASK_RECORD_RESOLVE
        ld a,h                          ; 4
        or l                            ; 4
        jr nz,.count                    ; 7/12
        ld a,(record_waiting_or_value)  ; 13
        ld (record_write_or_value),a    ; 13
        or a                            ; 4
        ex af,af'                       ; 4   = 49
        NEXT_SLOT 105 - 10 - 49
.count:                                 ; 20
        dec hl                          ; 6
        ld (record_waiting_countdown),hl ; 16
        xor a                           ; 4
        ex af,af'                       ; 4   = 50
        NEXT_SLOT 105 - 10 - 50
        ENDM
slot_record_resolve:
        MIX
        TASK_RECORD_RESOLVE

        MACRO TASK_RECORD_WRITE
        ex af,af'                       ; 4
        jr z,.idle                      ; 7/12
        ld hl,0                         ; 10
record_step_next_division_address equ $ - 2
        dec hl                          ; 6
        ld a,(record_waiting_and_mask)  ; 13
        and (hl)                        ; 7
        or 0                            ; 7
record_write_or_value equ $ - 1
        ld (hl),a                       ; 7
        ld hl,$FF00                     ; 10  no pending action
        ld (record_waiting_or_value),hl ; 16  = 87
        NEXT_SLOT 105 - 10 - 87
.idle:                                  ; 16
        NEXT_SLOT 105 - 10 - 16
        ENDM
slot_record_write:
        MIX
        TASK_RECORD_WRITE

; Pass 6 scans row 3 (1-5) or row 7 (no drums). After accept, HL points
; to its OR value. For a chord on row 3, keep just the lowest set bit for
; erase. Row 4 (6-8, all channel C) already has a single drum in its
; action, even when 9 or 0 went down in the same scan.
        MACRO TASK_RECORD_CHOOSE_DRUM
        ld a,(hl)                       ; 7
        or a                            ; 4
        ld a,l                          ; 4
        jr z,.none                      ; 7/12
        dec a                           ; 4
        and l                           ; 4
        and $1F                         ; 7
        xor l                           ; 4
        or $20                          ; 7   AND mask
        ld (last_drum_action_address),a ; 13 = 61
        NEXT_SLOT 105 - 10 - 61
.none:                                  ; 27
        NEXT_SLOT 105 - 10 - 27
        ENDM
slot_record_choose_drum:
        MIX
        TASK_RECORD_CHOOSE_DRUM

; Each drum's row (ui/grid.asm, grid_voice_rows) as the screen address of
; its first pixel line at column 0. painter_select rotates the drum's bit.
painter_cells:
        dw $4080, $40C0, $40E0, $4800   ; drums 1-4: rows 4, 6, 7, 8
        dw $4840, $4860, $4880, $48A0   ; drums 5-8: rows 10, 11, 12, 13
painter_cells_end:
        ASSERT high painter_cells == high (painter_cells_end - 1)

        MACRO TASK_RECORD_ERASE
        ld a,(record_step_start_state)  ; 13  bit 1 blocks erase before division 0
        ASSERT RECORD_BEFORE_FIRST_STEP == 2
        ld hl,KT_ROW4                   ; 10
        or (hl)                         ; 7
        bit 1,a                         ; 8   9 down?
        jr nz,.up                       ; 7/12
        ld hl,0                         ; 10
record_erase_address equ $ - 2
        ld a,(hl)                       ; 7
        and 0                           ; 7   just this channel
record_erase_channel_mask equ $ - 1
        cp 0                            ; 7
record_erase_or_value equ $ - 1
        jr nz,.absent                   ; 7/12
        xor (hl)                        ; 7
        ld (hl),a                       ; 7   = 97
        NEXT_SLOT 107 - 10 - 97
.absent:                                ; 88
        NEXT_SLOT 107 - 10 - 88
.up:                                    ; 50
        NEXT_SLOT 107 - 10 - 50
        ENDM
slot_record_erase:
        MIX
        TASK_RECORD_ERASE

; ---- ctl (105 T, ends the superframe) ---------------------------------------
        MACRO TASK_CONTROL
        ld a,(eng_exit)                 ; 13
        or a                            ; 4
        jp nz,engine_exit               ; 10
        ld a,ixh                        ; 8
        cp EXIT_HI                      ; 7
        jp z,engine_exit                ; 10  song finished
        ld a,(KT_ROW1)                  ; 13  keyboard half-row
control_stop_row_address equ $ - 2
        and 1 << PLAY_STOP_KEY_BIT      ; 7   D, or SPACE for previews
control_stop_key_mask equ $ - 1
        jr z,engine_exit                ; 7/12  continue = 79
        inc hl                          ; 6   (padding: HL is free here)
        ld sp,slot_table                ; 10
        ret                             ; 10  = 105
        ENDM
slot_control:
        MIX
        TASK_CONTROL

sf_end:

; Play stops only here, at a superframe's end: engine_exit_saving (below
; $8000: no sample is due any more) keeps what a resume needs.
engine_exit:
        jp engine_exit_saving
; Pass 0 scans 6-8 or a row without drums. Save its OR address even on a
; no-op: pass 6 can replace it with the lowest drum of a row 3 chord.
slot_live_capture_clock:
        MIX
        ld (last_drum_action_address),hl ; 16
        ld a,(record_step_start_state)  ; 13
        cp RECORD_BEFORE_FIRST_STEP     ; 7
live_elapsed_step equ $ - 1
        jp live_elapsed_update          ; 10 = 46
        ds 26 - ($ - slot_live_capture_clock), 0

; Active-low keyboard levels. Keep a press latched through release until
; the editor consumes it. Repeated polls of the same level add no edges.
        MACRO LIVE_KEY_POLL row, prior_address, pending_address
        MIX
        IF row == $DF
        ld a,(eng_idle)                 ; 13 last command levels
        ld (live_exit_previous),a       ; 13
        ELSE
        ld (eng_exit),hl                ; 16 L = edge, H = levels
        ASSERT eng_idle == eng_exit + 1
        ENDIF
        ld a,$FF                        ; 7
prior_address equ $ - 1
        ld l,a                          ; 4
        ld a,(KT + row)                 ; 13
        ld (prior_address),a            ; 13
        cpl                             ; 4
        and l                           ; 4
        ld hl,pending_address           ; 10
        or (hl)                         ; 7
        ld (hl),a                       ; 7 = 69
        IF row == $DF
        NEXT_SLOT 95 - 69 - 26
        ELSE
        NEXT_SLOT 95 - 69 - 16
        ENDIF
        ENDM
slot_live_key_poll_yuiop:
        LIVE_KEY_POLL $DF, live_previous_yuiop, live_key_latch_yuiop
slot_live_key_poll_qwert:
        LIVE_KEY_POLL $FB, live_previous_qwert, live_key_latch_qwert

; The play head's slot (its phases follow the painter).
slot_live_attributes:
        MIX
head_dispatch:
        jp head_watch
head_phase equ head_dispatch + 1

; The scans in passes 2 and 4 never trigger a drum. Reuse their apply
; slots to fold the command levels (slot_live_watch_letters is after the
; toggle). Ignore shifts alone and tempo keys.
slot_live_watch_controls:
        MIX
live_watch_controls:
        ld a,(KT+$FE)                   ; 13
        and 1                           ; 7
        add a,a                         ; 4 ignore 9 unless CS is down
        ld hl,KT_ROW4                   ; 10
        or (hl)                         ; 7 0 or CS+9
        ld l,$DF                        ; 7 O P
        and (hl)                        ; 7
        or $FC                          ; 7
        and $FF                         ; 7
live_letter_levels equ $ - 1
        ld h,a                          ; 4
        cpl                             ; 4
        and $FF                         ; 7 new command bits
live_exit_previous equ $ - 1
        ld l,a                          ; 4 = 88
        NEXT_SLOT 7

; One phase per superframe. All phase budgets exclude MIX, JP and RET.
slot_live_toggle:
        MIX
live_dispatch:
        jp live_pick
live_phase equ live_dispatch + 1

        MACRO LIVE_NEXT target, cycles
        ld hl,target                    ; 10
        ld (live_phase),hl              ; 16
        NEXT_SLOT 85 - 26 - (cycles)
        ENDM

live_pick:
        ld a,(live_paint_request)       ; 13
        or a                            ; 4
        jr nz,live_busy                 ; 7/12
        ld a,(live_key_latch_qwert)     ; 13
        or a                            ; 4
        jr z,live_right                 ; 7/12 = 48/53
        LIVE_NEXT live_take, 48
live_busy:
        NEXT_SLOT 56
live_right:
        ld a,low live_take_right        ; 7
        ld (live_phase),a               ; 13
        ASSERT high live_pick == high live_take_right
        NEXT_SLOT 12

; Consume the lowest set key in a single slot. IUY occupy the last
; three records in matrix order. O and P are handled by the watch.
live_take_right:
        ld hl,live_key_latch_yuiop      ; 10
        ld a,(hl)                       ; 7
        and $1C                         ; 7
        jr z,live_idle                  ; 7/12
        ld (hl),a                       ; 7
        ld a,low (live_step_table+15)   ; 7
        ld (live_step_operand),a        ; 13 = 58
        ld a,low live_consume_right     ; 7
        ld (live_phase),a               ; 13
        ASSERT high live_take_right == high live_consume_right
        NEXT_SLOT 7
live_idle:
        LIVE_NEXT live_pick, 36
live_consume_right:
        ld hl,live_key_latch_yuiop      ; 10
        jp live_consume                 ; 10
live_take:
        ld hl,live_key_latch_qwert      ; 10
        PAD 10
live_consume:
        ld a,(hl)                       ; 7
        ld (live_scan_bits),a           ; 13
        dec a                           ; 4
        and (hl)                        ; 7
        ld (hl),a                       ; 7 = 58
        ld a,low live_scan              ; 7
        ld (live_phase),a               ; 13
        ASSERT high live_consume == high live_scan
        ASSERT high live_pick == high live_scan && high live_take == high live_scan
        ASSERT high live_consume_right == high live_scan ; it jumps into live_consume
        NEXT_SLOT 7

live_scan:
        ld a,0                          ; 7
live_scan_bits equ $ - 1
        rrca                            ; 4
        jr c,live_found                 ; 7/12
        ld (live_scan_bits),a           ; 13
        ld a,(live_step_operand)        ; 13
        add a,5                         ; 7
        ld (live_step_operand),a        ; 13 = 64
        NEXT_SLOT 21
live_found:                             ; 23
        ld hl,(live_drum_and_mask)      ; 16
        ld (live_toggle_and_mask),hl    ; 16 = 55
        LIVE_NEXT live_open, 55

live_open:
        ld hl,live_step_table           ; 10
live_step_operand equ $ - 2
        ld a,(hl)                       ; 7
        inc l                           ; 4
        ld h,(hl)                       ; 7
        ld l,a                          ; 4
        ld (live_edit_address),hl       ; 16 = 48
        LIVE_NEXT live_test, 48

; A zero high byte denotes an absent step. Snapshot the channel
; operands before touching any division, even if the drum changes.
live_test:
        ld a,(live_edit_address+1)      ; 13
        or a                            ; 4
        jr z,live_missing               ; 7/12
        ld a,(live_toggle_or_code)      ; 13
        ld (live_match_code),a          ; 13 = 50
        LIVE_NEXT live_copy_code, 50
live_missing:
        LIVE_NEXT live_reset, 29

live_copy_code:
        ld a,(live_match_code)          ; 13
        ld (live_insert_code),a         ; 13
        ld (live_clear_code),a          ; 13 = 39
        LIVE_NEXT live_store_step, 39
live_store_step:
        ld hl,(live_step_operand)       ; 16
        ld (live_paint_step),hl         ; 16 = 32
        LIVE_NEXT live_channel, 32
live_channel:
        ld a,(live_toggle_and_mask)     ; 13
        ld (live_insert_mask),a         ; 13
        cpl                             ; 4
        ld (live_match_mask),a          ; 13
        ld (live_clear_mask),a          ; 13 = 56
        ld a,low live_voice             ; 7
        ld (live_phase),a               ; 13
        ASSERT high live_channel == high live_voice
        NEXT_SLOT 9

; Map the eight legal codes to their voice bits. Channel C's codes
; rotate into 1..4 and use the last four entries.
live_voice:
        ld a,(live_match_code)          ; 13
        cp 16                           ; 7
        jr nc,live_upper                ; 7/12
        ld (live_voice_index),a         ; 13 = 40
        LIVE_NEXT live_bit, 40
live_upper:
        LIVE_NEXT live_rotate, 32
live_rotate:
        ld a,(live_match_code)          ; 13
        rrca                            ; 4
        rrca                            ; 4
        rrca                            ; 4
        rrca                            ; 4
        add a,14                        ; 7
        ld (live_voice_index),a         ; 13 = 49
        LIVE_NEXT live_bit, 49
live_bit:
        ld a,0                          ; 7
live_voice_index equ $ - 1
        add a,low live_voice_bits       ; 7
        ld l,a                          ; 4
        ld h,high live_voice_bits       ; 7
        ld a,(hl)                       ; 7
        ld (live_voice_bit),a           ; 13 = 45
        LIVE_NEXT live_later, 45

live_later:
        ld hl,(live_step_operand)       ; 16
        inc l                           ; 4
        inc l                           ; 4
        ld a,0                          ; 7
live_voice_bit equ $ - 1
        and (hl)                        ; 7
        jr z,live_first_only            ; 7/12
        xor (hl)                        ; 7
        ld (hl),a                       ; 7 = 59
        LIVE_NEXT live_count, 59
live_first_only:
        LIVE_NEXT live_decide, 50

; Record byte 3 is the number of later divisions (0..47).
live_count:
        ld hl,(live_step_operand)       ; 16
        inc l                           ; 4
        inc l                           ; 4
        inc l                           ; 4
        ld a,(hl)                       ; 7
        inc a                           ; 4 include first
        ld (live_remaining),a           ; 13 = 52
        LIVE_NEXT live_arm, 52

live_decide:
        ld hl,(live_edit_address)       ; 16
        ld a,(hl)                       ; 7
        and 0                           ; 7
live_match_mask equ $ - 1
        cp 0                            ; 7
live_match_code equ $ - 1
        jr z,live_first_present         ; 7/12
        LIVE_NEXT live_set, 44
live_first_present:
        LIVE_NEXT live_single, 49

live_set:
        ld hl,(live_edit_address)       ; 16
        ld a,(hl)                       ; 7
        and 0                           ; 7
live_insert_mask equ $ - 1
        or 0                            ; 7
live_insert_code equ $ - 1
        ld (hl),a                       ; 7 = 44
        ld (live_edit_made),a           ; 13 nonzero hit
        ld a,low live_post_on           ; 7
        ld (live_phase),a               ; 13 = 77
        ASSERT high live_set == high live_post_on
        NEXT_SLOT 8

; The painter is idle while the toggle owns the step. Borrow its
; 3.6 slot to clear one division per superframe. 3.7 counts them and
; restores the painter before posting. On stop, live_remaining and
; live_edit_address describe exactly the unfinished suffix.
LIVE_CLEAR_SLOT equ slot_table + 2 * (3 * 8 + 6)
live_single:
        ld a,1                          ; 7
        ld (live_remaining),a           ; 13 = 20
        LIVE_NEXT live_arm, 20
live_arm:
        ld hl,slot_live_clear           ; 10
        ld (LIVE_CLEAR_SLOT),hl         ; 16
        ld a,1                          ; 7
        ld (live_edit_made),a           ; 13 = 46
        LIVE_NEXT live_advance, 46
slot_live_clear:
        MIX
        ld hl,0                         ; 10
live_edit_address equ $ - 2
        ld a,(hl)                       ; 7
        and 0                           ; 7
live_clear_mask equ $ - 1
        cp 0                            ; 7
live_clear_code equ $ - 1
        jr nz,live_keep                 ; 7/12
        xor (hl)                        ; 7
        ld (hl),a                       ; 7 = 52
        inc hl                          ; 6
        ld (live_edit_address),hl       ; 16 = 74
        NEXT_SLOT 21
live_keep:                              ; 43
        inc hl                          ; 6
        ld (live_edit_address),hl       ; 16 = 65
        NEXT_SLOT 30

live_advance:
        ld hl,live_remaining            ; 10
        dec (hl)                        ; 11
        jr nz,live_more                 ; 7/12
        ld hl,slot_live_cell_row        ; 10
        ld (LIVE_CLEAR_SLOT),hl         ; 16
        ld a,low live_post_off          ; 7
        ld (live_phase),a               ; 13 = 74
        ASSERT high live_advance == high live_post_off
        NEXT_SLOT 11
live_more:
        NEXT_SLOT 52

live_post_on:
        ld a,PAINTER_GLYPH_HIT          ; 7 the painter redraws the channel
        jr live_post                    ; 12
live_post_off:
        ld a,PAINTER_GLYPH_EMPTY        ; 7 the painter redraws this drum
        PAD 12
live_post:
        ld (live_paint_request),a       ; 13
        ld (live_edit_made),a           ; 13 = 45
        LIVE_NEXT live_reset, 45
live_reset:
        ld a,low live_step_table        ; 7
        ld (live_step_operand),a        ; 13 = 20
        LIVE_NEXT live_pick, 20

; Pass 2's half of the command watch (see slot_live_watch_controls).
slot_live_watch_letters:
        MIX
live_watch_letters:
        ld a,(KT_ROW6)                  ; 13 K J H
        ld hl,KT_ROW7                   ; 10 M N B
        and (hl)                        ; 7
        or 3                            ; 7
        ld l,$FE                        ; 7 Z X C V
        and (hl)                        ; 7
        or 1                            ; 7
        ld l,low KT_ROW1                ; 7 A S D F G
        and (hl)                        ; 7
        ld (live_letter_levels),a       ; 13 = 85
        NEXT_SLOT 10

; (After the toggle, which needs its phases' pages to itself.)
; Keep the UI's initial selection until a drum is pressed. Each action
; has its OR code 32 bytes below its AND mask.
slot_live_select:
        MIX
        ld hl,(last_drum_action_address) ; 16
        res 5,l                         ; 8   pass 0 saves OR, pass 6 saves AND
        ld a,(hl)                       ; 7
        or a                            ; 4
        jr z,live_select_none           ; 7/12
        ld (live_drum_or_code),a        ; 13
        set 5,l                         ; 8
        ld a,(hl)                       ; 7
        ld (live_drum_and_mask),a       ; 13 = 83
        NEXT_SLOT 12
live_select_none:                       ; 47
        NEXT_SLOT 48

; =============================================================================
; The painter: redraws a toggled step's cells while the
; pattern plays. The four cell-row slots (3.5, 3.6, 5.6, 7.5) each copy one
; glyph byte to the screen: one contended write a slot. Every write
; advances the source and moves the destination a pixel line down. While
; no cell is being drawn the destination is staged in ROM ($0000 up), so
; the writes change nothing. The grid gives every cell ATTR_TEXT, so the
; painter never writes attributes.
; =============================================================================
slot_live_cell_row:
        MIX
        ld hl,painter_glyphs            ; 10 the high byte never changes
live_cell_source equ $ - 2
        ld a,(hl)                       ; 7
        inc l                           ; 4
        ld (live_cell_source),hl        ; 16
        ld hl,0                         ; 10
live_cell_destination equ $ - 2
        ld (hl),a                       ; 7  the one screen write
        inc h                           ; 4  the next pixel line
        ld (live_cell_destination),hl   ; 16 = 74
        NEXT_SLOT 105 - 10 - 74

; A toggle posts the low byte of the toggled drum's new glyph in
; live_paint_request: the hit glyph when the drum went on, empty when it
; went off. On: the drum is a hit, and every other drum of its channel
; left the first division, so it is off-grid if the step's later-voices
; byte has its bit, else empty. Off: only that drum changes, to empty.
; So no phase reads the pattern. The job walks all 8 drums, drawing those
; in painter_voice_filter. Clearing live_paint_request lets the toggle go on.
PAINTER_GLYPH_HIT       equ low painter_glyphs
PAINTER_GLYPH_EMPTY     equ low (painter_glyphs + 32) ; off-grid is 16 before
        ASSERT low painter_glyphs >= 4  ; nonzero, and the source can start 4 early

; One phase per superframe in slot 5.7 (107 T): 87 T after MIX and the
; dispatch jump. All phase budgets exclude MIX, JP and NEXT_SLOT.
slot_live_cell_start:
        MIX
painter_dispatch:
        jp painter_idle
painter_phase equ painter_dispatch + 1

        MACRO PAINTER_NEXT target, cycles
        ld hl,target                    ; 10
        ld (painter_phase),hl           ; 16
        NEXT_SLOT 87 - 26 - (cycles)
        ENDM
; A low-byte change: the target shares the phase's page. Where it can't,
; PAINTER_NEXT (6 T longer) is used instead.
        MACRO PAINTER_NEXT_NEAR from, target, cycles
        ASSERT high (from) == high (target)
        ld a,low (target)               ; 7
        ld (painter_phase),a            ; 13
        NEXT_SLOT 87 - 20 - (cycles)
        ENDM

painter_idle:
        ld hl,0                         ; 10
        ld (live_cell_destination),hl   ; 16 the writes go to ROM
        ld a,(live_paint_request)       ; 13
        or a                            ; 4
        jr z,painter_wait               ; 7/12
        PAINTER_NEXT painter_job, 50
painter_wait:                           ; 55
        ld (painter_hit_bit),a          ; 13 A = 0: no hit until a job sets one
        NEXT_SLOT 87 - 68

painter_job:
        ld a,(live_paint_request)       ; 13
        cp PAINTER_GLYPH_HIT            ; 7
        ld a,(live_voice_bit)           ; 13
        jr z,painter_job_on             ; 7/12
        ld (painter_voice_filter),a     ; 13 = 53 off: that drum alone
        PAINTER_NEXT_NEAR painter_job, painter_later, 53
painter_job_on:                         ; 45
        ld (painter_hit_bit),a          ; 13 = 58
        PAINTER_NEXT_NEAR painter_job, painter_channel, 58

; On: every drum of the toggled drum's channel. Its code mask (A $01,
; B $0E, C $70) is its drums' bits, but for drum 8 ($80) on channel C.
painter_channel:
        ld a,(live_toggle_and_mask)     ; 13
        cpl                             ; 4
        ld l,a                          ; 4
        add a,a                         ; 4
        and $80                         ; 7
        or l                            ; 4  $01, $0E or $F0
        ld (painter_voice_filter),a     ; 13 = 49
        PAINTER_NEXT_NEAR painter_channel, painter_later, 49

painter_later:
        ld hl,(live_paint_step)         ; 16 the step's live_step_table entry
        inc l                           ; 4
        inc l                           ; 4
        ld a,(hl)                       ; 7  the drums of its later divisions
        ld (painter_later_voices),a     ; 13 = 44
        PAINTER_NEXT_NEAR painter_later, painter_find_column, 44

painter_find_column:
        ld hl,(live_paint_step)         ; 16
        ld a,l                          ; 4
        add a,4                         ; 7
        ld l,a                          ; 4
        ld a,(hl)                       ; 7  the step's left cell column
        ld (painter_step_column),a      ; 13 = 51
        PAINTER_NEXT_NEAR painter_find_column, painter_select, 51

; Per drum: select, the glyph (hit test, then off-grid or empty), place
; the left half, wait for its 8 writes, place the right half, wait, next.
painter_select:
        ld a,(painter_voice_bit)        ; 13 the last drum's bit ($80 before drum 1)
        rlca                            ; 4  this drum's
        ld (painter_voice_bit),a        ; 13
        and 0                           ; 7  in this job?
painter_voice_filter equ $ - 1
        jr z,painter_skip               ; 7/12
        PAINTER_NEXT painter_hit_test, 44
painter_skip:                           ; 49
        PAINTER_NEXT painter_next, 49

; The source is set a superframe (4 writes) before the destination.
painter_hit_test:
        ld a,(painter_voice_bit)        ; 13
        and 0                           ; 7
painter_hit_bit equ $ - 1
        jr z,painter_miss               ; 7/12
        ld a,PAINTER_GLYPH_HIT - 4      ; 7
        ld (live_cell_source),a         ; 13 = 47
        PAINTER_NEXT_NEAR painter_hit_test, painter_destination, 47
painter_miss:                           ; 32
        PAINTER_NEXT_NEAR painter_hit_test, painter_off_grid_test, 32

painter_off_grid_test:
        ld a,$80                        ; 7  eight rotations a job bring it back
painter_voice_bit equ $ - 1
        and 0                           ; 7  in a later division?
painter_later_voices equ $ - 1
        add a,$FF                       ; 7  carry if so
        sbc a,a                         ; 4
        and $F0                         ; 7  -16 for off-grid
        add a,PAINTER_GLYPH_EMPTY - 4   ; 7
        ld (live_cell_source),a         ; 13 = 52
        PAINTER_NEXT_NEAR painter_off_grid_test, painter_destination, 52

painter_destination:
        ld hl,painter_cells             ; 10 the drum's painter_cells entry
painter_cell_pointer equ $ - 2
        ld a,(hl)                       ; 7  its row's screen address, low
        add a,0                         ; 7  plus the column
painter_step_column equ $ - 1
        inc l                           ; 4
        ld h,(hl)                       ; 7
        ld l,a                          ; 4
        ld (live_cell_destination),hl   ; 16 = 55
        PAINTER_NEXT_NEAR painter_destination, painter_left_written, 55
painter_left_written:
        PAINTER_NEXT painter_right, 0
painter_right:
        ld hl,(live_cell_destination)   ; 16 eight lines down
        ld a,h                          ; 4
        sub 8                           ; 7
        ld h,a                          ; 4
        inc l                           ; 4  the right half
        ld (live_cell_destination),hl   ; 16 = 51
        PAINTER_NEXT painter_right_written, 51
painter_right_written:
        PAINTER_NEXT_NEAR painter_right_written, painter_next, 0

; Straight after the right half's eighth write: a ninth would land in the
; next screen third.
painter_next:
        ld hl,0                         ; 10
        ld (live_cell_destination),hl   ; 16
        ld a,(painter_cell_pointer)     ; 13
        add a,2                         ; 7
        ld (painter_cell_pointer),a     ; 13 = 59
        PAINTER_NEXT_NEAR painter_next, painter_check, 59
painter_check:
        ld a,(painter_cell_pointer)     ; 13
        cp low painter_cells_end        ; 7
        jr z,painter_done               ; 7/12
        PAINTER_NEXT painter_select, 27
painter_done:                           ; 32
        PAINTER_NEXT painter_finish, 32

; =============================================================================
; The play head: while the pattern plays, the step key under
; the playing step (row 14) is inverse. It counts steps rather than
; matching addresses: in live play nothing but track touches
; record_step_start_state, which goes up by one at every step start, so
; the head follows it one step at a time and catches up, never skipping
; a step, however fast the steps come. One phase a superframe in slot
; 5.5 (103 T): watch, restore the old cell, step, set the new cell. Only
; restore and set write the screen, one attribute each.
;
; live_head_cell is the low byte of the head cell's attribute address,
; HEAD_FIRST_CELL + 3k for the page's step k. Every step of the pattern
; has its own value (3 is odd, so 256 steps differ): a step off the page
; is one outside the page's 8 cells, and its attribute high byte becomes
; 0, so its writes go to ROM. The caller sets live_head_cell to the step
; before the first to play, head_wrap_cell to the cell one past the
; pattern's last step and head_first_cell to the cell of its first step.
; A page ends early only on the pattern's last step, so the cells past it
; are never reached and every on-page value is a step key's.
; =============================================================================
HEAD_FIRST_CELL equ low (ATTRS + 32 * GRID_STEP_KEYS_ROW + GRID_FIRST_DIVIDER_COLUMN + 1)
HEAD_ATTRIBUTE_PAGE equ high (ATTRS + 32 * GRID_STEP_KEYS_ROW)
        ASSERT HEAD_FIRST_CELL + 3 * 7 < 256

; All phase budgets exclude MIX, the dispatch jump and NEXT_SLOT: 83 T.
        MACRO HEAD_NEXT from, target, cycles
        ASSERT high (from) == high (target)
        ld a,low (target)               ; 7
        ld (head_phase),a               ; 13
        NEXT_SLOT 83 - 20 - (cycles)
        ENDM
; The whole word, for a phase whose target is in the next page (26 T).
        MACRO HEAD_NEXT_FAR target, cycles
        ld hl,target                    ; 10
        ld (head_phase),hl              ; 16
        NEXT_SLOT 83 - 26 - (cycles)
        ENDM

; HL = the head cell's attribute, or the same low byte in ROM ($00xx)
; for a step off the page (46 T).
        MACRO HEAD_CELL_ADDRESS
        ld a,(live_head_cell)           ; 13
        ld l,a                          ; 4
        sub HEAD_FIRST_CELL             ; 7
        cp 3 * 8                        ; 7  carry: on the page
        sbc a,a                         ; 4
        and HEAD_ATTRIBUTE_PAGE         ; 7
        ld h,a                          ; 4 = 46
        ENDM

head_watch:
        ld a,(record_step_start_state)  ; 13 steps started
        cp RECORD_BEFORE_FIRST_STEP     ; 7  steps the head has shown
head_steps_shown equ $ - 1
        jr z,head_idle                  ; 7/12
        ld hl,head_steps_shown          ; 10
        inc (hl)                        ; 11 = 48
        HEAD_NEXT head_watch, head_restore, 48
head_idle:                              ; 32
        ld hl,(live_drum_or_code)       ; 16 L the selected drum, H the highlighted
        ld a,l                          ; 4
        cp h                            ; 4
        jr z,head_rest                  ; 7/12
        HEAD_NEXT head_watch, name_lookup, 63
head_rest:                              ; 68
        NEXT_SLOT 83 - 68

; The name highlight: while the pattern plays, the selected
; drum's name (7 cells at column 0 of its row) is inverse, as the UI
; draws it. When the watch finds no step to show and the selection
; (live_drum_or_code, which 1-8 change) differs from name_code_shown
; (also checked after every step the head shows),
; these phases move it: look up the new row, restore the old name's 7
; cells, find the new name's address, set its 7 cells, keep that address
; for the next restore. One attribute write a phase, right to left. A
; step that starts meanwhile waits for the move (about 18 superframes).
        ASSERT VOICE_NAME_LEN == 7      ; a name ends where its column has bits 0-2 set
name_lookup:
        ld hl,live_drum_or_code         ; 10
        ld a,(hl)                       ; 7
        inc l                           ; 4
        ld (hl),a                       ; 7  name_code_shown
        rrca                            ; 4
        dec l                           ; 4
        xor (hl)                        ; 7
        and 31                          ; 7  its name_row_cells index
        ld (name_row_index),a           ; 13 = 63
        HEAD_NEXT name_lookup, name_restore, 63

name_restore:
        ld hl,0                         ; 10 just past the old name (setup sets it)
name_restore_cursor equ $ - 2
        dec l                           ; 4
        ld (hl),ATTR_TEXT               ; 10
        ld a,l                          ; 4
        ld (name_restore_cursor),a      ; 13
        and 7                           ; 7  column 0 done?
        jr nz,name_restore_next         ; 7/12
        HEAD_NEXT name_restore, name_row_low, 55
name_restore_next:                      ; 60
        NEXT_SLOT 83 - 60

name_row_low:
        ld a,0                          ; 7
name_row_index equ $ - 1
        add a,low name_row_cells        ; 7
        ld l,a                          ; 4
        ld h,high name_row_cells        ; 7
        ld a,(hl)                       ; 7
        ld (name_set_cursor),a          ; 13 = 45
        HEAD_NEXT_FAR name_row_high, 45

; After every step shown, the name highlight gets its turn, so it moves
; even when steps come as fast as the head.
head_name_check:
        ld hl,(live_drum_or_code)       ; 16
        ld a,l                          ; 4
        sub h                           ; 4  0: the same drum
        cp 1                            ; 7  carry if so
        sbc a,a                         ; 4
        and low (head_watch - name_lookup) ; 7
        add a,low name_lookup           ; 7  the watch if the same, else the lookup
        ld (head_phase),a               ; 13 = 62
        ASSERT high head_name_check == high head_watch && high head_watch == high name_lookup
        NEXT_SLOT 83 - 62

; The head's other phases (after the name's first, which share the
; watch's page).
head_restore:
        HEAD_CELL_ADDRESS               ; 46
        ld (hl),ATTR_TEXT               ; 10 = 56
        HEAD_NEXT head_restore, head_step, 56

head_step:
        ld hl,live_head_cell            ; 10
        ld a,(hl)                       ; 7
        add a,3                         ; 7  the next step's cell
        ld (hl),a                       ; 7
        cp 3                            ; 7  past the pattern's last step?
head_wrap_cell equ $ - 1
        jr nz,head_step_inside          ; 7/12
        ld (hl),0                       ; 10 = 55: back to its first
head_first_cell equ $ - 1
        HEAD_NEXT head_step, head_set, 55
head_step_inside:                       ; 50
        HEAD_NEXT head_step, head_set, 50

head_set:
        HEAD_CELL_ADDRESS               ; 46
        ld (hl),ATTR_INVERSE            ; 10 = 56
        HEAD_NEXT head_set, head_name_check, 56

; Drums 1-3 (codes below 9) have rows 4-7, in the first attribute page.
name_row_high:
        ld a,(name_code_shown)          ; 13
        cp 9                            ; 7
        sbc a,a                         ; 4
        add a,high ATTRS + 1            ; 7
        ld (name_set_cursor + 1),a      ; 13 = 44
        HEAD_NEXT name_row_high, name_set, 44

name_set:
        ld hl,0                         ; 10 just past the new name
name_set_cursor equ $ - 2
        dec l                           ; 4
        ld (hl),ATTR_INVERSE            ; 10
        ld a,l                          ; 4
        ld (name_set_cursor),a          ; 13
        and 7                           ; 7
        jr nz,name_set_next             ; 7/12
        HEAD_NEXT name_set, name_finish, 55
name_set_next:                          ; 60
        NEXT_SLOT 83 - 60

name_finish:
        ld hl,(name_set_cursor)         ; 16 the new name's column 0
        ld a,l                          ; 4
        or VOICE_NAME_LEN               ; 7  just past it
        ld l,a                          ; 4
        ld (name_restore_cursor),hl     ; 16 = 47
        HEAD_NEXT_FAR head_watch, 47

; The painter's last phase (here to leave its page to the head).
painter_finish:
        xor a                           ; 4
        ld (live_paint_request),a       ; 13 the toggle may go on
        ld a,low painter_cells          ; 7
        ld (painter_cell_pointer),a     ; 13 = 37
        PAINTER_NEXT painter_idle, 37

        INCLUDE "ui/glyphs.asm"
glyphs_end:

slot_record_erase_position:
        MIX
        ld (record_erase_address),ix    ; 20  for erase in the very next slot
        ld a,(KT_ROW5)                  ; 13
        cpl                             ; 4
        and $FF                         ; 7
record_page_previous equ $ - 1
        and 3                           ; 7   fresh O/P edges
        inc l                           ; 4   eng_idle follows eng_exit from commit
        ASSERT eng_idle == eng_exit + 1
        or (hl)                         ; 7
        ld (hl),a                       ; 7
        ld a,(KT_ROW5)                  ; 13
        ld (record_page_previous),a     ; 13 = 95
        NEXT_SLOT 0

; Latch a fresh K. In recording this requests a stop after pending hits;
; fixed pattern play sends it straight to control.
slot_record_stop_watch:
        MIX
        ld a,(KT_ROW6)                  ; 13
        cpl                             ; 4
        and $FF                         ; 7
record_k_previous equ $ - 1
        and 4                           ; 7
        ld hl,eng_idle                  ; 10
record_key_requests_address equ $ - 2
        or (hl)                         ; 7
        ld (hl),a                       ; 7
        ld a,(KT_ROW6)                  ; 13
        ld (record_k_previous),a        ; 13 = 81
        NEXT_SLOT 14

; After the final drum scan, wait for its action and earlier pending hits.
slot_record_choose_drum_and_stop:
        MIX
        ld a,(hl)                       ; 7
        or a                            ; 4
        ld a,l                          ; 4
        jr z,record_stop_check          ; 7/12
        dec a                           ; 4
        and l                           ; 4
        and $1F                         ; 7
        xor l                           ; 4
        or $20                          ; 7
        ld (last_drum_action_address),a ; 13 = 61
        NEXT_SLOT 34
record_stop_check:                      ; 27
        ld a,(record_waiting_or_value)  ; 13
        or a                            ; 4
        jr nz,record_stop_waiting       ; 7/12
        ld a,(eng_idle)                 ; 13
        ld hl,eng_exit                  ; 10
        or (hl)                         ; 7
        ld (hl),a                       ; 7 = 88
        NEXT_SLOT 7
record_stop_waiting:                    ; 56
        NEXT_SLOT 39

live_elapsed_count:                     ; 56
        ld hl,(record_superframes_into_step) ; 16
        inc hl                          ; 6
        ld (record_superframes_into_step),hl ; 16 = 94
        ret z                           ; 11, flags still from the comparison
