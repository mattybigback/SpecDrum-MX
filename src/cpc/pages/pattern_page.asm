; =============================================================================
; The CPC's half of the pattern page (src/common/pages/pattern.asm): its keys
; (docs/KEYMAP.md), the help that names them, and playing the pattern
; =============================================================================

        INCLUDE "common/ui/grid_marks.asm"
        INCLUDE "cpc/ui/grid.asm"
        INCLUDE "common/pages/pattern.asm"

PATTERN_KEY_TABLE_ROW equ 16

        INCLUDE "cpc/pages/pattern_live.asm"

; The up and down keys: the drum above or below the selected one, if any.
pattern_page_drum_up:
        ld a,(selected_voice_number)
        dec a
        ret z
        jp pattern_page_drum_select
pattern_page_drum_down:
        ld a,(selected_voice_number)
        inc a
        cp 9
        ret z
        jp pattern_page_drum_select

pattern_page_keys:
        PAGE_KEY 'q', pattern_page_step_toggle
        PAGE_KEY 'w', pattern_page_step_toggle
        PAGE_KEY 'e', pattern_page_step_toggle
        PAGE_KEY 'r', pattern_page_step_toggle
        PAGE_KEY 't', pattern_page_step_toggle
        PAGE_KEY 'y', pattern_page_step_toggle
        PAGE_KEY 'u', pattern_page_step_toggle
        PAGE_KEY 'i', pattern_page_step_toggle
        PAGE_KEY 'o', pattern_page_previous     ; LEFT
        PAGE_KEY 'p', pattern_page_next         ; RIGHT
        PAGE_KEY KEY_UP, pattern_page_drum_up
        PAGE_KEY KEY_DOWN, pattern_page_drum_down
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
        PAGE_KEY 'd', pattern_page_play         ; SPACE
        PAGE_KEY 'f', pattern_page_file
        db KEY_NONE

; pattern_page_help_follow_shifts: called by key_wait each time it waits, D = 0
; unless SHIFT is down. With no other key down and the pattern page's own help
; on the help line, shows the help for SHIFT's keys while it is held, then the
; page's again. A message, a question or another page's help stays.
pattern_page_help_follow_shifts:
        ld a,(key_held_unshifted_code)
        ld hl,help_line_content
        ASSERT HELP_LINE_PAGE == 0
        or (hl)
        ret nz
        ld bc,pattern_page_help         ; the help that has to be up
        ld hl,pattern_page_shift_help   ; and the one to change it for
        or d                            ; A was 0
        jr nz,.change
        push hl
        ld h,b
        ld l,c
        pop bc
.change:
        ld a,(help_line_text)
        cp c
        ret nz
        ld a,(help_line_text + 1)
        cp b
        ret nz
        xor a                           ; HELP_LINE_PAGE
        jp help_line_print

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

; The keys the help line has no room for, then the step keys under the step
; cells
pattern_page_key_table_text:
        db STR_AT, PATTERN_KEY_TABLE_ROW, 1
        TEXT "G/H  STEP/FEEL  N    LENGTH"
        db STR_AT, PATTERN_KEY_TABLE_ROW + 1, 1
        TEXT "B    BEATS/BAR  A    FILL"
        db STR_AT, PATTERN_KEY_TABLE_ROW + 2, 1
        TEXT "J    BPM=SONG   M    MARKS"
        db STR_AT, PATTERN_KEY_TABLE_ROW + 3, 1
        TEXT "Z    UNDO       C/X/V CLIP"
        db STR_AT, PATTERN_KEY_TABLE_ROW + 4, 1
        TEXT "DEL  DELETE     S    SHIFT"
        db STR_AT, PATTERN_KEY_TABLE_ROW + 5, 1
        TEXT "SHIFT MORE"
pattern_page_step_keys_text:
        db STR_AT, GRID_STEP_KEYS_ROW, GRID_FIRST_DIVIDER_COLUMN + 1
        TEXT "Q  W  E  R  T  Y  U  I"
        db 0

pattern_page_live_help:
        TEXT " 1-8 DRUM  Q-I STEP  0 COMMIT"
        db STR_NEWLINE
        TEXT " SPACE STOP  UP/DOWN TEMPO"
        db 0
pattern_page_record_help:
        TEXT " 1-8 DRUM  9 ERASE  0 COMMIT"
        db STR_NEWLINE
        TEXT " K PLAY  SPACE STOP"
        db 0
; The page's own help, then the help while SHIFT is held
; (pattern_page_help_follow_shifts).
pattern_page_help:
        TEXT " 1-8 DRUM  ARROWS DRUM/PAGE"
        db STR_NEWLINE
        TEXT " SPACE PLAY  K REC  F FILE"
        db 0
pattern_page_shift_help:
        TEXT " SHIFT+ S SHIFT DRUM  Z REDO"
        db STR_NEWLINE
        TEXT " J SONG=BPM  DEL INSERT"
        db 0

; Questions
pattern_page_fill_drum_question:
        TEXT " FILL DRUM? 1-8"
        db STR_NEWLINE
        TEXT " ESC CANCEL"
        db 0
pattern_page_fill_mode_question:
        TEXT " FILL "
        db 0
        TEXT ": Q STEPS  W BEATS"
        db STR_NEWLINE
        TEXT " E BARS  ESC CANCEL"
        db 0
pattern_page_step_ask_footer:           ; under every step question
        db STR_NEWLINE
        TEXT " ARROWS PAGE  ESC CANCEL"
        db 0
