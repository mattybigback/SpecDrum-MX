; =============================================================================
; What the load / save pages share: their layout, the song name filter, asking
; for a voice, and the messages that say what was done.
;
; The machine's files provide the pages themselves, their keys and transfers,
; and load_save_table_text: the table of keys both its pages have.
;
; Every routine may corrupt AF, BC, DE, HL and IX unless its comment says
; otherwise, and keeps IY and the alternate registers.
; =============================================================================

LOAD_SAVE_FILTER_ROW equ 2
LOAD_SAVE_TABLE_ROW equ 14              ; the keys: a heading and 3 rows, then any more
LOAD_SAVE_TABLE_KEYS_COLUMN equ SONG_DETAILS_LABEL_COLUMN + 10

; load_save_draw: HL -> the page's title: what the pages share.
load_save_draw:
        call header_draw
        ld hl,load_save_table_text
        call key_table_and_kit_names_draw
        jp song_line_draw

; load_save_filter_draw: draws the name filter: the name a song is looked for
; by, or "(ANY)" when it starts with a space (then any song matches).
load_save_filter_draw:
        ld hl,load_save_filter_text
        call print_string
        ld hl,load_save_name_filter
        ld a,(hl)
        cp ' '
        ld b,SONG_NAME_LEN
        jp nz,print_characters
        ld hl,load_save_any_song_text
        jp print_string

; The name filter's key (5 characters). ENTER with nothing typed sets it back
; to any song; BREAK leaves it as it was.
load_save_filter_name:
        ld hl,load_save_name_filter
        ld bc,LOAD_SAVE_FILTER_ROW * 256 + SONG_DETAILS_VALUE_COLUMN
        ld e,SONG_NAME_LEN
        call input_name
        jr nc,.done                     ; a name
        or a                            ; A = 0 for ENTER, KEY_BREAK for BREAK
        jr nz,.done                     ; BREAK
        ld a,' '
        ld (load_save_name_filter),a    ; a leading space: any song
.done:  jr load_save_filter_draw

; load_save_voice_input: asks for a voice (1-8) where "KIT" is. A = the
; voice, which is selected (selected_voice_number, shared with the pattern
; page); it stays shown there for the transfer. Carry if cancelled, and then
; "KIT" is drawn again.
load_save_voice_input:
        ld hl,load_save_voice_label
        call print_string
        ld bc,KIT_NAMES_ROW * 256 + SONG_DETAILS_VALUE_COLUMN
        ld de,VOICE_COUNT
        call input_number_from_one
        jr c,load_save_kit_draw
        ld a,l
        ld (selected_voice_number),a
        ret
; load_save_kit_draw: kit_names_draw, keeping AF.
load_save_kit_draw:
        push af
        call kit_names_draw
        pop af
        ret

load_save_filter_text:                  ; then the filter
        db STR_AT, LOAD_SAVE_FILTER_ROW, SONG_DETAILS_LABEL_COLUMN
        TEXT "FILTER   "
        db 0
load_save_any_song_text:                ; brackets can't be typed, so not a name
        TEXT "(ANY)"
        db STR_CLEAR_TO_END, 0
load_save_voice_label:                  ; over "KIT", while a voice is asked for
        db STR_AT, KIT_NAMES_ROW, SONG_DETAILS_LABEL_COLUMN
        TEXT "VOICE"
        db 0

load_save_song_loaded_text:
        TEXT " Song loaded"
        db 0
load_save_song_saved_text:
        TEXT " Song saved"
        db 0
load_save_voice_loaded_text:            ; either side of the voice's number
        TEXT " Voice "
        db 0
        TEXT " loaded"
        db 0
load_save_voice_saved_text:
        TEXT " Voice "
        db 0
        TEXT " saved"
        db 0
load_save_kit_loaded_text:
        TEXT " Kit loaded"
        db 0
load_save_kit_saved_text:
        TEXT " Kit saved"
        db 0

load_save_name_filter: db "     "      ; a leading space: any song
