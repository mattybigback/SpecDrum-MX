; =============================================================================
; Realtime record, the pattern page's side (docs/UI.md, "Realtime record";
; the engine's side is engine_record_pattern, docs/ENGINE.md)
;
; K on the pattern page records into the open pattern at the pattern tempo,
; with REC in the header. K continues playback; D stops it. The border
; is red during recording, and the grid is redrawn afterwards.
; =============================================================================

pattern_page_play_fixed:
        ld a,UI_FLAG_PLAYING | UI_FLAG_FIXED_PATTERN
        ld de,pattern_page_play_fixed_help
        ld bc,.play
        call pattern_page_engine_run
        ld a,(pattern_live_exit_key)
        cp 'k'
        ret nz
        call pattern_page_passes
        call pattern_page_too_fast
        jr nc,pattern_page_record_from_fixed
        ld hl,pattern_page_too_fast_message
        call help_message
        ld a,ENGINE_RESUME_EXACT
        ld (engine_resume_mode),a
        call pattern_page_passes
        jr pattern_page_play_fixed
.play:
        call engine_play_pattern
        ld a,(KT_ROW1)
        bit PLAY_STOP_KEY_BIT,a
        ld a,'d'
        jr z,.exit
        ld a,'k'                        ; the fixed-pattern command watch stopped it
.exit:
        ld (pattern_live_exit_key),a
        ret

; The next division is the same after changing clocks. Seed the recording
; tracker from its position in the step at the pattern's internal tempo.
pattern_page_record_from_fixed:
        call pattern_page_seed_fixed_position
        xor a                           ; clear any refusal from the previous K
        ld (help_line_content),a
        ld hl,resume_trigger_bytes
        set 7,(hl)                      ; the tracked fetch observes this division
        ld a,(ui_state_flags)
        and UI_FLAG_SYNCRO
        jr z,.resume
        ld hl,2                         ; the internal clock starts before the next division
        ld (resume_division_clock),hl
.resume:
        jp pattern_page_record_exact

; pattern_engine_run: HL = the pattern tempo as passes, A =
; UI_FLAG_PLAYING or UI_FLAG_RECORDING, DE -> the help line meanwhile, BC
; = the engine's routine (HL = the pattern, DE = passes). Runs it with the
; flag on, then takes the pattern tempo from the engine if L or ENTER
; changed it.
pattern_engine_run:
        push hl                         ; the passes, for .stopped
        push hl
        ld hl,.stopped
        ex (sp),hl
        push bc                         ; the engine's routine, which returns to .stopped
        push hl                         ; the passes, for the engine's routine
        push de
        call ui_state_flag_toggle       ; on: it is off while a key is handled
        pop hl
        ld a,(help_line_content)
        cp HELP_LINE_MESSAGE            ; live play keeps a message
        call nz,help_show
        pop de                          ; DE = the passes
        ld hl,(grid_pattern_address)
        ret                             ; to the engine's routine
.stopped:
        pop de                          ; the passes the engine started with
        ld hl,ui_state_flags
        ld a,(hl)
        push af
        and UI_FLAG_SYNCRO
        ld (hl),a
        ld hl,(eng_passes)
        scf
        sbc hl,de                       ; eng_passes - 1 is what a song stores
        jr z,.tempo_kept                ; so a tempo never drifts by rounding
        add hl,de
        call pattern_tempo_convert
        ld (pattern_tempo_bpm),hl
.tempo_kept:
        pop af
        and UI_FLAG_RECORDING | UI_FLAG_FIXED_PATTERN
        jr z,.wait
        ld a,(pattern_live_exit_key)
        cp 'd'
        ret nz
.wait:
        jp key_wait_release             ; a held D would start playback again

; K: realtime record, refused if the pattern tempo is too fast for the
; recorder (pattern_page_too_fast). The pattern's step length is stored
; first, so the grid keeps the steps it was recorded on. The take is one
; undo step, until 0 closes it and recording goes on from the step that
; was playing with the next.
pattern_page_record:
        ld hl,0
        ld (pattern_live_resume_step),hl
        call pattern_page_passes
        call pattern_page_too_fast
        ld hl,pattern_page_too_fast_message
        jp c,help_message
.enter:
        call pattern_page_undo_open
        call grid_mark_step_code        ; part of the first take's undo step
        jr .opened
.take:
        call pattern_page_undo_open
.opened:
        ld hl,(pattern_live_resume_step)
        call grid_step_range            ; (the pattern doesn't change length)
        ld (tracked_start_division_address),hl
        inc hl                          ; the recorder holds one past this step's start
        ld a,(engine_resume_mode)
        or a
        jr nz,.address
        ld h,a
        ld l,a
.address:
        ld (record_step_next_division_address),hl
        call pattern_page_passes
        ld a,UI_FLAG_RECORDING
        ld de,pattern_page_record_help
        ld bc,.record
        call pattern_engine_run
        ld a,(pattern_live_exit_key)
        cp 'o'
        jr z,.page_change
        cp 'p'
        jr z,.page_change
        call pattern_page_engine_redraw
        ld a,(pattern_live_exit_key)
        cp 'k'
        jp z,pattern_page_live_after_record
        cp '0'
        ret nz
        call page_commit
        jr .take
.page_change:
        call jump_to_hl_page_key
        ld a,record_state_end - record_events - 2
        ld (record_initial_count),a      ; carry the last drum into the resumed take
        ld a,ENGINE_RESUME_EXACT
        ld (engine_resume_mode),a
        jr .opened
.record:                                ; HL = the pattern, DE = passes
        ld a,(grid_step_divisions)
        call engine_record_pattern
        call pattern_page_engine_exited
        ld a,(KT_ROW1)
        bit PLAY_STOP_KEY_BIT,a
        ret z                           ; D takes precedence over K
        ld a,(eng_idle)
        or a
        ret z
        ld b,a
        cp 4
        ld a,'k'
        jr nc,.exit
        rr b                            ; P has bit 0, O has bit 1
        ld a,'o'
        adc a,0
.exit:
        ld (pattern_live_exit_key),a
        ret

pattern_page_record_from_live:
        call page_commit
        ld hl,resume_step_counter       ; live's absolute step counter
        ld a,(hl)
        cp RECORD_BEFORE_FIRST_STEP
        jr z,.resume
        ld (hl),0                       ; in recording, 0 means inside a step
.resume:
        jp pattern_page_record_exact

pattern_page_too_fast_message:
        TEXT " Too fast to record"
        db 0

; No step keys while recording (the engine has no slot for them). 0 commits
; the take so far as one undo step.
pattern_page_record_help:
        TEXT " 1-8 REC  9 ERASE  O/P PAGE"
        db STR_NEWLINE
        TEXT " K PLAY D STOP 0 COMMIT L/ENTER"
        db 0

; Recording's K keeps the saved music state, but closes its undo take.
pattern_page_live_after_record:
        call page_commit
        ld a,(ui_state_flags)
        and UI_FLAG_SYNCRO
        jr nz,.follow
        ld a,ENGINE_RESUME_EXACT
        ld (engine_resume_mode),a
        jp pattern_page_live_open
.follow:
        ld a,ENGINE_RESUME_FOLLOW
        ld (engine_resume_mode),a
        call pattern_page_passes
        jp pattern_page_play_fixed
