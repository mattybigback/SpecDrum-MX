; =============================================================================
; Help line and header status (docs/UI.md, "Help line and header")
;
; Rows 22-23 are the help line. What it shows is in help_line_content:
;   HELP_LINE_PAGE      the page's own help (put there by the page manager)
;   HELP_LINE_HANDLER   help a key's handler put there (help_show), such as
;                       an input's keys: the page manager puts the page's
;                       help back when the handler returns
;   HELP_LINE_MESSAGE   a message (help_message): it stays until the next
;                       key, and through a page redraw
;
; ui_state_flags and pattern_tempo_bpm are settings for the whole program.
;
; Every routine may corrupt AF, BC, DE and HL unless its comment says
; otherwise, and keeps IX, IY and the alternate registers.
; =============================================================================

UI_FLAG_RECORDING equ 1                 ; realtime record is on
UI_FLAG_PLAYING equ 2                   ; the engine is playing
UI_FLAG_SYNCRO  equ 4                   ; SYNCRO is on
UI_FLAG_FIXED_PATTERN equ 8             ; playback on the pattern page without edits

HELP_LINE_PAGE  equ 0
HELP_LINE_HANDLER equ 1
HELP_LINE_MESSAGE equ 2

HELP_LINE_ROW   equ 22
HEADER_STATUS_COLUMN equ 27
HEADER_STATUS_WIDTH equ 5
HEADER_TEMPO_COLUMN equ 19              ; the BPM, right-aligned in 3 columns
HEADER_TEMPO_WIDTH equ 3

PATTERN_TEMPO_START_BPM equ 125

; help_message: HL -> string. Shows it on the help line as help_show does,
; as a message: the page manager puts the page's help back at the next key.
help_message:
        ld a,HELP_LINE_MESSAGE
        jr help_line_print

; help_line_with_number: A = what it is (HELP_LINE_...), HL -> two
; strings, one after the other, DE = a number: shows the first string on
; the help line as help_line_print does, then the number and the second
; string after it, as in " Erase pattern 3? Y/N".
; help_message_with_number: the same, as a message (HELP_LINE_MESSAGE).
help_message_with_number:
        ld a,HELP_LINE_MESSAGE
help_line_with_number:
        push de
        call help_line_print
        pop de
        jp print_number_then_string

; help_show: HL -> string. Clears rows 22-23 and prints it from row 22,
; column 0 with ATTR_TEXT (STR_NEWLINE goes on to row 23). The page manager
; puts the page's help back when the current key's handler returns. On
; return the print position is after the string.
help_show:
        ld a,HELP_LINE_HANDLER
; help_line_print: HL -> string, A = what it is (HELP_LINE_...).
help_line_print:
        ld (help_line_content),a
        ld (help_line_text),hl
        push hl
        ld bc,HELP_LINE_ROW * 256 + 2
        call clear_rows                 ; C = 0: column 0
        ld b,HELP_LINE_ROW
        call print_at_text
        pop hl
        jp print_string

; header_with_tempo_draw: HL -> two strings, the title and what follows the
; number (" PAT ", " "), DE = the number (0 for the song), BC = a tempo in BPM: row 0 shows
; the title, the number, then the current song's name, the tempo
; right-aligned in columns 19-21 and " BPM", and header_status_draw's
; status. Prints over what is there: the title and name stay the same
; while the page is up, and the tempo is always 3 columns wide.
header_with_tempo_draw:
        push bc
        ld bc,0
        call print_at_text              ; keeps DE, HL
        ld a,d
        or e
        jr z,.song
        call print_string_with_number
        jr .name
.song:  call print_string
.name:  ld hl,song_name
        ld b,SONG_NAME_LEN
        call print_characters
        ld bc,0 * 256 + HEADER_TEMPO_COLUMN
        call print_at
        pop hl
        ld a,HEADER_TEMPO_WIDTH
        call print_decimal
        ld hl,header_tempo_text
        call print_string
        jr header_status_draw

; header_draw: HL -> the page's title, a string: printed from the print
; position, then header_status_draw. Call it first in a page's draw
; routine, which starts at row 0, column 0 with ATTR_TEXT.
header_draw:
        call print_string
; header_status_draw: columns 27-31 of row 0 show " REC", " PLAY", " SYNC"
; or nothing, from ui_state_flags: the first of recording, playing and
; SYNCRO that is on. Leaves print_attribute ATTR_TEXT.
header_status_draw:
        ld bc,0 * 256 + HEADER_STATUS_COLUMN
        call print_at_text
        ld a,(ui_state_flags)
        or UI_FLAG_SYNCRO * 2           ; past the flags: the blank text
        ld hl,header_status_texts - HEADER_STATUS_WIDTH
        ld de,HEADER_STATUS_WIDTH
.find:  add hl,de
        rrca                            ; the flags in the texts' order
        jr nc,.find
        ld b,e
        jp print_characters

header_tempo_text:
        TEXT " BPM"
        db 0

; help_playing_text: the help line while a song or pattern plays (D)
help_playing_text:
        TEXT " L/ENTER BPM-/+"
        db STR_NEWLINE
        TEXT " D STOP"
        db 0

header_status_texts:                    ; in the order of the flag bits
        db " REC "
        db " PLAY"
        db " SYNC"
        db "     "

ui_state_flags: db 0                    ; UI_FLAG_...
pattern_tempo_bpm: dw PATTERN_TEMPO_START_BPM   ; the pattern page's tempo
help_line_content: db HELP_LINE_PAGE    ; HELP_LINE_...
help_line_text: dw 0                    ; the string it shows
