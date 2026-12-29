; =============================================================================
; The pattern page: the grid editor
;
; Edits the pattern edited_pattern_number of the current song, a page of 8
; steps at a time. Row 0 is the header, with the pattern tempo; row 1 the step
; length, the length in steps, the beats per bar and the page; rows 3-13 the
; grid, row 14 its step keys; below them the keys the help line has no room
; for. Every edit is a grid edit (data/grid.asm), which leaves the pattern open
; again; the handler draws again what changed.
;
; The page's draw opens the pattern: if it has gone (erased on the file page),
; the draw goes back to the page below at once.
;
; The machine's files provide page_pattern's keys and help, the grid's drawing
; (grid_draw, grid_step_cells_draw, grid_names_draw and the two highlights),
; playing the pattern, pattern_page_key_table_text, and the questions that name
; keys: pattern_page_fill_drum_question, pattern_page_fill_mode_question (two
; strings) and pattern_page_step_ask_footer.
;
; Every routine may corrupt every register but IY (the page manager allows a
; handler that), unless its comment says otherwise.
; =============================================================================

PATTERN_FORMAT_ROW equ 1

page_pattern:
        dw pattern_page_draw
        dw pattern_page_keys
        dw pattern_page_help
        dw pattern_page_drum_select

; pattern_page_show: A = a pattern number of the current song: the pattern
; page shows it from its first page: by going back to the pattern page if it is
; the page below, so there are never two, or by opening it.
pattern_page_show:
        ld (edited_pattern_number),a
        ld hl,STEP_CODE_NOT_SET * 256 + 0
        ld (grid_page_number),hl        ; and pattern_page_refused_step_code
        ld hl,page_pattern
        jp page_open_or_return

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

; The insert key: a step goes in before the step of the page picked with Q-I, or at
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
        jr pattern_page_grid_draw
pattern_page_engine_redraw:
        call pattern_page_header_draw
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

; The delete key: the step of the page picked with Q-I goes, after a question if it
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

; S: the pattern rotates one step left.
pattern_page_shift:
        call pattern_page_undo_open
        call grid_rotate_left
        jr pattern_page_ruler_and_cells_draw

; The shift key's second function: only the selected drum's hits rotate one step left.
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

; pattern_page_key_wait: A = the next key, as the pages take it; carry if it
; is KEY_BREAK.
pattern_page_key_wait:
        call key_wait
        KEY_COMMAND
        cp KEY_BREAK + 1                ; key_wait gives no code below KEY_BREAK
        ret

; The tempo key's second function: the song's tempo becomes the pattern tempo (as passes at the song's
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
undo_too_big_message:
        TEXT " Too big to undo"
        db 0
pattern_page_song_tempo_message:
        TEXT " Song tempo: "
        db 0
        TEXT " BPM"
        db 0

pattern_page_page_position: dw 0        ; where the page's number is on the format row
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
