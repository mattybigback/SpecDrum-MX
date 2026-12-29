; =============================================================================
; The Spectrum's half of the pattern page (common/pages/pattern.asm): its keys,
; the help that names them, and playing the pattern. Recording is
; pattern_record.asm.
; =============================================================================

PATTERN_KEY_TABLE_ROW equ 16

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

; HL = stored passes. Seed the step tracker for the saved next division.
pattern_page_seed_fixed_position:
        push hl                         ; stored passes
        ld hl,(resume_division_address)
        call pattern_page_take_step
        ld a,e
        or a
        ld l,1                          ; offset zero: next division begins a step
        jr z,.position
        ld a,c
        sub e
        inc a
        ld l,a
.position:
        ld h,0
        ld (resume_step_position),hl
        pop hl
        inc hl                          ; passes as played
        ld a,e
        call multiply_hl_a
        ld b,3                          ; passes to eight-pass superframes
.shift:
        srl c
        rr h
        rr l
        djnz .shift
        ld (resume_step_elapsed),hl
        ret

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
        jp nz,pattern_page_play_fixed   ; following a clock: no live editing
        call pattern_page_too_fast
        jp c,pattern_page_play_fixed
        ; fall through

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
        jr z,.record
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
.record:
        ld a,UI_FLAG_PLAYING
        call ui_state_flag_toggle
        jp pattern_page_record_from_live
.leave:                                 ; F opens the file page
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

; pattern_page_tempo_take: pattern_tempo_take, and the header shows a new tempo.
pattern_page_tempo_take:
        call pattern_tempo_take
        ret z
        jp pattern_page_header_draw

; pattern_tempo_take: DE = the passes play started with: the pattern tempo
; becomes what L and ENTER left it at. Z if they didn't change it.
pattern_tempo_take:
        ld hl,(eng_passes)
        scf
        sbc hl,de                       ; eng_passes - 1 is what a song stores
        ret z                           ; so a tempo never drifts by rounding
        add hl,de
        call pattern_tempo_convert
        ld (pattern_tempo_bpm),hl
        ld a,h
        or l                            ; NZ: a tempo is at least 1 BPM
        ret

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
        ld a,(live_elapsed_step)
        ld hl,resume_step_counter
        cp (hl)
        jr z,.elapsed
        ld hl,1                         ; track saw a boundary after the clock slot
        ld (resume_step_elapsed),hl
.elapsed:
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
; HL = division address. Keep the step number and return the remainder in DE.
pattern_page_take_step:
        ld de,(grid_pattern_address)
        or a
        sbc hl,de
        ld a,(grid_step_divisions)
        ld e,a
        ld d,0
        call divide16
        ld (pattern_live_resume_step),hl
        ret

pattern_page_record_exact:
        ld a,ENGINE_RESUME_EXACT
        ld (engine_resume_mode),a
        jp pattern_page_record.enter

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
        sub e
        cpl                             ; 3 x the step - 24 x the page - 1
        add a,HEAD_FIRST_CELL + 1
        ret

pattern_live_resume_step: dw 0          ; the step live play goes on from
pattern_live_exit_key:  db 0            ; the key down when it stopped
        ASSERT grid_length_divisions == grid_pattern_address + 2
pattern_page_layout_noted: ds 5         ; pattern_page_layout_kept's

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
        TEXT " L/ENTER BPM  D STOP  K REC"
        db 0
pattern_page_play_fixed_help:
        TEXT " L/ENTER BPM-/+"
        db STR_NEWLINE
        TEXT " D STOP  K REC  NO LIVE EDITS"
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
pattern_page_step_ask_footer:           ; under every step question
        db STR_NEWLINE
        TEXT " O/P PAGE  BREAK CANCEL"
        db 0

; Two texts of the main page, here because low memory is nearly full
; help_playing_text: the help line while a song or pattern plays (D)
help_playing_text:
        TEXT " L/ENTER BPM-/+"
        db STR_NEWLINE
        TEXT " D STOP"
        db 0
main_machine_48k:
        db STR_AT, 0, MAIN_MACHINE_COLUMN
        TEXT "48K"
        db 0
