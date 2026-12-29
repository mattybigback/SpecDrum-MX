; =============================================================================
; Playing the pattern page's pattern, and editing it or recording as it plays
;
; The engine takes the drum and step keys itself (engine/live.asm, and
; engine/live_record.asm). Any other
; key the page knows stops it: SPACE for good, ESC and F before they act,
; and the rest pause it: their handler runs, and play goes on from where it
; was. Everything played in between two pauses is one undo step.
; =============================================================================

; K: realtime record on or off. It starts play, or changes over as it goes on.
pattern_page_record:
        call pattern_live_recording_toggle
        ld a,(ui_state_flags)
        and UI_FLAG_PLAYING
        ret nz
        ; fall through

; SPACE: the pattern plays over and over at the pattern tempo.
pattern_page_play:
        ld a,UI_FLAG_PLAYING
        call ui_state_flag_toggle       ; on
        ld a,HELP_LINE_HANDLER
        ld (help_line_content),a
        xor a
        ld (live_resuming),a
.play:  ld a,(help_line_content)
        cp HELP_LINE_MESSAGE            ; a handler's message stays
        call nz,pattern_live_help_show
        call pattern_page_undo_open
        call pattern_live_prepare
        ld a,(edited_pattern_number)
        call engine_live_pattern
        call pattern_live_tidy
        call page_commit                ; what was played in is an undo step
        call pattern_live_command       ; A = the key that stopped it
        cp 'd'                          ; SPACE
        jr z,.stop
        ld c,a
        cp KEY_BREAK
        jr z,.leave
        cp 'f'
        jr z,.leave
        ld a,HELP_LINE_HANDLER
        ld (help_line_content),a        ; a message goes at the next key
        push bc
        call pattern_live_position_save
        pop bc
        call pattern_live_handle
        call page_commit
        ld a,(page_redraw_requested)
        or a
        call nz,page_draw
        call pattern_live_position_restore
        ld a,1
        ld (live_resuming),a
        jr .play

; ESC goes back, F does as it does when nothing plays
.leave: push bc
        call .stop
        pop bc
        ld a,c
        cp KEY_BREAK
        jp z,page_back
        jp pattern_live_handle
.stop:  xor a
        ld (live_resuming),a
        ld a,(live_recording)
        or a
        call nz,pattern_live_recording_toggle
        ld a,UI_FLAG_PLAYING
        call ui_state_flag_toggle       ; off
        call pattern_page_header_draw   ; UP and DOWN may have changed the tempo
        jp key_wait_release             ; a held SPACE would start it again

pattern_live_recording_toggle:
        ld hl,live_recording
        ld a,(hl)
        cpl
        ld (hl),a
        ld a,UI_FLAG_RECORDING
        jp ui_state_flag_toggle

pattern_live_help_show:
        ld hl,pattern_page_live_help
        ld a,(live_recording)
        or a
        jp z,help_show
        ld hl,pattern_page_record_help
        jp help_show

; pattern_live_handle: C = a command: the page's handler for it, if it has one.
pattern_live_handle:
        ld hl,pattern_page_keys
        call page_key_find
        ret nz
        push de
        ld a,c
        ret

; pattern_live_command: A = the command of the key the engine stopped for, as
; the page's key table has it. The key counts as held, for key_wait.
pattern_live_command:
        ld hl,pattern_live_command_masks
        ld de,key_lines
        ld bc,engine_key_lines
.line:  ld a,(bc)
        and (hl)
        ld (de),a
        inc hl
        inc de
        inc c
        ld a,c
        cp low engine_key_lines + KEYBOARD_LINES
        jr nz,.line
        call key_read_lines
        ld (key_held_code),a
        ld h,a
        ld a,c
        ld (key_held_unshifted_code),a
        ld a,h
        jp key_command
pattern_live_command_masks:
        db LIVE_COMMANDS_LINE_0, LIVE_COMMANDS_LINE_1, 1 << SHIFT_BIT, 0, LIVE_COMMANDS_LINE_4
        db LIVE_COMMANDS_LINE_5, LIVE_COMMANDS_LINE_6, LIVE_COMMANDS_LINE_7
        db LIVE_COMMANDS_LINE_8, LIVE_COMMANDS_LINE_9
        ASSERT $ - pattern_live_command_masks == KEYBOARD_LINES

; pattern_live_tidy: after play: finishes the edits under way, gives the
; pattern its step length if it was changed, takes the drum selected last, and
; redraws what the engine may have left half drawn.
pattern_live_tidy:
        call live_finish
        or a
        call nz,.changed
        ld a,(live_drum)
        ld hl,live_drums
        ld bc,LIVE_DRUM_BYTES
        ld d,b
.find:  inc d
        cp (hl)
        add hl,bc                       ; keeps Z
        jr nz,.find
        ld a,d
        ld (selected_voice_number),a
        ld a,(live_highlight_drum)
        or a
        call nz,grid_names_draw
        ld hl,pattern_page_step_keys_text
        jp print_string                 ; without the head
.changed:
        call grid_store_step_code
        ld a,(live_recording)
        or a
        ret z
        jp grid_draw                    ; what recording hadn't drawn yet

; pattern_live_position_save: notes where the next division is, as its place in
; the pattern, and in steps in case the handler changes their length.
pattern_live_position_save:
        ld hl,(live_resume_address)
        ld de,(grid_pattern_address)
        or a
        sbc hl,de
        ld (pattern_live_position),hl
        ld a,(grid_step_divisions)
        ld (pattern_live_step_divisions),a
        ld e,a
        ld d,0
        call divide16
        ld (pattern_live_step),hl
        ld hl,(grid_length_divisions)
        ld (pattern_live_length),hl
        ret

; pattern_live_position_restore: the same division, or if the length or the
; steps have changed, the start of its step, or of the pattern if that has gone.
pattern_live_position_restore:
        ld hl,(pattern_live_length)
        ld de,(grid_length_divisions)
        or a
        sbc hl,de
        jr nz,.changed
        ld a,(pattern_live_step_divisions)
        ld hl,grid_step_divisions
        cp (hl)
        ret z
.changed:
        ld hl,(pattern_live_step)
        ld a,(grid_step_divisions)
        call multiply_hl_a
        ld de,(grid_length_divisions)
        push hl
        or a
        sbc hl,de
        pop hl
        jr c,.store
        ld hl,0
.store: ld (pattern_live_position),hl
        ret

; pattern_live_prepare: fills in the engine's tables for the page shown, the
; selected drum and, if live_resuming, pattern_live_position.
pattern_live_prepare:
        ld a,(selected_voice_number)
        dec a
        add a,a
        add a,a
        add a,low live_drums
        ld l,a
        ld h,high live_drums
        ld e,(hl)
        inc l
        ld d,(hl)
        ld (live_drum),de

        ld hl,(grid_pattern_address)
        ld de,(grid_length_divisions)
        add hl,de
        ld (record_pattern_end),hl
        ld a,(grid_step_divisions)
        ld (record_step_divisions),a
        ld ix,live_head_spans
        ld b,0
        call grid_page_step_number
        ld (record_page_step),hl
        ld a,(grid_step_divisions)
        call multiply_hl_a              ; the divisions before the page
        call pattern_live_silent_spans
        ld de,live_steps + 1
        ld b,0
.step:  push bc
        push de
        call grid_page_step_number
        call grid_step_range            ; HL -> the step, BC = its divisions
        pop de
        jr nc,.there
        ld hl,0                         ; past the end
        ld c,l
.there: ex de,hl
        ld (hl),e
        inc l
        ld (hl),d
        inc l
        ld a,e
        add a,c
        ld (hl),a                       ; the end
        inc l
        inc l                           ; the key's address
        ld a,c
        or a
        jr z,.next
        ld (ix+0),a
        ld a,(hl)
        ld (ix+1),a
        inc ix
        inc ix
.next:  ld a,l
        add a,LIVE_STEP_BYTES - 4       ; the next step's address
        ld e,a
        ld d,h
        pop bc
        inc b
        ld a,b
        cp GRID_STEPS_PER_PAGE
        jr nz,.step
        call grid_page_step_number      ; the next page's first
        ld a,(grid_step_divisions)
        call multiply_hl_a
        ex de,hl
        ld hl,(grid_length_divisions)
        or a
        sbc hl,de
        call nc,pattern_live_silent_spans
        ld a,ixl
        ld (live_head_spans_end_low),a
        ASSERT high live_head_spans == high (live_head_spans + LIVE_HEAD_SPANS_BYTES)

        ld a,(live_resuming)
        or a
        ret z
        ld hl,(pattern_live_position)
        ld de,(grid_pattern_address)
        add hl,de
        ld (live_resume_address),hl
        sbc hl,de                       ; (carry clear)
        jr nz,.playing                  ; the division before the next is playing
        ld hl,(grid_length_divisions)
.playing:
        dec hl
        ld de,live_head_spans
        ld b,0
.span:  ld a,(de)
        ld c,a
        or a
        sbc hl,bc
        jr c,.found
        inc e
        inc e
        jr .span
.found: xor a
        sub l                           ; the divisions left of the span
        ld d,a
        ld (live_resume_span),de        ; and live_resume_left
        ret

; HL = divisions with no step of the page, at IX: spans for them.
pattern_live_silent_spans:
        ld de,LIVE_HEAD_SPAN_MAXIMUM
.span:  ld a,h
        or l
        ret z
        sbc hl,de                       ; (carry clear)
        ld a,e
        jr nc,.store
        add a,l                         ; what was left
        ld hl,0
.store: ld (ix+0),a
        ld (ix+1),0
        inc ix
        inc ix
        or a
        jr .span

pattern_live_position:  dw 0            ; the next division, from the pattern's start
pattern_live_step:      dw 0            ; the step it is in
pattern_live_length:    dw 0            ; the pattern's divisions before a pause
pattern_live_step_divisions: db 0       ; and its step's
