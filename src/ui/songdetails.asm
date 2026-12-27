; Song details, kit names and the selected voice, shared by the pages.
SONG_DETAILS_LABEL_COLUMN equ 6
SONG_DETAILS_VALUE_COLUMN equ 15
SONG_LINE_ROW   equ 1
KIT_NAMES_ROW   equ 8
KIT_NAMES_LEFT_COLUMN equ 7
KIT_NAMES_RIGHT_COLUMN equ 18
VOICE_COUNT     equ 8

; NZ and IX -> song, or Z when empty.
song_line_draw:
        ld hl,song_line_text
        call print_string
        call current_song_ix
        jr c,.empty
        ld hl,song_name
        ld b,SONG_NAME_LEN
        call print_characters
        or 1
        ret
.empty: ld hl,song_line_empty_text
        jp print_string

; key_table_and_kit_names_draw: HL -> the page's table of keys (a string):
; prints it, then kit_names_draw.
key_table_and_kit_names_draw:
        call print_string
; kit_names_draw: draws "KIT" (its row cleared to the end) and, under it,
; the kit's 8 voice names, each after its number: voices 1-4 on the left,
; 5-8 on the right.
kit_names_draw:
        ld hl,kit_names_label
        call print_string
        ld hl,kit_names                 ; the names, one after the other
        ld c,KIT_NAMES_LEFT_COLUMN
        ld d,'1'                        ; D = the voice's number, a digit
.column:
        ld e,KIT_NAMES_ROW + 1          ; E = its row
.voice: ld b,e
        call print_at
        ld a,d
        call print_char                 ; its number
        ld a,' '
        call print_char
        ld b,VOICE_NAME_LEN
        call print_characters           ; and its name; keeps C, DE
        inc d
        inc e
        ld a,e
        cp KIT_NAMES_ROW + 5
        jr c,.voice
        ld c,KIT_NAMES_RIGHT_COLUMN     ; voices 5-8 on the same rows
        ld a,d
        cp '1' + VOICE_COUNT
        jr c,.column
        ret
        ASSERT VOICE_COUNT == 8         ; two columns of 4

; voice_preview: A = voice 1-8: plays it without a key held down. (Nothing
; calls it: pitch tuning would, docs/DESIGN_128K.md.)
voice_preview:
        add a,(low voice_division_codes) - 1
        ld l,a
        ld h,high voice_division_codes
        ld a,(hl)
        jp engine_preview_voice

; The voice (1-8) the pattern page edits, and the one V or SS+V asked for on
; the tape and SD card pages. The high byte stays 0.
selected_voice_number: dw 1

song_line_text:
        db STR_AT, SONG_LINE_ROW, SONG_DETAILS_LABEL_COLUMN   ; over other labels too
        TEXT "SONG     "
        db STR_CLEAR_TO_END, STR_AT, SONG_LINE_ROW, SONG_DETAILS_VALUE_COLUMN, 0
        ASSERT SONG_DETAILS_LABEL_COLUMN + 9 == SONG_DETAILS_VALUE_COLUMN   ; the label is 9 wide
song_line_empty_text:                   ; (EMPTY) can't be a name: brackets can't be typed
        TEXT "(EMPTY)"
        db STR_CLEAR_TO_END, 0
kit_names_label:                        ; over anything asked for on its row
        db STR_AT, KIT_NAMES_ROW, SONG_DETAILS_LABEL_COLUMN
        TEXT "KIT"
        db STR_CLEAR_TO_END, 0
