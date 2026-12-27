; Entry points. All return when playback stops; they use every register.
; =============================================================================

; Tempo: a song stores "passes", and the original program plays each
; division for passes + 1 passes (measured: 151 x 1381 T for Demo's 150).
; eng_passes holds the length as played, so it is the stored value + 1.

; engine_play_song: HL = song image (original layout, absolute pointers).
; Plays the song list once. Afterwards eng_passes - 1 is the song's tempo.
; engine_play_song_from_step: the same from step BC of the song list (0 =
; the start); BC must be less than the number of steps (BC = the number of
; steps plays nothing).
engine_play_song:
        ld bc,0
engine_play_song_from_step:
        push bc
        ld e,(hl)
        inc hl
        ld d,(hl)                       ; DE -> directory
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc bc
        ld (eng_passes),bc
        inc hl
        inc hl
        ld l,(hl)                       ; directory entry count
        ld h,0
        pop bc
        add hl,bc                       ; the song list follows the directory:
        ld b,h                          ; 3 bytes an entry, then 3 a step
        ld c,l
        add hl,hl
        add hl,bc
        add hl,de
        ld de,tail_list + 1
        xor a
        jp eng_start

; engine_record_pattern: HL -> first division, DE = stored passes (at
; least RECORD_MINIMUM_STORED_PASSES), A = divisions per step (1-48).
; The caller waits for key release. K or D returns as for playback.
engine_record_pattern:
        ld bc,record_slot_patches
        ld (record_patch_list),bc
        ld b,BORDER_RED
        jr engine_tracked_pattern

; Same inputs as recording. The UI seeds live_drum_and_mask and
; live_drum_or_code. Reset both edge detectors for every session.
engine_live_pattern:
        ld bc,live_slot_patches
        ld (record_patch_list),bc
        push af
        push hl
        ld hl,live_pick
        ld (live_phase),hl
        ld hl,head_watch
        ld (head_phase),hl
        ld hl,painter_idle
        ld (painter_phase),hl
        ld hl,0                         ; no cell half drawn from the last session
        ld (live_cell_destination),hl
        ld a,low painter_cells
        ld (painter_cell_pointer),a
        ld a,$80                        ; the bit before drum 1's
        ld (painter_voice_bit),a
        ld a,low live_step_table
        ld (live_step_operand),a
        xor a
        ld (live_key_latch_qwert),a
        ld (live_key_latch_yuiop),a
        ld (live_paint_request),a
        ld (live_remaining),a
        ld a,RECORD_BEFORE_FIRST_STEP   ; record_initial_state's steps begun
        ld (head_steps_shown),a
        ld (live_elapsed_step),a
        ld a,(live_drum_or_code)        ; the UI has highlighted this drum's name
        ld (name_code_shown),a
        ld l,a                          ; as name_lookup, name_row_low and
        rrca                            ; name_row_high find it
        xor l
        and 31
        add a,low name_row_cells
        ld l,a
        ld h,high name_row_cells
        ld a,(name_code_shown)
        cp 9
        ld a,(hl)
        ld l,a
        sbc a,a
        add a,high ATTRS + 1
        ld h,a
        ld (name_restore_cursor),hl
        pop hl
        pop af
        ld b,0
engine_tracked_pattern:
        ld (record_step_divisions),a
        ld a,b
        ld (record_border_colour),a
        xor a
        ld (live_edit_made),a
        ld (record_pattern_start_address),hl
        ld (record_first_division_address),hl
        push hl
.find_end:
        inc hl
        bit 7,(hl)
        jr z,.find_end
        ld (record_pattern_end_address),hl
        pop hl
        ld bc,(tracked_start_division_address)
        ld a,b
        or c
        jr z,.from_the_start
        ld h,b                          ; resume at that step
        ld l,c
.from_the_start:
        ld bc,0
        ld (tracked_start_division_address),bc ; once only
        ld a,2
        jr engine_loop_pattern

; tracked_start_division_address: where the next tracked entry (live play
; or recording) starts playing, the first division of a step of its
; pattern; 0 (the default, set again by every entry) for the first.
tracked_start_division_address: dw 0

; engine_preview: plays drums from keys 1-8 until IDLE_N after the last key
; is released. Call it when one of them goes down. Returns A = the last
; drum pressed (1-8), or 0 if the first key was already up by the scan.
; engine_preview_voice: the same, and plays the division code A (a voice's
; code, 0 = none) at once, with no key down. Previews never follow SYNCRO
; and send no pulse.
engine_preview:
        xor a
        call engine_preview_voice
        ld hl,(last_drum_action_address)
        res 5,l                         ; AND mask -> OR value (division)
        ld a,(hl)
        or a
        ret z
        call division_voices            ; lowest voice in a row 3 chord wins
        ld b,0                          ; row 4 already has just one voice
.voice: inc b
        rrca
        jr nc,.voice
        ld a,b
        ret
engine_preview_voice:
        ld hl,preview_pat
        ld (hl),a
        ld de,$FFFF                     ; 65,536 passes between divisions
        ld a,1
        jr engine_loop_pattern

; engine_play_pattern: HL = pattern, DE = tempo as a song stores it.
; Repeats the pattern until D.
engine_play_pattern:
        xor a
engine_loop_pattern:
        inc de
        ld (eng_passes),de
        ld (loop_list + 1),hl
        ld hl,loop_list
        ld de,loop_list + 1

; HL = song list, DE = where the list restarts (as eng_lpp: entry + 1),
; A = mode (0 play, 1 preview, 2 tracked pattern). Playback sends MIC pulses
; or follows EAR according to UI_FLAG_SYNCRO. Recording uses its own tempo,
; ignores EAR and sends no pulse. A preview also sends no pulse and never
; follows. Playing and recording start one pass early; a preview does not.
eng_start:
        ld (eng_restart),de
        ld (eng_mode),a
        ex af,af'                       ; and in A'
        ld a,(hl)                       ; loops of the first entry
        or a
        ret z                           ; empty list: nothing to play
        dec a
        ld (eng_reps),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)                       ; DE = first pattern
        inc hl
        inc hl
        ld (eng_lpp),hl
        ld (eng_nextpat),de
        push de
        pop ix
        di
        ld hl,slot_table_clean          ; undo any NMI's damage
        ld de,slot_table
        ld bc,slot_table_clean_end - slot_table_clean
        ldir
        ld hl,slot_control
        ld (slot_table_second_half - 2),hl
        ld iy,1                         ; a preview: its division on the first pass
        ex af,af'                       ; the mode
        dec a
        ld (tick_mic_mask),a            ; 0, and never a MIC pulse
        jr nz,.playing
        ; A preview always loops preview_pat. Leave eng_nextpat pointing
        ; there and use the two 105 T slots after key apply to remember
        ; the last drum. Only recording consumes the capture's timer.
        ld hl,action_page + 32          ; no drum until the first scan
        ld (last_drum_action_address),hl
        ld hl,slot_record_capture
        ld (slot_table + 2 * (8 * 0 + 7)),hl
        ld (slot_table + 2 * (8 * 2 + 7)),hl
        jr .counting
.playing:
        call p,record_prepare
        ld a,(ui_state_flags)
        and UI_FLAG_FIXED_PATTERN
        ld a,low eng_idle
        jr z,.record_key_target
        ld hl,slot_record_stop_watch
        ld (slot_table + 2 * (3 * 8 + 5)),hl
        ld a,low eng_exit
.record_key_target:
        ld (record_key_requests_address),a
        ; Live editing also uses mode 2, but has a black border.
        ld a,(eng_mode)
        cp 2
        jr nz,.clock
        ld a,(record_border_colour)
        or a
        jr z,.clock
        xor a
        ld (tick_mic_mask),a
        inc iy
        jr .counting
.clock:
        ld a,MIC_BIT
        ld (tick_mic_mask),a
        inc iy                          ; playing: MIC goes high a pass before division 0
        ld a,(ui_state_flags)
        and UI_FLAG_SYNCRO
        jr z,.counting
        ld bc,slot_tick                 ; SYNCRO: follow EAR instead
        ld de,slot_tick_follow
        call slot_table_replace
        ld a,(eng_mode)                 ; 0 playing, 2 tracked live play
        rrca
        add a,FOLLOW_LOCKOUT_PASSES_PLAYING
        ASSERT FOLLOW_LOCKOUT_PASSES_TRACKED == FOLLOW_LOCKOUT_PASSES_PLAYING + 1
        ld (follow_lockout_passes),a
        xor a                           ; EAR as it is now, so that the first
        in a,(PORT_ULA)                 ; division waits for a rising edge
        cpl
        and EAR_BIT
        ld iyh,a
        ld iyl,0                        ; no lockout
.counting:
        ld a,(eng_mode)
        dec a
        ld hl,KT_ROW1
        ld a,1 << PLAY_STOP_KEY_BIT
        jr nz,.stop_key
        ld hl,KT_ROW7                   ; SPACE still cuts a drum preview short
        ld a,1
.stop_key:
        ld (control_stop_row_address),hl
        ld (control_stop_key_mask),a
        ld hl,KT + $FE                  ; no keys down: the half-rows' state
.keys:  ld (hl),$FF                     ; bytes at $FE, $FD, $FB ... $7F
        rlc l
        jr c,.keys
        ld a,$BF                        ; seed the K edge for mode changes
        in a,(PORT_ULA)
        or $E0
        ld (KT_ROW6),a
        ld (record_k_previous),a
        ld a,(eng_mode)
        cp 2
        jr nz,.seeded
        ; A key held across a page or mode change is not a new press.
        ld l,$FE
.seed:  ld a,l
        in a,(PORT_ULA)
        or $E0
        ld (hl),a
        rlc l
        jr c,.seed
        ld a,(KT_ROW4)
        ld (record_zero_previous),a
        ld a,(KT_ROW5)
        ld (record_page_previous),a
        ld a,(record_border_colour)
        or a
        jr nz,.seeded
        ld a,$80                        ; live play's watch handles D on its edge;
        ld (control_stop_key_mask),a    ; latched keyboard rows always have bit 7 set
        ld a,(KT+$FB)
        ld (live_previous_qwert),a
        ld a,(KT+$DF)
        ld (live_previous_yuiop),a
        call live_watch_letters
        call live_watch_controls
        ld a,h
        ld (live_exit_previous),a
        ld h,KT_HI
.seeded:
        ld l,KT_COUNTER & $FF           ; scan from row 0
        ld (hl),$7F
        ld hl,engine_initial_state      ; eng_bg to eng_endC
        ld de,eng_bg
        ld bc,ENGINE_INITIAL_STATE_SIZE
        ldir
        ld a,(eng_mode)
        cp 2
        jr nz,.ready
        ld a,(record_border_colour)
        or a
        jr nz,.recording_ready
        ld a,(live_exit_previous)
        ld (eng_idle),a
        jr .ready
.recording_ready:
        xor a
        ld (eng_idle),a                 ; recording's K request
.ready:
        exx                             ; all three channels silent
        ld bc,SILENCE_A
        ld hl,SILENCE_BC
        ld d,h
        ld e,l
        exx
        ld c,PORT_SPECDRUM16 & $FF      ; B = 0 after the LDIR
        ASSERT PORT_SPECDRUM16 >> 8 == 0
        ld e,(ix+0)
        set 7,e                         ; first fetch, in case EAR fires on pass 0
                                        ; only record fetch tests this flag in D
        ld d,b                          ; 0
        ld a,(engine_resume_mode)
        or a
        call nz,engine_resume_restore   ; keeps BC
        ld (engine_stack_pointer),sp    ; engine_exit returns to our caller
        ld sp,slot_table
        ret                             ; into slot 0

; engine_exit_saving: play has stopped at the end of a superframe
; (slot_control). Keeps the audio state for a resume (the
; pattern page's pauses), pushed on a stack of its own (SP is free until
; the caller's comes back), then returns to the entry point's caller.
engine_exit_saving:
        ld sp,resume_state_end
        push ix                         ; ENGINE_RESUME_EXACT's, at the bottom:
        push iy                         ; the division pointer, the passes left,
        push de                         ; the trigger and next division bytes,
        ld hl,(record_superframes_into_step)
        push hl
        ld hl,(record_step_position)    ; and record_step_start_state
        push hl
        ld hl,(eng_endA)                ; ENGINE_RESUME_VOICES', at the top:
        push hl                         ; the pages where the voices end,
        ld hl,(eng_endB)
        push hl
        exx
        push hl                         ; and the sample pointers
        push de
        push bc
        exx
        ld a,$80                        ; DAC back to the mid point
        out (c),a
        xor a                           ; MIC low and the border black, even when
        out (PORT_ULA),a                ; stopped in a pulse or a flash
        ld (tick_border_colour),a
        ld sp,(engine_stack_pointer)
        ld iy,SV_IY
        ei
        ret

; engine_resume_restore: eng_start's last step when engine_resume_mode is
; set (the mode goes back to 0). ENGINE_RESUME_VOICES: the
; drums still sounding at the last stop ring on. ENGINE_RESUME_EXACT: the
; music also goes on from the superframe after the stop, with the step
; tracker's state, so that play only froze; the play head shows the
; playing step again (the UI sets live_head_cell to the step before it).
; ENGINE_RESUME_FOLLOW keeps the division and voices, but samples EAR again.
; Keeps BC.
ENGINE_RESUME_VOICES    equ 1
ENGINE_RESUME_EXACT     equ 2
ENGINE_RESUME_FOLLOW    equ 3
engine_resume_restore:
        ld (engine_stack_pointer),sp
        ld sp,resume_state_end - RESUME_STATE_BYTES
        exx
        pop bc
        pop de
        pop hl
        exx
        pop hl
        ld (eng_endB),hl
        pop hl
        ld (eng_endA),hl
        ASSERT eng_endB == eng_endA + 1 && eng_endC == eng_endB + 1
        ld hl,engine_resume_mode
        ld a,(hl)
        ld (hl),0                       ; once only
        cp ENGINE_RESUME_EXACT
        jr z,.exact
        cp ENGINE_RESUME_FOLLOW
        jr nz,.restored
        ld sp,resume_state_end - 6      ; keep the freshly sampled EAR state
        pop de
        inc sp
        inc sp
        pop ix
        jr .restored
.exact:
        pop hl
        ld (record_step_position),hl
        ASSERT record_step_start_state == record_step_position + 1
        ld a,h
        ld (live_elapsed_step),a
        dec h
        ld a,h
        ld (head_steps_shown),a         ; so that the head shows the playing step
        pop hl
        ld (record_superframes_into_step),hl
        pop de
        pop iy
        pop ix
.restored:
        ld sp,(engine_stack_pointer)
        ret

engine_resume_mode:     db 0            ; ENGINE_RESUME_*, or 0 for a fresh start
RESUME_STATE_BYTES      equ 20
resume_state:           ds RESUME_STATE_BYTES ; engine_exit_saving's stack
resume_state_end:
resume_division_address equ resume_state_end - 2
resume_division_clock   equ resume_state_end - 4
resume_trigger_bytes    equ resume_state_end - 6
resume_step_elapsed     equ resume_state_end - 8
resume_step_position    equ resume_state_end - 10
resume_step_counter     equ resume_step_position + 1

; record_prepare: shared by live play and recording. The tick keeps the border
; red during recording; the colour is set here before the first sample.
record_prepare:
        ld a,BORDER_RED
record_border_colour equ $ - 1
        ld (tick_border_colour),a
        out (PORT_ULA),a                ; MIC low
        ; eng_start's LDIR left BC = 0.
        ld (record_superframes_into_step),bc
        ld hl,record_initial_state
        ld de,record_events
        ld c,record_state_end - record_events
record_initial_count equ $ - 1
        ldir
        ld a,record_state_end - record_events
        ld (record_initial_count),a
        ld hl,slot_table
        ld d,h
        ld e,SLOT_TABLE_SIZE            ; DE = slot_table_second_half
        ld c,e
        ldir
        ld bc,slot_fetch
        ld de,slot_fetch_record
        call slot_table_replace
        ld hl,record_slot_patches
record_patch_list equ $ - 2
        ld d,high slot_table
.patch: ld a,(hl)
        or a
        ret z
        ld e,a
        inc hl
        ldi
        ldi
        jr .patch

; A clean copy of the slot table's first 31 entries (an NMI can damage the
; running table). eng_start adds slot_control.
slot_table_clean:
        SLOT_ORDER
slot_table_clean_end:

; slot_table_replace: every entry of slot_table that is BC becomes DE (a
; task swapped for another of the same length). Corrupts AF and HL.
slot_table_replace:
        ld hl,slot_table
.entry: ld a,(hl)
        inc hl
        cp c
        jr nz,.next
        ld a,(hl)
        cp b
        jr nz,.next
        ld (hl),d
        dec hl
        ld (hl),e
        inc hl
.next:  inc hl
        ld a,l
        cp slot_table_end & $FF
        jr nz,.entry
        ret
        ASSERT slot_table_end - slot_table < 256

; The patch lists that record_prepare applies (RECORD_SLOT: engine/slots.asm).
; Both drum half-rows have been accepted when the timer runs. Only the
; last control rewinds SP.
record_slot_patches:
        RECORD_SLOT 0, 7, slot_record_capture
        RECORD_SLOT 1, 7, slot_record_track
        RECORD_SLOT 2, 7, slot_record_accept
        RECORD_SLOT 3, 5, slot_record_timer
        RECORD_SLOT 3, 6, slot_record_resolve
        RECORD_SLOT 3, 7, slot_record_write
        RECORD_SLOT 2, 6, slot_record_stop_watch
        RECORD_SLOT 4, 7, slot_record_erase_aim
        RECORD_SLOT 5, 5, slot_record_commit
        RECORD_SLOT 5, 6, slot_record_erase_position
        RECORD_SLOT 5, 7, slot_record_erase
        RECORD_SLOT 6, 7, slot_record_capture
        RECORD_SLOT 7, 5, slot_record_accept
        RECORD_SLOT 7, 6, slot_record_choose_drum_and_stop
        db 0

; Live playback uses the recording sequencer without writing the pattern.
; After key_apply, HL already points to the OR action. Pass 6 can use
; choose_drum directly to reduce a row 3 chord. Pass 0's row 4 actions
; already have one voice. Capture also clocks the time into the live step.
live_slot_patches:
        RECORD_SLOT 0, 7, slot_live_capture_clock
        RECORD_SLOT 1, 7, slot_record_track
        RECORD_SLOT 2, 6, slot_live_watch_letters
        RECORD_SLOT 4, 6, slot_live_watch_controls
        RECORD_SLOT 2, 7, slot_live_key_poll_yuiop
        RECORD_SLOT 3, 5, slot_live_cell_row
        RECORD_SLOT 3, 6, slot_live_cell_row
        RECORD_SLOT 3, 7, slot_live_toggle
        RECORD_SLOT 4, 7, slot_live_key_poll_qwert
        RECORD_SLOT 5, 5, slot_live_attributes
        RECORD_SLOT 5, 6, slot_live_cell_row
        RECORD_SLOT 5, 7, slot_live_cell_start
        RECORD_SLOT 6, 7, slot_record_choose_drum
        RECORD_SLOT 7, 5, slot_live_cell_row
        RECORD_SLOT 7, 6, slot_live_select
        db 0
