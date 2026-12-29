; =============================================================================
; SD browser (docs/KEYMAP.md, "SD browser")
;
; Assembled for SD_BROWSER_BASE, saved as MXSD.BIN for the folder MX is started from and
; loaded by io/sdloader.asm. It draws on rows 8-23: the rows above hold it.
; It calls the program's own routines at their addresses, so it works only
; with the build it was made with; the loader checks that.
;
; It is open for one purpose, sd_purpose: songs (.MXS), kits (.MXK) or drums
; (.MXD) for the voice the SD card page asked for. It lists directories and the
; files of that kind; S saves that kind. The drums listed are those as long
; as the voice's.
;
; The current directory is read again for each page of names and for each
; file opened: only one entry is ever kept, whatever the directory's size.
; esxDOS 0.9.0 gives long names even when short ones are asked for, so
; an entry has room for 65 characters.
;
; esxDOS calls corrupt AF, BC, DE, HL and IX, and keep IY and interrupts.
; =============================================================================

SD_LIST_ROW     equ SD_BROWSER_ROWS + 2
SD_LIST_ROWS    equ 11
SD_PROMPT_ROW   equ SD_LIST_ROW + SD_LIST_ROWS  ; 21
SD_NAME_COLUMNS equ 29
SD_ENTRY_BYTES  equ 1 + 66 + 8          ; attribute, name and 0, date, length
SD_CHUNK_BYTES  equ 256
SD_FILE_NAME_LENGTH equ 8               ; without the extension
        ASSERT SD_FILE_NAME_LENGTH <= INPUT_NAME_LENGTH_MAX

; A drum file: HDR_DRUM, the voice's name, its samples' length, the samples.
HDR_DRUM        equ 'd'
DRUM_HDR_LENGTH_OFFSET equ 1 + VOICE_NAME_LEN
DRUM_HDR_LEN    equ DRUM_HDR_LENGTH_OFFSET + 2
        ASSERT DRUM_HDR_LEN <= KIT_HDR_LEN      ; sd_item_header holds either

DIRECTORY_ATTRIBUTE_BIT equ 4
DIRECTORY_HIDDEN_ATTRIBUTES equ $0E     ; hidden, system, volume name

        ORG SD_BROWSER_BASE
sd_browser:
        ld (sd_browser_stack),sp        ; for sd_directory_failed
        ld a,(sd_purpose)
        ld e,a
        add a,a
        add a,e
        ld e,a
        ld d,0
        ld hl,sd_extensions
        add hl,de
        ld (sd_extension),hl
sd_directory_show:
        ld hl,0
        ld (sd_page_first_entry),hl
        xor a
sd_page_show:                           ; A = the entry of the page to select
        ld (sd_selected_row),a
        call sd_page_draw
sd_key:
        call sd_marker_draw
        ld hl,sd_help
        call help_show
        call key_wait
        cp KEY_SPACE
        ret z
        cp KEY_BREAK
        ret z
        push af
        ld b,' '                        ; the marker goes
        call sd_marker_draw_character
        pop af
        cp KEY_ENTER
        jp z,sd_entry_open
        cp 's'
        jp z,sd_save
        ld hl,sd_selected_row
        cp 'o'
        jr z,.up
        cp 'p'
        jr nz,sd_key
        ld a,(sd_rows_shown)            ; down
        inc (hl)
        cp (hl)
        jr nz,sd_key
        cp SD_LIST_ROWS
        jr nz,.stay                     ; a short page: the last entry
        ld hl,(sd_page_first_entry)
        ld de,SD_LIST_ROWS
        add hl,de
        call sd_entry_find              ; is there an entry on the next page?
        jr c,.none
        ld hl,(sd_page_first_entry)
        ld de,SD_LIST_ROWS
        add hl,de
        ld (sd_page_first_entry),hl
        xor a
        jr sd_page_show
.none:  ld hl,sd_selected_row
.stay:  dec (hl)
        jr sd_key
.up:    ld a,(hl)
        or a
        jr z,.page_up
        dec (hl)
        jr sd_key
.page_up:
        ld hl,(sd_page_first_entry)
        ld de,SD_LIST_ROWS
        sbc hl,de                       ; (carry clear)
        jr c,sd_key                     ; the first page
        ld (sd_page_first_entry),hl
        ld a,SD_LIST_ROWS - 1
        jr sd_page_show

; ---- the list ---------------------------------------------------------------

sd_marker_draw:
        ld b,'>'
sd_marker_draw_character:               ; B = '>' or ' '
        ld a,(sd_rows_shown)
        or a
        ret z                           ; nothing listed
        push bc
        ld a,(sd_selected_row)
        add a,SD_LIST_ROW
        ld b,a
        ld c,1
        call print_at_text
        pop af
        jp print_char

; sd_page_draw: the directory's path and the page of entries from
; sd_page_first_entry. sd_rows_shown = how many there are.
sd_page_draw:
        ld bc,SD_BROWSER_ROWS * 256 + HELP_LINE_ROW - SD_BROWSER_ROWS
        call clear_rows
        ld bc,SD_BROWSER_ROWS * 256 + 1
        call print_at_text
        ld a,(sd_purpose)
        inc a
        ld hl,sd_titles
        call print_nth_string
        ld a,(sd_purpose)
        cp SD_PURPOSE_DRUM
        jr nz,.path
        call sd_voice_name
        ld b,VOICE_NAME_LEN
        call print_characters
.path:  ld bc,(SD_BROWSER_ROWS + 1) * 256 + 1
        call print_at
        ld a,ESXDOS_DEFAULT_DRIVE
        ld ix,sd_chunk
        rst $08
        db ESXDOS_GET_DIRECTORY
        ld hl,sd_chunk
        call nc,sd_name_draw
        xor a
        ld (sd_rows_shown),a
        call sd_directory_open
        ld hl,(sd_page_first_entry)
        call sd_entries_skip
.row:   jr c,.done
        ld hl,sd_rows_shown
        ld a,(hl)
        cp SD_LIST_ROWS
        jr z,.done
        inc (hl)
        add a,SD_LIST_ROW
        ld b,a
        ld c,2
        call print_at_text
        ld a,(sd_entry_is_file)
        or a
        ld a,'/'                        ; before a directory's name
        jr z,.kind
        ld a,' '
.kind:  call print_char
        ld hl,sd_entry_name
        call sd_name_draw
        call sd_entry_next
        jr .row
.done:  jr sd_directory_close

; sd_name_draw: HL -> text ending with 0: prints its first SD_NAME_COLUMNS.
sd_name_draw:
        ld c,SD_NAME_COLUMNS
.character:
        ld a,(hl)
        or a
        ret z
        ld b,1
        call print_characters           ; keeps C
        dec c
        jr nz,.character
        ret

; sd_entry_find: HL = an entry's number in the directory: reads it into
; sd_entry. Carry if there isn't one.
sd_entry_find:
        push hl
        call sd_directory_open
        pop hl
        call sd_entries_skip
        push af
        call sd_directory_close
        pop af
        ret

; sd_directory_open, and sd_entry_next below, don't return if the card
; can't be read: see sd_directory_failed.
sd_directory_open:
        ld a,ESXDOS_DEFAULT_DRIVE
        ld b,0
        ld ix,sd_this_directory
        rst $08
        db ESXDOS_OPEN_DIRECTORY
        jr c,sd_directory_failed
        ld (sd_directory_handle),a
        ret

; The browser ends with a message. The next visit starts from the root: the
; card may have been changed for one without the current directory.
sd_directory_read_failed:
        call sd_directory_close
sd_directory_failed:
        ld sp,(sd_browser_stack)
        ld a,ESXDOS_DEFAULT_DRIVE
        ld ix,sd_root_directory
        rst $08
        db ESXDOS_CHANGE_DIRECTORY
        jp sd_failed

sd_directory_close:
        ld a,(sd_directory_handle)
        rst $08
        db ESXDOS_CLOSE
        ret

; sd_entries_skip: reads HL entries, then the one after them. Carry if the
; directory ends first.
sd_entries_skip:
        push hl
        call sd_entry_next
        pop hl
        ret c
        ld a,h
        or l
        dec hl
        jr nz,sd_entries_skip
        ret

; sd_entry_next: the next directory, or file of the purpose's kind, goes into
; sd_entry, and sd_entry_is_file and sd_file_length are set. Carry at the end
; of the directory.
sd_entry_next:
        ld a,(sd_directory_handle)
        ld ix,sd_entry
        rst $08
        db ESXDOS_READ_DIRECTORY
        jr c,sd_directory_read_failed
        or a
        scf
        ret z
        ld a,(sd_entry)
        ld c,a
        and DIRECTORY_HIDDEN_ATTRIBUTES
        jr nz,sd_entry_next
        ld hl,sd_entry_name
        bit DIRECTORY_ATTRIBUTE_BIT,c
        jr z,.file
        ld a,(hl)                       ; "." is where we are
        cp '.'
        inc hl
        ld a,(hl)
        ld hl,sd_entry_is_file
        ld (hl),0
        jr nz,.accepted
        or a
        jr z,sd_entry_next
.accepted:
        or a
        ret
.file:  xor a                           ; HL -> the 0 after the name
        ld b,a
        ld c,a
        cpir
        ld a,-6
        cp c                            ; BC = minus the name's length and 1
        jr c,sd_entry_next              ; under 5: no name and extension
        push hl
        ld bc,4                         ; past the date
        add hl,bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (sd_file_length),de
        ld a,(hl)
        inc hl
        or (hl)
        pop hl
        jr nz,sd_entry_next             ; 64K or more
        ld de,-5
        add hl,de
        ld a,(hl)
        cp '.'
        jr nz,sd_entry_next
        ld de,(sd_extension)
        ld b,3
.compare:
        inc hl
        ld a,(de)
        inc de
        xor (hl)
        and $DF                         ; in either case
        jr nz,sd_entry_next
        djnz .compare
        ld a,(sd_purpose)
        cp SD_PURPOSE_DRUM
        jr nz,.listed
        call sd_voice_sample            ; DE = the voice's length
        ld hl,(sd_file_length)
        sbc hl,de                       ; (carry clear)
        ld de,DRUM_HDR_LEN
        sbc hl,de                       ; (a borrow leaves HL far from 0)
        jr nz,sd_entry_next
.listed:
        ld a,1
        ld (sd_entry_is_file),a
        or a
        ret

; ---- opening an entry -------------------------------------------------------

sd_entry_open:
        ld a,(sd_rows_shown)
        or a
        jp z,sd_key
        ld hl,(sd_page_first_entry)
        ld a,(sd_selected_row)
        ld e,a
        ld d,0
        add hl,de
        call sd_entry_find
        jr c,sd_failed
        ld ix,sd_entry_name
        ld b,ESXDOS_MODE_READ
        ld a,(sd_entry_is_file)
        or a
        ld a,ESXDOS_DEFAULT_DRIVE
        jr nz,.file
        rst $08
        db ESXDOS_CHANGE_DIRECTORY
        jr c,sd_failed
        jp sd_directory_show
.file:  rst $08
        db ESXDOS_OPEN
        jr c,sd_failed
        ld (sd_file_handle),a
        ld hl,.loaded
        push hl
        ld a,(sd_purpose)
        dec a
        jp m,sd_song_load
        jr z,sd_kit_load
        jp sd_drum_load
.loaded:
        push hl
        call sd_file_close
        pop hl
        jp help_message                 ; HL -> what happened; back to the page

sd_failed:
        ld hl,sd_error_message
        jp help_message

sd_file_close:
        ld a,(sd_file_handle)
        rst $08
        db ESXDOS_CLOSE
        ret

; The loads: the file is open and its length is in sd_file_length. They
; return HL -> a message.

sd_song_load:
        ld hl,(sd_file_length)
        ld de,10
        or a
        sbc hl,de
        jr c,sd_wrong_file              ; shorter than a header
        push hl
        ld hl,song_header
        call sd_read
        pop hl
        jr c,sd_read_failed
        ld a,(song_header)
        cp HDR_SONG
        jr nz,sd_wrong_file             ; (carry clear if not)
        ld de,(song_header + 3)
        sbc hl,de
        jr nz,sd_wrong_file
        ld a,d
        or e
        jr z,sd_wrong_file
        ld hl,SONG_STORE_SIZE
        sbc hl,de
        ld hl,main_out_of_memory_message
        ret c
        push de
        call store_init                 ; empty until the song is checked
        pop de
        push de
        ld hl,SONG_STORE
        call sd_block_read
        pop bc
        jr c,sd_read_failed
        ld ix,SONG_STORE
        ld hl,(song_header + 1)
        call song_check
        jr c,sd_wrong_file
        ld (song_end_address),de
        call song_rebase_from_header
        ld hl,song_header + 5
        call song_name_copy
        ld hl,load_save_song_loaded_text
        ret

sd_wrong_file:
        ld hl,sd_wrong_file_message
        ret
sd_read_failed:
        ld hl,sd_error_message
        ret

sd_kit_load:
        ld hl,(sd_file_length)
        ld de,KIT_HDR_LEN + KIT_SIZE
        or a
        sbc hl,de
        jr nz,sd_wrong_file
        ld hl,sd_item_header
        ld de,KIT_HDR_LEN
        call sd_read
        jr c,sd_read_failed
        ld a,(sd_item_header)
        cp HDR_KIT
        jr nz,sd_wrong_file
        ld hl,KIT_BASE
        ld de,KIT_SIZE
        call sd_samples_read
        ret c
        ld de,kit_names
        ld bc,KIT_HDR_LEN - 1
        ld hl,sd_item_header + 1
        ldir
        ld hl,load_save_kit_loaded_text
        ret

; The voice takes the name in the file, whatever the file is called.
sd_drum_load:
        ld hl,sd_item_header
        ld de,DRUM_HDR_LEN
        call sd_read
        jr c,sd_read_failed
        ld a,(sd_item_header)
        cp HDR_DRUM
        jr nz,sd_wrong_file
        call sd_voice_sample
        push hl
        ld hl,(sd_item_header + DRUM_HDR_LENGTH_OFFSET)
        sbc hl,de                       ; (carry clear)
        pop hl
        jr nz,sd_wrong_file
        call sd_samples_read
        ret c
        call sd_voice_name
        ex de,hl
        ld hl,sd_item_header + 1
        ld bc,VOICE_NAME_LEN
        ldir
        ld hl,sd_drum_loaded_message
        ret

; sd_samples_read: sd_block_read for samples. If it failed, carry and HL ->
; a message, which says if some had been loaded by then.
sd_samples_read:
        push hl
        call sd_block_read
        pop hl
        ret nc
        or a
        sbc hl,de
        scf
        ld hl,sd_error_message
        ret z
        ld hl,sd_partly_loaded_message
        ret

; sd_voice_name: HL -> the selected voice's name.
sd_voice_name:
        ld a,(selected_voice_number)
        jp voice_name_ptr

; sd_voice_sample: HL -> the selected voice's sample, DE = its length. Carry
; clear.
sd_voice_sample:
        ld a,(selected_voice_number)
        call voice_info
        inc hl
        ld a,(hl)
        inc hl
        ld d,(hl)
        ld h,a
        xor a
        ld l,a
        ld e,a
        ret

; ---- saving -----------------------------------------------------------------

sd_save:
        ld a,(sd_purpose)
        or a
        jr nz,.ask_name
        call current_song_ix
        ld hl,load_save_nothing_message
        jp z,help_message
.ask_name:
        ld hl,sd_name_prompt
        call print_string
        ld hl,sd_entry_name
        ld bc,SD_PROMPT_ROW * 256 + 10
        ld e,SD_FILE_NAME_LENGTH
        call input_name
        jp c,sd_redraw
        ld hl,sd_entry_name             ; up to the padding; no other dots
        ld b,SD_FILE_NAME_LENGTH
.character:
        ld a,(hl)
        cp ' '
        jr z,.extension
        cp '.'
        jr nz,.next
        ld (hl),'-'
.next:  inc hl
        djnz .character
.extension:
        ld a,b
        cp SD_FILE_NAME_LENGTH
        jr z,.ask_name                  ; it starts with a space
        ld (hl),'.'
        inc hl
        ex de,hl
        ld hl,(sd_extension)
        ld bc,3
        ldir
        xor a
        ld (de),a
        ld a,ESXDOS_DEFAULT_DRIVE
        ld b,ESXDOS_MODE_CREATE
        ld ix,sd_entry_name
        rst $08
        db ESXDOS_OPEN
        jr nc,.created
        cp ESXDOS_ERROR_EXISTS
        jp nz,sd_failed
        ld hl,sd_exists_message
        call help_show
        call key_wait
        jr .ask_name
.created:
        ld (sd_file_handle),a
        ld a,(sd_purpose)
        dec a
        jr z,.kit
        jp p,.drum
        call sd_song_save
        jr .written
.kit:   ld hl,kit_hdr
        ld de,KIT_HDR_LEN
        call sd_write
        ld hl,KIT_BASE
        ld de,KIT_SIZE
        call nc,sd_block_write
        ld hl,load_save_kit_saved_text
        jr .written
.drum:  call sd_voice_sample
        ld (sd_item_header + DRUM_HDR_LENGTH_OFFSET),de
        call sd_voice_name
        ld de,sd_item_header
        ld a,HDR_DRUM
        ld (de),a
        inc de
        ld bc,VOICE_NAME_LEN
        ldir
        ld hl,sd_item_header
        ld de,DRUM_HDR_LEN
        call sd_write
        jr c,.drum_written
        call sd_voice_sample
        call sd_block_write
.drum_written:
        ld hl,sd_drum_saved_message
.written:                               ; carry: a write failed
        push hl
        push af
        call sd_file_close
        pop bc                          ; C = the writes' flags
        pop hl
        jr c,.remove
        bit 0,c
        jp z,help_message
.remove:
        ld a,ESXDOS_DEFAULT_DRIVE       ; a file this save made
        ld ix,sd_entry_name
        rst $08
        db ESXDOS_DELETE
        ld hl,sd_error_message
        jp nc,help_message
        ld hl,sd_left_message           ; and it is still there
        call help_message
        ld hl,sd_entry_name
        jp sd_name_draw

; sd_redraw: the page again, over a prompt.
sd_redraw:
        ld a,(sd_selected_row)
        jp sd_page_show

; sd_song_save: the song, with pointers for ORIG_SONG_BASE as on tape. HL ->
; the message, carry if a write failed.
sd_song_save:
        call current_song_ix            ; IX and HL -> it, BC = its length
        ld (song_header + 3),bc
        ld de,ORIG_SONG_BASE
        ld (song_header + 1),de
        call song_rebase
        ld hl,song_name
        ld de,song_header + 5
        ld bc,SONG_NAME_LEN
        ldir
        ld hl,song_header
        ld (hl),HDR_SONG
        ld de,10
        call sd_write
        ld hl,SONG_STORE
        ld de,(song_header + 3)
        call nc,sd_block_write
        push af
        ld ix,SONG_STORE
        call song_rebase_from_header
        pop af
        ld hl,load_save_song_saved_text
        ret

; ---- transfers --------------------------------------------------------------

; sd_block_read, sd_block_write: DE bytes (not 0) between the file and HL, a
; chunk at a time through sd_chunk. Voice 1's samples have their sign bit
; flipped on the way, so what is in RAM is always as the engine wants it,
; however the transfer ends. Carry if it failed: after sd_block_read DE is then
; where the first bytes that weren't read would have gone.
sd_block_write:
        call sd_chunk_length            ; BC, DE = what is left
        push de
        push bc
        ld de,sd_chunk
        call sd_chunk_copy
        pop de
        push hl
        ld hl,sd_chunk
        call sd_write
        pop hl
        pop de
        ret c
        ld a,d
        or e
        jr nz,sd_block_write
        ret

sd_block_read:
        call sd_chunk_length
        push de
        push hl
        push bc
        ld d,b
        ld e,c
        ld hl,sd_chunk
        call sd_read
        pop bc
        pop de                          ; where it goes
        jr c,.failed
        ld hl,sd_chunk
        ld a,d
        call sd_chunk_copy_as
        ex de,hl
        pop de
        ld a,d
        or e
        jr nz,sd_block_read
        ret
.failed:
        pop hl
        ret

; sd_chunk_length: BC = the next chunk of DE bytes, DE = the rest.
sd_chunk_length:
        ld bc,SD_CHUNK_BYTES
        ex de,hl
        or a
        sbc hl,bc
        jr nc,.done
        add hl,bc
        ld b,h
        ld c,l
        ld hl,0
.done:  ex de,hl
        ret

; sd_chunk_copy: BC bytes from HL to DE. sd_chunk_copy_as: the same with A =
; the page of the one that isn't sd_chunk. Voice 1's are flipped.
sd_chunk_copy:
        ld a,h
sd_chunk_copy_as:
        cp V1_PG
        jr nc,.flip
        ldir
        ret
.flip:  ld a,(hl)
        xor $80
        ld (de),a
        inc hl
        inc de
        dec bc
        ld a,b
        or c
        jr nz,.flip
        ret

; sd_read, sd_write: DE bytes between the file and HL. Carry unless all of
; them were.
sd_read:
        call sd_transfer_registers
        rst $08
        db ESXDOS_READ
        jr sd_transfer_check
sd_write:
        call sd_transfer_registers
        rst $08
        db ESXDOS_WRITE
sd_transfer_check:
        pop de
        ret c
        ld h,b
        ld l,c
        sbc hl,de                       ; carry if fewer
        ret

; Leaves the length under the return address for sd_transfer_check.
sd_transfer_registers:
        ex (sp),hl                      ; HL = the return address
        ex de,hl
        ld b,h
        ld c,l                          ; BC = the length
        ex (sp),hl                      ; the length stays, HL = the address
        push hl
        pop ix
        ld a,(sd_file_handle)
        push de
        ret

; ---- texts ------------------------------------------------------------------
; Not TEXT: the dictionary's words are chosen to save resident bytes.
sd_this_directory: db ".", 0
sd_root_directory: db "/", 0
sd_extensions:  db "MXSMXKMXD"          ; in the order of the purposes
sd_titles:      db "SONGS", 0, "KITS", 0, "DRUMS FOR ", 0
sd_help:        db " O/P MOVE  ENTER LOAD  S SAVE", STR_NEWLINE, " SPACE BACK", 0
sd_name_prompt: db STR_AT, SD_PROMPT_ROW, 1, "Name     ", STR_CLEAR_TO_END, 0
sd_exists_message: db " That file exists", 0
sd_error_message: db " SD card error", 0
sd_left_message: db " SD card error. Delete ", 0
sd_wrong_file_message: db " Damaged file: not loaded", 0
sd_partly_loaded_message: db " SD card error: partly loaded", 0
sd_drum_loaded_message: db " Drum loaded", 0
sd_drum_saved_message: db " Drum saved", 0
load_save_nothing_message: db " Nothing to save", 0

sd_program_checksum: dw 0               ; ties the file to this build
sd_browser_end:

; ---- variables, not in the file ---------------------------------------------
sd_browser_stack: ds 2                   ; SP at sd_browser
sd_page_first_entry: ds 2                ; the number of the page's first entry
sd_selected_row: ds 1                    ; of the page, from 0
sd_rows_shown:  ds 1
sd_directory_handle: ds 1
sd_file_handle: ds 1
sd_file_length: ds 2
sd_entry_is_file: ds 1                  ; 0: a directory
sd_extension:   ds 2                    ; -> the purpose's
sd_item_header: ds KIT_HDR_LEN          ; a kit's or a drum's
sd_entry:       ds 1                     ; its attributes
sd_entry_name:  ds SD_ENTRY_BYTES - 1
sd_chunk:       ds SD_CHUNK_BYTES
sd_browser_area_end:
        ASSERT sd_browser_area_end <= SD_BROWSER_BASE + SD_BROWSER_AREA_BYTES
