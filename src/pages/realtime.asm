; =============================================================================
; Realtime record, the pattern page's side (docs/UI.md, "Realtime record";
; the engine's side is engine_record_pattern, docs/ENGINE.md)
;
; K on the pattern page records into the open pattern at the pattern tempo,
; with REC in the header. K continues playback; D stops it. The border
; is red during recording, and the grid is redrawn afterwards.
; =============================================================================

; K: realtime record, refused if the pattern tempo is too fast for the
; recorder (pattern_page_too_fast). The pattern's step length is stored
; first, so the grid keeps the steps it was recorded on. The take is one
; undo step, until 0 closes it and recording goes on from the step that
; was playing with the next.
pattern_page_record:
        call pattern_page_passes
        call pattern_page_too_fast
        ld hl,pattern_page_too_fast_message
        jp c,help_message
        ld hl,0
        ld (pattern_live_resume_step),hl
        call pattern_page_undo_open
        call grid_mark_step_code        ; part of the first take's undo step
        jr .opened
.take:
        call pattern_page_undo_open
.opened:
        ld hl,(pattern_live_resume_step)
        call grid_step_range            ; (the pattern doesn't change length)
        ld (tracked_start_division_address),hl
        ld hl,0
        ld (record_step_next_division_address),hl
        call pattern_page_passes
        ld a,UI_FLAG_RECORDING
        ld de,pattern_page_record_help
        ld bc,.record
        call pattern_page_engine_run
        ld a,(pattern_live_exit_key)
        cp 'k'
        jp z,pattern_page_live_after_record
        cp '0'
        ret nz
        call page_commit
        jr .take
.record:                                ; HL = the pattern, DE = passes
        call key_wait_release           ; K, or it would stop at once
        ld a,(grid_step_divisions)
        call engine_record_pattern
        call pattern_page_engine_exited
        ld a,(KT_ROW1)
        bit PLAY_STOP_KEY_BIT,a
        ret z                           ; D takes precedence over K
        ld a,(eng_idle)
        or a
        ret z
        ld a,'k'
        ld (pattern_live_exit_key),a
        ret

pattern_page_too_fast_message:
        TEXT " Too fast to record"
        db 0

; No step keys while recording (the engine has no slot for them). 0 commits
; the take so far as one undo step.
pattern_page_record_help:
        TEXT " 1-8 REC  9 ERASE  L/ENTER BPM"
        db STR_NEWLINE
        TEXT " K PLAY  D STOP  0 COMMIT"
        db 0

; Recording's K keeps the saved music state, but closes its undo take.
pattern_page_live_after_record:
        call page_commit
        ld a,(ui_state_flags)
        and UI_FLAG_SYNCRO
        jr nz,.follow
        ld a,ENGINE_RESUME_EXACT
        ld (engine_resume_mode),a
        call pattern_page_undo_open
        ld a,UI_FLAG_PLAYING
        call ui_state_flag_toggle
        call pattern_page_header_draw
        jp pattern_page_live_open.help
.follow:
        ld a,ENGINE_RESUME_FOLLOW
        ld (engine_resume_mode),a
        call pattern_page_passes
        jp pattern_page_play.fixed
