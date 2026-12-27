; =============================================================================
; Pattern page: the grid editor (docs/UI.md, "Pattern page"; KEYMAP.md,
; "Pattern page")
;
; Edits the pattern edited_pattern_number of the current song, a page of 8
; steps at a time (ui/grid.asm draws it). Row 0 is the header, with the
; pattern tempo; row 1 the step length, the length in steps, the beats per
; bar and the page; rows 3-13 the grid, row 14 its step keys; rows 16-19
; the keys the help line has no room for. The help line shows the keys used
; with CS or SS while that shift is held. Every edit is a grid edit
; (data/grid.asm), which leaves the pattern open again; the handler draws
; again what changed.
;
; The page's draw opens the pattern: if it has gone (erased on the file
; page), the draw goes back to the page below at once.
;
; Every routine may corrupt every register but IY (the page manager allows
; a handler that), unless its comment says otherwise. D and K run the
; engine.
; =============================================================================

PATTERN_FORMAT_ROW equ 1
PATTERN_KEY_TABLE_ROW equ 16

page_pattern:
        dw pattern_page_draw
        dw pattern_page_keys
        dw pattern_page_help
        dw pattern_page_drum_select

; pattern_page_show: A = a pattern number of the current song: the pattern
; page shows it from its first page: by going back to the pattern page if
; it is the page below, so there are never two, or by opening it.
pattern_page_show:
        ld (edited_pattern_number),a
        ld hl,STEP_CODE_NOT_SET * 256 + 0
        ld (grid_page_number),hl        ; and pattern_page_refused_step_code
        ld hl,page_pattern
; The pattern and file pages can open one another. Reuse the page below
; when it is the one requested, so BREAK never cycles between the two.
page_open_or_return:
        call page_below_is              ; DE -> the requested descriptor
        jp z,page_back
        ex de,hl
        jp page_open

; pattern_page_draw: the page's draw routine (see ui/pages.asm).
pattern_page_draw:
        call pattern_page_grid_draw
        jp c,page_back                  ; the pattern has gone: the page below
        call grid_names_draw
        ld hl,pattern_page_key_table_text
        call print_string
; pattern_page_header_draw: row 0: the pattern's number, the song's name,
; the pattern tempo and the status.
pattern_page_header_draw:
        ld hl,pattern_page_title
        ld de,(edited_pattern_number)   ; its high byte is always 0
        ld bc,(pattern_tempo_bpm)
        jp header_with_tempo_draw

; ---- key handlers -----------------------------------------------------------

; J: the pattern tempo becomes the song's.
pattern_page_tempo_from_song:
        call current_song_bpm
        ld (pattern_tempo_bpm),hl
        jr pattern_page_header_draw

; The drum routine (1-8): A = the drum: it becomes the selected one, its
; name inverse, before the page manager plays it.
pattern_page_drum_select:
        ld hl,selected_voice_number
        ld b,(hl)
        ld (hl),a
        ld a,b                          ; the drum selected before
        ld e,ATTR_TEXT
        call grid_voice_highlight
        jp grid_selected_voice_highlight

; Q-I: the selected drum on or off on that step of the page (grid_step_toggle);
; nothing past the end.
pattern_page_step_toggle:
        call pattern_page_undo_open
        call grid_step_key_index        ; A = the step on the page
        ld b,a
        push bc
        call grid_page_step_number
        ld a,(selected_voice_number)
        call grid_step_toggle
        pop bc
        ret c                           ; past the end
        jp grid_step_cells_draw

; G and H: the next base (1/4, 1/8, 1/16, 1/32, round again) or the other
; feel, through grid_set_step_code. A refused code is remembered, so the
; next G or H goes on from it, until one succeeds or another pattern opens.
pattern_page_step_base:
        ld bc,1 * 256 + 3               ; the base one on, the feel kept
        jr pattern_page_step_change
pattern_page_step_feel:
        ld bc,4 * 256 + 4               ; the other feel, the base kept
; pattern_page_step_change: B = what is added to the code G or H goes on
; from (the one refused last, or the pattern's), C = the bits of the sum
; that are kept: the rest stay as they were.
pattern_page_step_change:
        push bc
        call pattern_page_undo_open     ; the whole song if the resolution changes
        pop bc
        ld hl,pattern_page_refused_step_code
        ld a,(hl)
        cp STEP_CODE_NOT_SET
        jr nz,.code_known
        ld a,(grid_step_code)
.code_known:
        ld d,a
        add a,b
        xor d
        and c
        xor d
        ld (hl),a
        call grid_set_step_code         ; B = 1 if the resolution was raised
        ld hl,pattern_page_not_possible_message
        jr c,pattern_page_edited        ; the song may have been lowered
        ld a,STEP_CODE_NOT_SET
        ld (pattern_page_refused_step_code),a
        djnz pattern_page_grid_draw     ; B was 0: just draw
        call store_free
        ex de,hl
        ld hl,pattern_page_raised_message
        call help_message_with_number   ; and the memory free
        jr pattern_page_grid_draw

; N: the length in steps, 2 to grid_length_maximum, typed at LEN's value.
; A cut that would lose hits asks first.
pattern_page_length:
        call pattern_page_undo_open
        call grid_length_maximum
        ld e,a
        ld d,0
        ld hl,2
        ld a,(pattern_format_length_column)
        call pattern_page_format_input  ; HL = the steps (at most 32)
        jr c,pattern_page_grid_draw
        push hl
        ld a,l
        call grid_cut_is_empty
        pop de                          ; DE = the steps (Z kept)
        jr z,.set
        push de
        ld hl,pattern_page_shorten_question
        call input_confirm_with_number
        pop de
        jr c,pattern_page_grid_draw     ; kept
.set:   ld a,e
        call grid_set_length
        jr pattern_page_lengthen_edited

; O and P: the page before or after, without going round.
pattern_page_previous:
        ld hl,grid_page_number
        ld a,(hl)
        or a
        ret z
        dec (hl)
        jr pattern_page_turned
pattern_page_next:
        ld hl,grid_page_number
        ld a,(grid_page_count)
        dec a
        cp (hl)
        ret z
        inc (hl)
; pattern_page_turned: after O or P, only the page number and the grid
; change (quick while play is paused).
pattern_page_turned:
        ld bc,(pattern_page_page_position)
        call print_at_text
        call pattern_page_page_number_draw
        jp grid_draw

; CS+9: a step goes in before the step of the page picked with Q-I, or at
; the end for the step after the last.
pattern_page_insert:
        call pattern_page_undo_open
        ld hl,pattern_page_insert_question
        ld de,1                         ; the step after the last too; no A
        call pattern_page_step_ask
        ret c
        call grid_insert_step
pattern_page_lengthen_edited:           ; after an edit that lengthens the pattern
        ld hl,pattern_page_longer_message
pattern_page_edited:                    ; after a grid edit: HL -> its not-possible message
        call c,pattern_page_refused
; pattern_page_grid_draw: opens the pattern again (an edit may have moved
; it) and draws row 1 and the grid, on a page no later than the last.
; Carry, and nothing drawn, if the pattern isn't there.
pattern_page_grid_draw:
        ld a,(edited_pattern_number)
        call grid_open
        ret c
        ld hl,grid_page_number
        ld a,(grid_page_count)
        dec a
        cp (hl)
        jr nc,.page_kept
        ld (hl),a                       ; past the last page: the last
.page_kept:
        ld bc,PATTERN_FORMAT_ROW * 256 + 1
        call clear_rows                 ; B = the row after it, C = 0
        dec b
        call print_at_text
        call pattern_format_draw
        ld hl,pattern_page_page_text
        call print_string               ; " PAGE "
        ld hl,(print_position)
        ld (pattern_page_page_position),hl
        call pattern_page_page_number_draw
        ld bc,(PATTERN_FORMAT_ROW + 1) * 256 + 1
        call clear_rows                 ; a row longer than 32 columns is cut
        jp grid_draw                    ; carry clear

; pattern_page_page_number_draw: "3/4" at the print position (after
; " PAGE "), and a space for a number that got shorter.
pattern_page_page_number_draw:
        ld a,(grid_page_number)
        ld e,a
        inc e
        ld d,0                          ; the page's number from 1
        ld hl,pattern_page_page_number_text
        call print_number_then_string   ; "3/"
        ld a,(grid_page_count)
        ld l,a
        ld h,0
        xor a
        call print_decimal
        ld a,' '
        jp print_char

; CS+0: the step of the page picked with Q-I goes, after a question if it
; holds a drum.
pattern_page_delete:
        call pattern_page_undo_open
        ld hl,pattern_page_delete_question
        ld de,0
        call pattern_page_step_ask
        ret c
        push hl
        call grid_step_range
        call grid_step_voices           ; D, E = the drums in the step
        ld a,d
        or e
        pop de                          ; DE = the step (Z kept)
        jr z,.delete
        push de
        inc de                          ; the step's number from 1
        ld hl,pattern_page_delete_step_question
        call input_confirm_with_number
        pop de
        ret c                           ; kept
.delete:
        ex de,hl
        call grid_delete_step
        ld hl,pattern_page_shorter_message
        jp pattern_page_edited

; B: the beats per bar, 1-32, typed at their value.
pattern_page_beats:
        call pattern_page_undo_open
        ld hl,1
        ld de,MAX_BEATS_PER_BAR
        ld a,(pattern_format_beats_column)
        call pattern_page_format_input
        ld a,l
        call nc,grid_set_beats_per_bar
        jp pattern_page_grid_draw

; pattern_page_format_input: A = a column of row 1, HL = the minimum, DE
; = the maximum: input_number there.
pattern_page_format_input:
        ld c,a
        ld b,PATTERN_FORMAT_ROW
        jp input_number

; A: fill. Asks for the drum (1-8), then Q (every step), W (every beat) or
; E (every bar).
pattern_page_fill:
        call pattern_page_undo_open
        ld hl,pattern_page_fill_drum_question
        call help_show
.drum:  call pattern_page_key_wait
        ret c
        sub '1'
        cp 8
        jr nc,.drum
        inc a
        push af                         ; the drum
        ld e,a
        ld d,0
        ld hl,pattern_page_fill_mode_question
        ld a,HELP_LINE_HANDLER
        call help_line_with_number
.mode:  call pattern_page_key_wait
        jr c,pattern_page_step_ask.done ; which drops the drum
        call grid_step_key_index        ; Q, W, E: GRID_FILL_STEPS, _BEATS, _BARS
        jr c,.mode
        cp GRID_FILL_BARS + 1
        jr nc,.mode
        ld c,a
        pop af
        call grid_fill
        jr pattern_page_ruler_and_cells_draw

; M: the markings hidden or shown.
pattern_page_markings:
        ld hl,grid_markings_hidden
        inc (hl)
        res 1,(hl)                      ; 0 and 1 in turn
        jr pattern_page_ruler_and_cells_draw

; S: SHIFT: the pattern rotates one step left.
pattern_page_shift:
        call pattern_page_undo_open
        call grid_rotate_left
        jr pattern_page_ruler_and_cells_draw

; SS+S: only the selected drum's hits rotate one step left.
pattern_page_drum_shift:
        call pattern_page_undo_open
        ld a,(selected_voice_number)
        call grid_rotate_drum_left
pattern_page_ruler_and_cells_draw:      ; after an edit that moves no step lengths
        jp grid_draw

; pattern_page_step_ask: HL -> a question, E = how many steps after the
; last may be picked (0 or 1), D = 1 if A (all the steps) may be pressed:
; shows the question, then waits for Q-I on a step of the pattern (or that
; many after it); O and P turn the page meanwhile. HL = the step's number,
; or $FFFF for A; carry for BREAK.
pattern_page_step_ask:
        push de
        call help_show
        ld hl,pattern_page_step_ask_footer
        call print_string
.key:   call pattern_page_key_wait
        jr c,.done
        cp 'o'
        jr z,.previous
        cp 'p'
        jr z,.next
        cp 'a'
        jr z,.all
        call grid_step_key_index
        jr c,.key
        ld b,a
        call grid_page_step_number      ; HL = the step
        pop de
        push de
        push hl
        ld hl,(grid_step_count)
        ld d,0
        add hl,de                       ; the steps that may be picked
        pop de
        scf
        sbc hl,de                       ; carry if the step isn't one of them
        ex de,hl
        jr c,.key
.done:  pop de                          ; (pattern_page_fill's BREAK too)
        ret
.previous:
        call pattern_page_previous
        jr .key
.next:  call pattern_page_next
        jr .key
.all:   pop de
        push de
        dec d                           ; (carry kept clear by cp)
        jr nz,.key                      ; not here
        ld hl,$FFFF
        jr .done

; C: copy steps: asks for the first (or A for all) and the last, which may
; be on other pages. They go to the clipboard, which pastes only into this
; pattern (KEYMAP.md, "Pattern page").
pattern_page_copy:
        call pattern_page_copy_ask
        ret c
pattern_page_copied:
        ld de,(clipboard_step_count)
        ld hl,pattern_page_copied_message
        jp help_message_with_number

; X: the same, then the steps' hits cleared (the length stays).
pattern_page_cut:
        call pattern_page_copy_ask
        ret c
        call pattern_page_undo_open     ; after the copy: it may evict undo records
        call grid_mark_step_code        ; the grid keeps its step length
        ld hl,(grid_pattern_address)
        ld de,(clipboard_source_position)
        add hl,de
        call clipboard_length           ; BC, 1 or more
        ld (hl),0
        ld d,h
        ld e,l
        inc de
        dec bc
        ld a,b
        or c
        jr z,.cleared
        ldir
.cleared:
        call pattern_page_copied
        jp grid_draw

; pattern_page_copy_ask: C and X's questions, then the steps copied to the
; clipboard. Carry for BREAK.
pattern_page_copy_ask:
        ld hl,pattern_page_copy_first_question
        ld de,1 * 256 + 0               ; A may be pressed
        call pattern_page_step_ask
        ret c
        ld a,h
        and l
        inc a
        jr nz,.first_picked
        inc hl                          ; A: from step 0
        ld de,(grid_step_count)
        dec de                          ; to the last
        jr .range
.first_picked:
        push hl
        ld hl,pattern_page_copy_last_question
        ld de,0
        call pattern_page_step_ask      ; HL = the last
        pop de                          ; DE = the first
        ret c
        or a
        sbc hl,de
        add hl,de
        jr c,.range                     ; picked backwards: HL is the first
        ex de,hl
.range:                                 ; HL = the first step, DE = the last
        push hl
        push de
        ex de,hl
        or a
        sbc hl,de
        inc hl
        ld (clipboard_step_count),hl
        pop hl                          ; the last
        call grid_step_range            ; DE = its position, BC = its divisions
        ex de,hl
        add hl,bc                       ; the end of the copy
        ex (sp),hl                      ; the first
        call grid_step_range            ; DE = its position
        ld (clipboard_source_position),de
        pop hl
        or a
        sbc hl,de
        ld b,h
        ld c,l                          ; the divisions
        call undo_clipboard_reserve     ; keeps BC
        ld hl,(grid_pattern_address)
        ld de,(clipboard_source_position)
        add hl,de
        ld de,SCRATCH_AREA
        ldir
        ld a,(edited_pattern_number)
        ld (clipboard_pattern_number),a
        ld a,(grid_beat_divisions)
        ld (clipboard_divisions_per_beat),a
        or a
        ret

; V: paste: asks for a step (or the step after the last), and the
; clipboard is written over the pattern from there; the pattern grows if it
; runs past the end. Only the pattern it was copied from, while its song's
; resolution is the same.
pattern_page_paste:
        ld hl,clipboard_pattern_number
        ld a,(edited_pattern_number)
        cp (hl)
        jr nz,.nothing
        inc hl
        ld a,(grid_beat_divisions)
        cp (hl)
        jr z,.ask
.nothing:
        ld hl,pattern_page_nothing_to_paste_message
        jp help_message
.ask:   call pattern_page_undo_open
        ld hl,pattern_page_paste_question
        ld de,1
        call pattern_page_step_ask
        ret c
        call grid_step_range            ; DE = the position
        jr nc,.position
        ld de,(grid_length_divisions)   ; the step after the last: the end
.position:
        push de
        call clipboard_length
        push bc
        ld h,b
        ld l,c
        add hl,de                       ; the end of the paste
        ld de,(grid_length_divisions)
        or a
        sbc hl,de                       ; the divisions it adds
        jr c,.fits
        jr z,.fits
        ld b,h
        ld c,l
        call grid_insert_divisions      ; at the end (DE); carry, reason
        jr nc,.fits
        pop bc
        pop bc
        ld hl,pattern_page_longer_message
        jp pattern_page_edited          ; carry: the refusal
.fits:  ld a,(edited_pattern_number)
        call grid_open                  ; the length may have changed
        call grid_mark_step_code        ; the grid keeps its step length
        pop bc
        pop de
        ld hl,(grid_pattern_address)
        add hl,de
        ex de,hl
        ld hl,SCRATCH_AREA
        ldir
        jp pattern_page_grid_draw

; clipboard_length: BC = the clipboard's bytes. Keeps DE, HL.
clipboard_length:
        push hl
        ld hl,(clipboard_end)
        ld bc,-SCRATCH_AREA
        add hl,bc
        ld b,h
        ld c,l
        pop hl
        ret

; pattern_page_undo_open: undo_open_pattern for the edited pattern, before
; an edit. Keeps AF; corrupts the rest but IY.
pattern_page_undo_open:
        push af
        ld a,(edited_pattern_number)
        call undo_open_pattern
        pop af
        ret

; Z and SS+Z on the pattern and song pages: the current song's last edit
; undone, or the last undone done again, and the page drawn again. The
; pattern page shows the pattern that changed.
page_undo:
        call undo_step
        ld hl,undo_nothing_message
        jr page_undo_done
page_redo:
        call redo_step
        ld hl,redo_nothing_message
page_undo_done:
        jp c,help_message
        ld a,(undo_region_kind)
        cp UNDO_RECORD_PATTERN
        jp nz,page_redraw               ; the pattern page draws the same pattern
        ld a,(undo_region_parameter)
        ld (edited_pattern_number),a
        jp page_redraw

; pattern_page_key_wait: A = the next key; carry if it is BREAK.
pattern_page_key_wait:
        call key_wait
        cp KEY_BREAK + 1                ; key_wait gives no code below BREAK
        ret

; pattern_page_help_follow_shifts: called by key_wait each frame it waits,
; D = the shifts down (key_read). With no other key down and the pattern
; page's own help on the help line, shows the help for the shifts: CS's
; keys (also with both down), SS's, or the page's. A message, a question
; or another page's help stays: which help is up is told from
; help_line_text, so nothing else has to be kept in step with it.
pattern_page_help_follow_shifts:
        ld a,(key_held_unshifted_code)
        ld hl,help_line_content
        ASSERT HELP_LINE_PAGE == 0
        or (hl)
        ret nz
        ld hl,(help_line_text)
        ld bc,-pattern_page_help
        add hl,bc                       ; HL = the text up, from pattern_page_help
        ld a,h
        or a
        ret nz
        ld a,l
        cp pattern_page_shift_helps_end - pattern_page_help
        ret nc                          ; another page's
        ld c,h                          ; 0: the page's help
        dec d
        jp m,.wanted
        ld c,pattern_page_symbol_shift_help - pattern_page_help
        jr z,.wanted
        ld c,pattern_page_caps_shift_help - pattern_page_help
.wanted:
        cp c
        ret z                           ; it is up already
        ld b,h
        ld hl,pattern_page_help
        add hl,bc
        xor a                           ; HELP_LINE_PAGE
        jp help_line_print

; pattern_page_refused: A = the reason an edit was refused, HL -> the
; message for EDIT_NOT_POSSIBLE: shows that, or " No room".
pattern_page_refused:
        cp EDIT_OUT_OF_MEMORY
        jr nz,.message
        ld hl,main_out_of_memory_message
.message:
        jp help_message

; SS+J: the song's tempo becomes the pattern tempo (as passes at the song's
; divisions per beat), and the help line says what the song shows now.
pattern_page_tempo_to_song:
        call undo_open_song_list        ; (the header is kept with it)
        call current_song_ix
        ld hl,(pattern_tempo_bpm)
        call song_tempo_store
        call current_song_bpm
        ex de,hl
        ld hl,pattern_page_song_tempo_message
        jp help_message_with_number

; current_song_bpm: HL = the current song's tempo in BPM, as the
; main page shows it. IX -> the song.
current_song_bpm:
        call current_song_ix            ; HL -> the song too
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)                       ; DE = its passes
        inc hl
        ld a,(hl)                       ; A = its divisions per beat
        ex de,hl
        jp tempo_convert

; D: the pattern plays over and over at the pattern tempo, until D. With
; live editing (ENGINE.md, "Live editing"), 1-8 select a drum and Q-I toggle
; steps as it plays. The pattern's other editing keys pause
; it: the key's handler runs, and play goes on from the step that was
; playing. What changed while playing is one undo step, until 0 closes it
; and opens the next. Too fast a pattern (as for K) or SYNCRO following a
; clock plays without live editing.
pattern_page_play:
        call key_wait_release           ; a held D would stop playback
        call pattern_page_passes        ; HL = the passes
        ld a,(ui_state_flags)
        and UI_FLAG_SYNCRO
        jr nz,.fixed                    ; following a clock: no live editing
        call pattern_page_too_fast
        jr nc,pattern_page_live_from_start
.fixed:
        ld a,UI_FLAG_PLAYING
        ld de,pattern_page_play_fixed_help
        ld bc,engine_play_pattern
; pattern_page_engine_run: play or record, then redraw the editor.
pattern_page_engine_run:
        call pattern_engine_run
        call pattern_page_header_draw
        jp pattern_page_grid_draw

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
        and UI_FLAG_RECORDING
        jr z,.wait
        ld a,(pattern_live_exit_key)
        cp 'k'
        ret z
.wait:
        jp key_wait_release             ; a held D would start playback again

; pattern_page_passes: HL = the pattern tempo as passes at the song's
; divisions per beat.
pattern_page_passes:
        ld hl,(pattern_tempo_bpm)
; pattern_tempo_convert: HL = a tempo in BPM or passes -> the other, at the
; open pattern's divisions per beat (tempo_convert).
pattern_tempo_convert:
        ld a,(grid_beat_divisions)
        jp tempo_convert

; pattern_page_too_fast: HL = the pattern tempo as passes -> carry if it is
; too fast to record or to edit live (under RECORD_MINIMUM_STORED_PASSES
; passes a division: only above 721 BPM at div 32). Keeps HL.
pattern_page_too_fast:
        ld a,l
        cp RECORD_MINIMUM_STORED_PASSES
        ld a,h
        sbc a,0                         ; carry if HL is under it
        ret

; ---- live play --------------------------------------------------

pattern_page_live_from_start:
        ld hl,0
        ld (pattern_live_resume_step),hl
        xor a
        ld (engine_resume_mode),a       ; a fresh start
pattern_page_live_open:
        call pattern_page_undo_open     ; what changes while playing
        ld a,UI_FLAG_PLAYING
        call ui_state_flag_toggle       ; on until play stops
; A pause doesn't tear play down: no wait for the key's
; release (the engine only acts on a new press), the header and help line
; stay, and the music goes on from where it froze when the pattern is
; where it was, else from the start of the step that was playing, with
; the drums still sounding ringing on.
.help:
        call pattern_page_live_help_show
.play:
        call pattern_page_live_prepare
        call pattern_page_passes        ; HL = the passes
        push hl
        ex de,hl
        ld hl,(grid_pattern_address)
        call pattern_page_live_engine
        pop de
        call pattern_page_tempo_take
        ld a,(pattern_live_exit_key)
        or a
        jr z,pattern_page_live_stop     ; the exit key has already been let go
        cp 'd'
        jr z,pattern_page_live_stop
        cp '0'
        jr nz,.not_commit
        call page_commit                ; what was played in is one step
        call pattern_page_undo_open
        jr .exact
.not_commit:
        cp 'o'                          ; paging changes nothing: the
        jr z,.page                      ; session's undo step stays open
        cp 'p'
        jr z,.page
        ld c,a
        ld hl,pattern_page_keys
        call page_key_find              ; DE = its handler
        jr nz,.exact
        ld a,c
        cp 'k'
        jr z,.leave
        cp 'f'
        jr z,.leave
        push de
        call page_commit                ; what was played in is one step
        call pattern_page_layout_kept   ; (notes the layout)
        pop hl
        call jump_to_hl                 ; the paused key's own handling
        call page_commit
        ld a,(page_redraw_requested)
        or a
        call nz,page_draw
        call pattern_page_undo_open
        call pattern_page_layout_kept
        ld a,ENGINE_RESUME_VOICES       ; the pattern moved or changed size
        jr nz,.resume
.exact: ld a,ENGINE_RESUME_EXACT
.resume:
        ld (engine_resume_mode),a
        jr .help

.page:  ld hl,grid_cells_compare        ; O or P: draw only what changes
        ld (hl),h                       ; (not 0)
        call jump_to_hl_page_key
        xor a
        ld (grid_cells_compare),a
        jr .exact
.leave:                                 ; K records, F opens the file page
        push de
        call pattern_page_live_stop
        pop hl
        jp (hl)

; jump_to_hl_page_key: A = 'o' or 'p': that key's page turn.
jump_to_hl_page_key:
        cp 'p'
        jp z,pattern_page_next
        jp pattern_page_previous

; pattern_page_live_stop: play has stopped: the flag off, and the header
; and grid drawn as they now are (a cell the painter was drawing included).
pattern_page_live_stop:
        ld a,UI_FLAG_PLAYING
        call ui_state_flag_toggle       ; off
        call key_wait_release           ; a held D would start playback again
        call pattern_page_header_draw
        jp pattern_page_grid_draw

; pattern_page_tempo_take: DE = the passes play started with: the pattern
; tempo becomes what L and ENTER left it at, and the header shows it.
pattern_page_tempo_take:
        ld hl,(eng_passes)
        scf
        sbc hl,de                       ; eng_passes - 1 is what a song stores
        ret z                           ; so a tempo never drifts by rounding
        add hl,de
        call pattern_tempo_convert
        ld (pattern_tempo_bpm),hl
        jp pattern_page_header_draw

; pattern_page_live_help_show: the live help on the help line, unless it is
; there already or a message is (a pause keeps the message a key left).
pattern_page_live_help_show:
        ld a,(help_line_content)
        cp HELP_LINE_MESSAGE
        ret z
        ld hl,(help_line_text)
        ld de,pattern_page_live_help
        or a
        sbc hl,de
        jr nz,.show
        cp HELP_LINE_HANDLER
        ret z
.show:  ex de,hl
        jp help_show

; pattern_page_layout_kept: Z if the pattern's address, length and step
; length are what the last call found (an edit made in place leaves them),
; and notes them for the next call.
pattern_page_layout_kept:
        ld hl,grid_pattern_address      ; and grid_length_divisions
        ld de,pattern_page_layout_noted
        ld bc,4 * 256 + 0               ; C = the differences
        call .bytes
        ld hl,grid_step_divisions
        inc b
        call .bytes
        ld a,c
        or a
        ret
.bytes: ld a,(de)
        xor (hl)
        or c
        ld c,a
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        djnz .bytes
        ret

; pattern_page_live_engine: HL = the pattern, DE = the passes: live play,
; then what pattern_page_live_resume needs to go on.
pattern_page_live_engine:
        ld a,(grid_step_divisions)
        call engine_live_pattern
        ld a,(live_edit_made)
        or a
        call nz,grid_mark_step_code     ; as a stopped edit stores it
        ld hl,live_remaining            ; a toggle off left half done
        ld b,(hl)
        inc b
        ld hl,(live_edit_address)
        ld a,(live_clear_mask)
        ld c,a
        ld a,(live_clear_code)
        ld d,a
        jr .clear_next
.clear:
        ld a,(hl)
        and c
        cp d
        jr nz,.kept
        xor (hl)                        ; the drum goes from this division
        ld (hl),a
.kept:
        inc hl
.clear_next:
        djnz .clear
        ld a,(live_drum_or_code)        ; the drum 1-8 selected last
        ld hl,voice_division_codes
        ld bc,8
        cpir
        ld a,8
        sub c
        ld (selected_voice_number),a
        ld bc,GRID_STEP_KEYS_ROW * 256 + 0
        ld e,32
        ld a,ATTR_TEXT
        call fill_attributes            ; the play head goes
        call pattern_page_names_highlight ; one the engine was moving
        ld a,(live_paint_request)
        or a
        call nz,pattern_page_painted_step_draw ; a cell it was drawing
; pattern_page_engine_exited: after live play or recording: the exit key
; in pattern_live_exit_key (D from the engine's scan, other keys from the
; keyboard), and the step that was playing in
; pattern_live_resume_step (kept if no step had started).
pattern_page_engine_exited:
        ld a,(KT_ROW1)
        bit PLAY_STOP_KEY_BIT,a
        ld a,'d'
        call nz,key_read
        ld (pattern_live_exit_key),a
        ld hl,(record_step_next_division_address) ; one past its first division
        ld a,h
        or l
        ret z
        dec hl
        ld de,(grid_pattern_address)
        or a
        sbc hl,de
        ld a,(grid_step_divisions)
        ld e,a
        ld d,0
        call divide16
        ld (pattern_live_resume_step),hl
        ret

; pattern_page_names_highlight: every drum's name as normal, the selected
; drum's inverse.
pattern_page_names_highlight:
        ld d,VOICE_COUNT
.name:  ld a,d
        ld e,ATTR_TEXT
        push de
        call grid_voice_highlight
        pop de
        dec d
        jr nz,.name
        jp grid_selected_voice_highlight

; pattern_page_painted_step_draw: the cells of the step the painter was
; drawing (live_paint_step: its live_step_table entry, whose last byte is
; its left column).
pattern_page_painted_step_draw:
        ld hl,(live_paint_step)
        ld de,4
        add hl,de
        ld a,(hl)
        sub GRID_FIRST_DIVIDER_COLUMN + 1
        ld b,-1
.step:  inc b
        sub GRID_COLUMNS_PER_STEP
        jr nc,.step
        jp grid_step_cells_draw

; pattern_page_live_prepare: the engine's live tables and operands for the
; selected drum, the page shown and pattern_live_resume_step.
pattern_page_live_prepare:
        ld a,(selected_voice_number)
        add a,low voice_division_codes - 1
        ld l,a
        ld h,high voice_division_codes
        ld a,(hl)
        ld (live_drum_or_code),a
        ld a,l
        add a,voice_channel_masks - voice_division_codes
        ld l,a
        ld a,(hl)
        ld (live_drum_and_mask),a
; live_step_table: per step key, in the latches' bit order (Q W E R T,
; then I U Y), its step's first division (high byte 0 if past the end),
; the drums of its later divisions, how many there are and its column.
        ld b,0                          ; the step on the page
.step:
        call live_step_entry_address
        push hl
        pop ix
        ld a,b
        add a,a
        add a,b
        add a,GRID_FIRST_DIVIDER_COLUMN + 1
        ld (ix+4),a
        push bc
        call grid_page_step_number
        call grid_step_range            ; HL -> it, BC = its divisions
        jr nc,.present
        ld h,0
.present:
        ld (ix+0),l
        ld (ix+1),h
        jr c,.next
        call grid_step_voices           ; E = the drums after its first division
        ld (ix+2),e
        dec c
        ld (ix+3),c
.next:
        pop bc
        inc b
        bit 3,b
        jr z,.step
; The play head: off when a step lasts under 16 passes, so that it never
; lags: only 1-division steps under 16.
        ld a,(grid_step_divisions)
        dec a
        jr nz,.head_shown
        call pattern_page_passes
        ld a,l
        cp 15
        ld a,h
        sbc a,0
        ld hl,3 * 256 + 0               ; head_wrap_cell 3, the cells in ROM
        ld b,l
        jr c,.head_cells
.head_shown:
        ld a,(grid_step_count)
        call pattern_page_head_cell
        ld h,a                          ; one past the last step
        xor a
        call pattern_page_head_cell
        ld l,a                          ; the first
        ld a,(pattern_live_resume_step)
        dec a
        call pattern_page_head_cell
        ld b,a                          ; the step before the first to play
.head_cells:
        ld a,b
        ld (live_head_cell),a
        ld a,h
        ld (head_wrap_cell),a
        ld a,l
        ld (head_first_cell),a
; Where play starts: the step that was playing, or the first if it has gone.
        ld hl,(pattern_live_resume_step)
        call grid_step_range
        jr nc,.start
        ld hl,0
        ld (pattern_live_resume_step),hl
        ld hl,(grid_pattern_address)
.start:
        ld (tracked_start_division_address),hl
        ld hl,0
        ld (record_step_next_division_address),hl ; no step started yet
        ret

; pattern_page_head_cell: A = the low byte of a step's number -> A = its
; play head cell (ENGINE.md, "The play head"). Keeps BC, HL.
pattern_page_head_cell:
        ld e,a
        add a,a
        add a,e                         ; 3 x the step
        ld e,a
        ld a,(grid_page_number)
        add a,a
        add a,a
        add a,a
        ld d,a
        add a,a
        add a,d                         ; 24 x the page
        cpl
        inc a
        add a,e
        add a,HEAD_FIRST_CELL
        ret

pattern_live_resume_step: dw 0          ; the step live play goes on from
pattern_live_exit_key:  db 0            ; the key down when it stopped
        ASSERT grid_length_divisions == grid_pattern_address + 2
pattern_page_layout_noted: ds 5         ; pattern_page_layout_kept's
pattern_page_page_position: dw 0        ; where the page's number is on the format row

pattern_page_keys:
        PAGE_KEY 'q', pattern_page_step_toggle
        PAGE_KEY 'w', pattern_page_step_toggle
        PAGE_KEY 'e', pattern_page_step_toggle
        PAGE_KEY 'r', pattern_page_step_toggle
        PAGE_KEY 't', pattern_page_step_toggle
        PAGE_KEY 'y', pattern_page_step_toggle
        PAGE_KEY 'u', pattern_page_step_toggle
        PAGE_KEY 'i', pattern_page_step_toggle
        PAGE_KEY 'o', pattern_page_previous
        PAGE_KEY 'p', pattern_page_next
        PAGE_KEY 'g', pattern_page_step_base
        PAGE_KEY 'h', pattern_page_step_feel
        PAGE_KEY 'm', pattern_page_markings
        PAGE_KEY 'j', pattern_page_tempo_from_song
        PAGE_KEY 'j' + KEY_SYMBOL_SHIFT, pattern_page_tempo_to_song
        PAGE_KEY 'n', pattern_page_length
        PAGE_KEY 'b', pattern_page_beats
        PAGE_KEY 'a', pattern_page_fill
        PAGE_KEY 's', pattern_page_shift
        PAGE_KEY 's' + KEY_SYMBOL_SHIFT, pattern_page_drum_shift
        PAGE_KEY KEY_INSERT, pattern_page_insert
        PAGE_KEY KEY_DELETE, pattern_page_delete
        PAGE_KEY 'z', page_undo
        PAGE_KEY 'z' + KEY_SYMBOL_SHIFT, page_redo
        PAGE_KEY 'c', pattern_page_copy
        PAGE_KEY 'x', pattern_page_cut
        PAGE_KEY 'v', pattern_page_paste
        PAGE_KEY 'k', pattern_page_record
        PAGE_KEY 'd', pattern_page_play
        PAGE_KEY 'f', pattern_page_file
        db KEY_NONE

pattern_page_title:
        TEXT " PAT "
        db 0
        TEXT " "                        ; after the number
        db 0
pattern_page_page_text:
        TEXT " PAGE "
        db 0
pattern_page_page_number_text:
        TEXT "/"
        db 0

; The step keys under the step cells, then the keys the help line has no
; room for, two to a row from column 1 (each row starts with a space in
; column 0)
pattern_page_key_table_text:
        db STR_AT, GRID_STEP_KEYS_ROW, GRID_FIRST_DIVIDER_COLUMN + 1
        TEXT "Q  W  E  R  T  Y  U  I"
        db STR_AT, PATTERN_KEY_TABLE_ROW, 1
        TEXT "G/H  STEP/FEEL  N    LENGTH"
        db STR_NEWLINE
        TEXT " B    BEATS/BAR  A    FILL"
        db STR_NEWLINE
        TEXT " J    BPM=SONG   M    MARKS"
        db STR_NEWLINE
        TEXT " Z    UNDO       C/X/V CLIPBOARD"
        db STR_AT, PATTERN_KEY_TABLE_ROW + 4, 0
        TEXT " CS/SS MORE"
        db 0

; S is here because the help line always says what S does on the page
; (KEYMAP.md, "Pattern page"); G/H and the rest are in the key table. The two
; after it take its place while SS or CS is held: the three stay together
; (pattern_page_help_follow_shifts).
pattern_page_help:
        TEXT " 1-8 DRUM  O/P PAGE  SPACE BACK"
        db STR_NEWLINE
        TEXT " S SHIFT  D PLAY  K REC  F FILE"
        db 0
pattern_page_symbol_shift_help:
        TEXT " SS+S SHIFT DRUM  SS+Z REDO"
        db STR_NEWLINE
        TEXT " SS+J SONG=BPM"
        db 0
pattern_page_caps_shift_help:
        TEXT " CS+9 INSERT  CS+0 DELETE"
        db STR_NEWLINE
        TEXT " SPACE BACK"
        db 0
pattern_page_shift_helps_end:
        ASSERT pattern_page_shift_helps_end - pattern_page_help < 256

; Questions and messages; the pairs go either side of a number
pattern_page_live_help:
        TEXT " 1-8 DRUM  O/P PAGE"
        db STR_NEWLINE
        TEXT " L/ENTER BPM  D STOP"
        db 0
pattern_page_play_fixed_help:
        TEXT " L/ENTER BPM-/+"
        db STR_NEWLINE
        TEXT " D STOP   NO LIVE EDITS"
        db 0
pattern_page_fill_drum_question:
        TEXT " FILL DRUM? 1-8"
        db STR_NEWLINE
        TEXT " BREAK CANCEL"
        db 0
pattern_page_fill_mode_question:
        TEXT " FILL "
        db 0
        TEXT ": Q STEPS  W BEATS"
        db STR_NEWLINE
        TEXT " E BARS  BREAK CANCEL"
        db 0
pattern_page_insert_question:
        TEXT " INSERT BEFORE STEP? Q-I"
        db 0
pattern_page_delete_question:
        TEXT " DELETE STEP? Q-I"
        db 0
pattern_page_copy_first_question:
        TEXT " FROM STEP? Q-I  A ALL"
        db 0
pattern_page_copy_last_question:
        TEXT " TO STEP? Q-I"
        db 0
pattern_page_paste_question:
        TEXT " PASTE AT STEP? Q-I"
        db 0
pattern_page_step_ask_footer:           ; under every step question
        db STR_NEWLINE
        TEXT " O/P PAGE  BREAK CANCEL"
        db 0
pattern_page_copied_message:
        TEXT " Steps copied: "
        db 0, 0
pattern_page_nothing_to_paste_message:
        TEXT " Nothing to paste"
        db 0
pattern_page_delete_step_question:
        TEXT " Delete step "
        db 0
        TEXT "? Y/N"
        db 0
pattern_page_shorten_question:
        TEXT " Shorten to "
        db 0
        TEXT " steps? Y/N"
        db 0
pattern_page_not_possible_message:
        TEXT " Not possible in this song"
        db 0
pattern_page_raised_message:
        TEXT " Song resolution raised"
        db STR_NEWLINE
        TEXT " "
        db 0
        TEXT " bytes free"
        db 0
pattern_page_longer_message:
        TEXT " The pattern can't be longer"
        db 0
pattern_page_shorter_message:
        TEXT " The pattern can't be shorter"
        db 0
undo_nothing_message:
        TEXT " Nothing to undo"
        db 0
redo_nothing_message:
        TEXT " Nothing to redo"
        db 0
undo_too_big_message:
        TEXT " Too big to undo"
        db 0
pattern_page_song_tempo_message:
        TEXT " Song tempo: "
        db 0
        TEXT " BPM"
        db 0

edited_pattern_number:  dw 1            ; the pattern the page edits: a byte, and 0 for ld de
grid_page_number:       db 0            ; the page of 8 steps, from 0 (ui/grid.asm draws it)
pattern_page_refused_step_code: db STEP_CODE_NOT_SET   ; the code G or H was refused last
; The clipboard: divisions of one pattern, from SCRATCH_AREA up to
; clipboard_end. Replacement clears it. Paste requires the same pattern
; number and divisions per beat.
clipboard_pattern_number: db 0          ; 0: empty
clipboard_divisions_per_beat: db 0
clipboard_step_count:   dw 0            ; the steps the last copy took
clipboard_source_position: dw 0         ; where it began in the pattern
        ASSERT pattern_page_refused_step_code == grid_page_number + 1   ; pattern_page_show sets both
