; =============================================================================
; A pattern's format in words: its step length, steps and beats per bar.
; It draws the pattern grid_open opened (data/grid.asm).
; =============================================================================

; pattern_format_draw: after grid_open, " STEP 1/16 LEN 16 4/4" from the
; print position (or 1/8T for a triplet step), with print_attribute as it
; is. Saves the columns of LEN's value and of the beats per bar, where the
; pattern page asks for theirs, and leaves the print position after it.
pattern_format_draw:
        ld hl,pattern_format_step_text
        call print_string               ; HL = pattern_format_base_texts
        ld a,(grid_step_code)
        ld e,a                          ; kept by print_nth_string
        and 3
        inc a
        call print_nth_string
        bit 2,e                         ; the feel: triplet?
        ld a,'T'
        call nz,print_char
        ld hl,pattern_format_length_text
        call print_string
        ld a,(print_column)
        ld (pattern_format_length_column),a
        ld de,(grid_step_count)
        call print_number_then_string   ; and the space after it
        ld a,(print_column)
        ld (pattern_format_beats_column),a
        ld a,(grid_beats_per_bar)
        ld e,a
        ld d,0
        jp print_number_then_string     ; and "/4"

pattern_format_step_text:
        TEXT " STEP "
        db 0
        ASSERT $ == pattern_format_base_texts   ; pattern_format_draw relies on it
pattern_format_base_texts:              ; by the code's base, 1/4 first
        TEXT "1/4"
        db 0
        TEXT "1/8"
        db 0
        TEXT "1/16"
        db 0
        TEXT "1/32"
        db 0
pattern_format_length_text:
        TEXT " LEN "
        db 0
        TEXT " "                        ; after the length
        db 0
        TEXT "/4"                       ; after the beats per bar
        db 0

pattern_format_length_column: db 0      ; where pattern_format_draw put LEN's value
pattern_format_beats_column: db 0       ; and the beats per bar
