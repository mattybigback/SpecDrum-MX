; =============================================================================
; The disc browser (docs/KEYMAP.md): SpecDrum MX's SD browser, for a disc, which has no folders.
;
; It draws on rows 3-21 of the disc page, and is open for one kind of file:
; songs (.MXS), kits (.MXK) or drums (.MXD) for the voice the page asked for.
; It lists the files of that kind (for a drum, those as long as the voice);
; RETURN loads one and S saves one.
;
; The names come from the firmware's catalogue, whose text is read as it is
; printed (storage_text_output): each file shows as an 8-character name, a dot
; and the extension, and "free" ends a catalogue that could be read.
; =============================================================================

BROWSER_TITLE_ROW equ 3
BROWSER_LIST_ROW equ 5
BROWSER_LIST_ROWS equ 13
BROWSER_PROMPT_ROW equ BROWSER_LIST_ROW + BROWSER_LIST_ROWS + 1
BROWSER_PROMPT_COLUMN equ 10
FILE_NAME_LENGTH equ 8                  ; without the extension
DISC_NAMES      equ $FE00               ; the unshown end of the screen's last block
CATALOGUE_BUFFER_SHOWN equ DISC_NAMES - SCREEN_BUFFER
DISC_NAMES_MAXIMUM equ 64               ; a disc's directory holds no more
TXT_WIN_ENABLE  equ $BB66
CATALOGUE_WINDOW_RIGHT equ 19
CATALOGUE_WINDOW_BYTES equ FILE_NAME_LENGTH + 4
        ASSERT DISC_NAMES_MAXIMUM * FILE_NAME_LENGTH <= $200
        ASSERT FILE_NAME_LENGTH <= INPUT_NAME_LENGTH_MAX

; disc_catalogue_character: A = a character the firmware printed.
disc_catalogue_character:
        ld c,a
        ld a,(catalogue_reading)
        or a
        ret z
        ld hl,catalogue_window + 1
        ld de,catalogue_window
        push bc
        ld bc,CATALOGUE_WINDOW_BYTES - 1
        ldir
        pop bc
        ld a,c
        ld (de),a                       ; DE -> the window's last
        ld hl,catalogue_window + FILE_NAME_LENGTH
        ld de,catalogue_end_text
        call .four_match
        jr nz,.file
        ld a,1
        ld (catalogue_complete),a
        ret
.file:  ld hl,catalogue_window + FILE_NAME_LENGTH
        ld a,(hl)
        cp '.'
        ret nz
        inc hl
        push hl
        ld a,(browser_kind)
        ld c,a
        call file_extension
        ex de,hl
        pop hl
        ld b,3
        call .match
        ret nz
        ld hl,disc_names_count
        ld a,(hl)
        cp DISC_NAMES_MAXIMUM
        ret nc
        inc (hl)
        call disc_name_address          ; A = its number
        ex de,hl
        ld hl,catalogue_window
        ld bc,FILE_NAME_LENGTH
        ldir
        ret
; .four_match, .match: Z if the 4 (or B) bytes at HL are those at DE
.four_match:
        ld b,4
.match: ld a,(de)
        cp (hl)
        ret nz
        inc de
        inc hl
        djnz .match
        ret

; disc_name_address: A = a name's number -> HL -> it. Keeps A.
disc_name_address:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,DISC_NAMES
        add hl,de
        ret
        ASSERT FILE_NAME_LENGTH == 8

; disc_catalogue_read: the names of browser_kind's files. Carry if the disc
; couldn't be read.
;
; AMSDOS reads the catalogue's buffer back with its own ROM in the way of the
; screen, so this buffer can't be the screen's. It is the kit's first 2 KB,
; kept for the while in the screen: in the part of its last block that shows,
; and in the engine's slot table, as the names go in the part that doesn't. A
; load from tape writes over the names, one from disc doesn't.
disc_catalogue_read:
        xor a
        ld (disc_names_count),a
        ld (catalogue_complete),a
        inc a
        ld (catalogue_reading),a
        ld hl,KIT_BASE
        ld de,SCREEN_BUFFER
        ld bc,CATALOGUE_BUFFER_SHOWN
        ldir
        ld de,slot_table
        ld bc,FIRMWARE_BUFFER_BYTES - CATALOGUE_BUFFER_SHOWN
        ASSERT FIRMWARE_BUFFER_BYTES - CATALOGUE_BUFFER_SHOWN <= SLOT_TABLE_BYTES
        ldir
        ld hl,0                         ; a text window 20 columns wide, so the
        ld de,CATALOGUE_WINDOW_RIGHT * 256 + 24 ; names are listed one a line,
        call TXT_WIN_ENABLE             ; in order
        ld de,KIT_BASE
        call CAS_CATALOG
        ld hl,SCREEN_BUFFER
        ld de,KIT_BASE
        ld bc,CATALOGUE_BUFFER_SHOWN
        ldir
        ld hl,slot_table
        ld bc,FIRMWARE_BUFFER_BYTES - CATALOGUE_BUFFER_SHOWN
        ldir
        xor a
        ld (catalogue_reading),a
        ld a,(catalogue_complete)
        cp 1                            ; carry if 0
        ret c
        ld a,(browser_kind)
        cp FILE_DRUM
        ccf
        ret nc
        ; fall through

; Only the drums that fit the voice: those of its length stay in the list.
disc_drums_filter:
        xor a
        ld (drums_looked_at_count),a
        ld (drums_kept_count),a
.next:  ld a,(drums_looked_at_count)
        ld hl,disc_names_count
        cp (hl)
        jr nc,.done
        inc a
        ld (drums_looked_at_count),a
        dec a
        call disc_name_address
        push hl
        ld bc,FILE_NAME_LENGTH * 256 + FILE_DRUM
        call file_name_make
        ld b,a
        call file_open_to_load
        or a
        jr nz,.passed_over
        call CAS_IN_ABANDON
        call voice_sample               ; DE = its length
        ld hl,DRUM_HEADER_BYTES
        add hl,de
        ld de,(file_length)
        sbc hl,de                       ; (carry clear)
        jr nz,.passed_over
        ld a,(drums_kept_count)
        call disc_name_address
        inc a
        ld (drums_kept_count),a
        ex de,hl
        pop hl
        ld bc,FILE_NAME_LENGTH
        ldir
        jr .next
.passed_over:
        pop hl
        jr .next
.done:  ld a,(drums_kept_count)
        ld (disc_names_count),a
        or a                            ; no carry
        ret

; ---- the browser ------------------------------------------------------------

; disc_browse: A = a kind. Returns when a file has been loaded or saved, or on
; ESC, having said what happened.
disc_browse:
        ld (browser_kind),a
        ld a,STORAGE_DISC
        call storage_select
        call disc_catalogue_read
        jr c,.unreadable
        call storage_screen_redraw
        xor a
.select:                                ; A = the file to select
        ld (browser_selected),a
        call browser_draw
.key:   ld a,'>'
        call browser_marker_draw
        ld hl,browser_help_text
        call help_show
        call key_wait
        cp KEY_BREAK
        jp z,storage_screen_redraw
        push af
        ld a,' '
        call browser_marker_draw
        pop af
        cp KEY_ENTER
        jp z,browser_load
        cp 's'
        jp z,browser_save
        ld hl,browser_selected
        cp KEY_UP
        jr z,.up
        cp KEY_DOWN
        jr nz,.key
        ld a,(hl)
        inc a
        ld hl,disc_names_count
        cp (hl)
        jr nc,.key
        jr .moved
.up:    ld a,(hl)
        or a
        jr z,.key
        dec a
.moved: ld (browser_selected),a
        call browser_page_start         ; A = the first of its page
        ld hl,browser_first
        cp (hl)
        jr z,.key                       ; the same page
        call browser_draw
        jr .key
.unreadable:
        ld a,STORAGE_FAILED
        ld hl,load_save_no_text
        jp storage_report

; browser_page_start: A = the first file on the selected one's page.
browser_page_start:
        ld a,(browser_selected)
.page:  cp BROWSER_LIST_ROWS
        jr c,.found
        sub BROWSER_LIST_ROWS
        jr .page
.found: ld b,a
        ld a,(browser_selected)
        sub b
        ret

; browser_marker_draw: A = '>' or ' ', by the selected file.
browser_marker_draw:
        ld e,a
        ld a,(disc_names_count)
        or a
        ret z
        ld a,(browser_selected)
        ld hl,browser_first
        sub (hl)
        add a,BROWSER_LIST_ROW
        ld b,a
        ld c,1
        call print_at_text
        ld a,e
        jp print_char

browser_draw:
        call browser_page_start
        ld (browser_first),a
        ld bc,BROWSER_TITLE_ROW * 256 + HELP_LINE_ROW - BROWSER_TITLE_ROW
        call clear_rows
        ld bc,BROWSER_TITLE_ROW * 256 + 1
        call print_at_text
        ld a,(browser_kind)
        inc a
        ld hl,browser_titles
        call print_nth_string
        ld a,(browser_kind)
        cp FILE_DRUM
        jr nz,.titled
        ld a,(selected_voice_number)
        call voice_name_ptr
        ld b,VOICE_NAME_LEN
        call print_characters
.titled:
        ld a,(disc_names_count)
        or a
        jr z,.none
        ld hl,browser_first
        sub (hl)
        cp BROWSER_LIST_ROWS
        jr c,.rows
        ld a,BROWSER_LIST_ROWS
.rows:  ld b,a                          ; how many rows
        ld a,(hl)
        call disc_name_address          ; HL -> the first of the page
        ld e,b
        ld bc,BROWSER_LIST_ROW * 256 + 3
.row:   call print_at
        push bc
        ld b,FILE_NAME_LENGTH
        call print_characters           ; keeps E
        pop bc
        inc b
        dec e
        jr nz,.row
        ret
.none:  ld bc,BROWSER_LIST_ROW * 256 + 3
        call print_at
        ld hl,browser_none_text
        jp print_string

browser_load:
        ld a,(disc_names_count)
        or a
        jp z,disc_browse.key
        ld hl,browser_loading_text
        call help_show
        ld a,(browser_selected)
        call disc_name_address
        ld b,FILE_NAME_LENGTH
        ld a,(browser_kind)
        ld c,a
        call file_name_make
        ld b,a
        call file_open_to_load
        or a
        jr nz,.report
        xor a
        ld (song_load_filtered),a
        inc a
        ld (song_load_exact_length),a
        ld a,(browser_kind)
        call file_load
        push af
        call CAS_IN_ABANDON
        pop af
.report:
        ld hl,browser_loaded_texts
        jp browser_report

browser_save:
        ld a,(browser_kind)
        or a
        jr nz,.ask
        call current_song_ix
        jr nc,.ask
        call storage_screen_redraw
        ld hl,browser_nothing_text
        jp help_message
.ask:   ld bc,BROWSER_PROMPT_ROW * 256 + 1
        call print_at_text
        ld hl,browser_name_text
        call print_string
        ld hl,browser_name
        ld bc,BROWSER_PROMPT_ROW * 256 + BROWSER_PROMPT_COLUMN
        ld e,FILE_NAME_LENGTH
        call input_name
        jr c,.cancelled
        ld hl,browser_name              ; up to the padding, and no other dots
        ld b,FILE_NAME_LENGTH
.character:
        ld a,(hl)
        cp ' '
        jr z,.ended
        cp '.'
        jr nz,.next
        ld (hl),'-'
.next:  inc hl
        djnz .character
.ended: ld a,FILE_NAME_LENGTH
        sub b
        jr z,.ask                       ; it starts with a space
        ld b,a
        ld hl,browser_name
        ld a,(browser_kind)
        ld c,a
        call file_name_make
        ld (browser_name_bytes),a
        ld b,a
        call file_open_to_load          ; is there one already?
        or a
        jr nz,.write
        call CAS_IN_ABANDON
        ld hl,browser_exists_text
        call help_show
        call key_wait
        jr .ask
.write: ld hl,browser_saving_text
        call help_show
        ld a,(browser_name_bytes)
        ld b,a
        ld a,(browser_kind)
        cp FILE_KIT
        jr z,.kit
        jr nc,.drum
        call song_save
        jr .written
.kit:   call kit_save
        jr .written
.drum:  call drum_save
.written:
        ld hl,browser_saved_texts
        jr browser_report
.cancelled:
        ld a,(browser_selected)
        jp disc_browse.select

; browser_report: A = a status, HL -> three strings, the kinds' messages.
browser_report:
        push af
        ld a,(browser_kind)
        or a
        jr z,.found
        ld b,a
.skip:  ld a,(hl)
        inc hl
        or a
        jr nz,.skip
        djnz .skip
.found: pop af
        jp storage_report

browser_titles:
        TEXT "SONGS"
        db 0
        TEXT "KITS"
        db 0
        TEXT "DRUMS FOR "
        db 0
browser_loaded_texts:
        TEXT " Song loaded"
        db 0
        TEXT " Kit loaded"
        db 0
        TEXT " Drum loaded"
        db 0
browser_saved_texts:
        TEXT " Song saved"
        db 0
        TEXT " Kit saved"
        db 0
        TEXT " Drum saved"
        db 0
browser_help_text:
        TEXT " UP/DOWN MOVE  RETURN LOAD"
        db STR_NEWLINE
        TEXT " S SAVE  ESC BACK"
        db 0
browser_loading_text:
        TEXT " Loading"
        db 0
browser_saving_text:
        TEXT " Saving"
        db 0
browser_nothing_text:
        TEXT " Nothing to save"
        db 0
browser_exists_text:
        TEXT " That file exists"
        db 0
browser_name_text:
        TEXT "Name"
        db STR_CLEAR_TO_END, 0
browser_none_text:
        TEXT "(NONE)"
        db 0
catalogue_end_text: db "free"

browser_kind:   db 0                    ; FILE_...
browser_selected: db 0                  ; the file's number in the list
browser_first:  db 0                    ; the first on the page shown
browser_name:   ds FILE_NAME_LENGTH
browser_name_bytes: db 0                ; the length of the file name a save makes
drums_looked_at_count: db 0             ; disc_drums_filter's
drums_kept_count: db 0
disc_names_count: db 0
catalogue_reading: db 0                 ; not 0: what is printed is a catalogue
catalogue_complete: db 0
catalogue_window: ds CATALOGUE_WINDOW_BYTES  ; the last characters printed
