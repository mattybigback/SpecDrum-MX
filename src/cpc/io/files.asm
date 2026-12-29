; =============================================================================
; SpecDrum MX's files through the firmware: the same bytes on disc (behind an
; AMSDOS header) and on CPC tape (as one file).
;
;   .MXS  $20, load address, length, 5-character name; then the song
;   .MXK  'c', eight 7-character names; then voices 2, 3, 4, 5, 6, 7, 8, 1
;   .MXD  'd', 7-character name, length (2,048 or 3,072); then the samples
;
; Voice 1 is flipped between the file's form and the AmDrum's on the way in,
; byte by byte, so whatever is in memory is right however a load ends.
;
; A load reads the file's header first, a byte at a time, so a file that is
; refused changes nothing. A save writes one block of memory, so the header is
; put just before the data for the while, and what was there is put back.
;
; Every routine may corrupt AF, BC, DE, HL and IX.
; =============================================================================

FILE_SONG       equ 0                   ; the kinds, in the order of the extensions
FILE_KIT        equ 1
FILE_DRUM       equ 2

; how a transfer ended: the messages are in this order
STORAGE_OK              equ 0
STORAGE_CANCELLED       equ 1           ; ESC
STORAGE_FAILED          equ 2           ; the tape or disc
STORAGE_NOT_WANTED      equ 3           ; not a file of the kind
STORAGE_BAD_SONG        equ 4           ; loaded, but not a well-formed song
STORAGE_NO_ROOM         equ 5           ; a song too long: nothing changed
STORAGE_WRONG_LENGTH    equ 6           ; a drum for a voice of the other length
STORAGE_PARTLY_LOADED   equ 7           ; a disc failed among the samples

HDR_SONG        equ $20
HDR_KIT         equ 'c'
HDR_DRUM        equ 'd'
KIT_HEADER_BYTES equ 1 + 8 * VOICE_NAME_LEN
DRUM_HEADER_BYTES equ 1 + VOICE_NAME_LEN + 2
DRUM_LENGTH_OFFSET equ 1 + VOICE_NAME_LEN
KIT_FILE_BYTES  equ KIT_HEADER_BYTES + KIT_SIZE
SHORT_VOICE_PAGES equ 8
LONG_VOICE_PAGES equ 12
        ASSERT KIT_HEADER_BYTES == KIT_FILE_HEADER_BYTES
        ASSERT DRUM_HEADER_BYTES == SONG_FILE_HEADER_BYTES

; in the screen's unshown bytes, which cost the program nothing
FILE_HEADER     equ $E600               ; a kit's or a drum's header
FILE_HEADER_COVERED equ $E680           ; what a header hides while saving

; ---- names ------------------------------------------------------------------

; file_name_make: HL -> B characters (1-8), C = a kind: the name they make,
; with the kind's extension, in FIRMWARE_NAME_BUFFER. Spaces at the end are
; left off. A = the name's length.
file_name_make:
        push bc
        ld de,FIRMWARE_NAME_BUFFER
        ld c,b
        ld b,0
        ldir
        pop bc
.trim:  dec de
        ld a,(de)
        cp ' '
        jr nz,.trimmed
        djnz .trim
        dec de                          ; all spaces: no name before the dot
.trimmed:
        inc de
        ld a,'.'
        ld (de),a
        inc de
        call file_extension             ; HL -> it
        ld bc,3
        ldir
        ld hl,-FIRMWARE_NAME_BUFFER
        add hl,de
        ld a,l
        ret

; file_extension: C = a kind -> HL -> its extension. Keeps DE.
file_extension:
        ld a,c
        add a,a
        add a,c
        ld hl,file_extensions
        add a,l
        ld l,a
        ret nc
        inc h
        ret
file_extensions: db "MXSMXKMXD"

; ---- loading ----------------------------------------------------------------

; file_open_to_load: B = the length of the name in FIRMWARE_NAME_BUFFER (0 on
; tape: the next file). A = STORAGE_OK, and file_length is set; or
; STORAGE_CANCELLED or STORAGE_FAILED.
file_open_to_load:
        ld hl,FIRMWARE_NAME_BUFFER
        ld de,SCREEN_BUFFER
        call CAS_IN_OPEN
        jr nc,.unopened
        ld (file_length),bc
        ld c,a                          ; the type
        ld a,(storage_device)
        or a
        ret z                           ; STORAGE_OK: on tape, any type
        ld a,c
        and FILE_TYPE_MASK
        cp BINARY_FILE_TYPE             ; a disc file with an AMSDOS header
        ld a,STORAGE_OK
        ret z
        ld (file_length),a              ; no header: too short to be one of ours
        ld (file_length + 1),a
        ret
; the firmware keeps the file half open after ESC, and would refuse the next
.unopened:
        call file_stopped
        push af
        call CAS_IN_ABANDON
        pop af
        ret

; file_stopped: after a CAS call that returned no carry: Z for ESC.
file_stopped:
        ld a,STORAGE_CANCELLED
        ret z
        ld a,STORAGE_FAILED
        ret

; file_read: DE bytes (not 0) of the open file to HL. Carry clear, or A =
; STORAGE_CANCELLED or STORAGE_FAILED; then HL -> the first byte not read.
file_read:
        push hl
        push de
        call CAS_IN_CHAR
        pop de
        pop hl
        jr c,.byte
        jr z,.stopped                   ; ESC
        cp SOFT_END_OF_FILE             ; a byte of a sample or a song
        jr nz,.failed
.byte:  ld c,a
        ld a,h
        sub V1_PG
        cp KIT_VOICE_1_BYTES >> 8
        ld a,c
        jr nc,.store
        ld a,(voice_1_mask)
        xor c
.store: ld (hl),a
        inc hl
        dec de
        ld a,d
        or e
        jr nz,file_read
        ret                             ; carry clear
.failed:
        or a                            ; NZ
.stopped:
        call file_stopped
        scf
        ret

; voice_1_mask_set: what turns voice 1 between the file's bytes and memory's,
; for the DAC in use.
voice_1_mask_set:
        ld a,(output_dac)
        or a
        ld a,$80
        jr z,.store                     ; DAC_AMDRUM
        xor a
.store: ld (voice_1_mask),a
        ret
        ASSERT DAC_AMDRUM == 0

; file_load: A = a kind: loads the open file. A = a STORAGE_ status; anything
; but STORAGE_OK leaves what SpecDrum MX's loads would.
file_load:
        ld c,a
        call voice_1_mask_set
        ld a,c
        cp FILE_KIT
        jp z,kit_load
        jp nc,drum_load
        ; fall through

; The song already there stays unless the file's header is a song's that fits.
; From then on the store is empty until the whole song has passed song_check.
; song_load_exact_length: 0 to take the first song of a longer file.
; song_load_filtered: not 0 to take only the song the name filter asks for.
song_load:
        ld hl,(file_length)
        ld de,SONG_FILE_HEADER_BYTES
        or a
        sbc hl,de
        jr c,file_not_wanted
        push hl                         ; the bytes after the header
        ld hl,song_header
        call file_read
        pop hl
        ret c
        ld a,(song_header)
        cp HDR_SONG
        jr nz,file_not_wanted
        ld de,(song_header + 3)
        ld a,d
        or e
        jr z,file_not_wanted
        sbc hl,de                       ; (carry clear)
        jr c,file_not_wanted
        jr z,.length_right
        ld a,(song_load_exact_length)
        or a
        jr nz,file_not_wanted
.length_right:
        call song_filter_matches
        jr nz,file_not_wanted
        ld hl,SONG_STORE_SIZE
        or a
        sbc hl,de
        ld a,STORAGE_NO_ROOM
        ret c
        push de
        call store_init
        pop de
        push de
        ld hl,SONG_STORE
        call file_read
        pop bc                          ; the length
        ret c
        ld ix,SONG_STORE
        ld hl,(song_header + 1)
        call song_check                 ; DE = the song's end
        ld a,STORAGE_BAD_SONG
        ret c
        ld (song_end_address),de
        ld hl,(song_header + 1)
        ld de,SONG_STORE
        call song_rebase
        ld hl,song_header + 5
        call song_name_copy
        xor a
        ret

file_not_wanted:
        ld a,STORAGE_NOT_WANTED
        ret

; song_filter_matches: Z if the song in song_header is one asked for: the
; filter's (only tape loads by name), or any. Keeps DE.
song_filter_matches:
        ld a,(song_load_filtered)
        or a
        ret z
        ld hl,load_save_name_filter
        ld a,(hl)
        cp ' '
        ret z
        push de
        ld de,song_header + 5
        ld b,SONG_NAME_LEN
.compare:
        ld a,(de)
        cp (hl)
        jr nz,.done
        inc de
        inc hl
        djnz .compare
.done:  pop de
        ret

kit_load:
        ld hl,(file_length)
        ld de,KIT_FILE_BYTES
        or a
        sbc hl,de
        jr nz,file_not_wanted
        ld hl,FILE_HEADER
        ld de,KIT_HEADER_BYTES
        call file_read
        ret c
        ld a,(FILE_HEADER)
        cp HDR_KIT
        jr nz,file_not_wanted
        ld hl,KIT_BASE
        ld de,KIT_SIZE
        call samples_read
        ret c
        ld hl,FILE_HEADER + 1
        ld de,kit_names
        ld bc,KIT_HEADER_BYTES - 1
        ldir
        xor a
        ret

; The voice takes the name in the file.
drum_load:
        ld hl,(file_length)
        ld de,DRUM_HEADER_BYTES
        or a
        sbc hl,de
        jr c,file_not_wanted
        push hl
        ld hl,FILE_HEADER
        call file_read
        pop hl
        ret c
        ld a,(FILE_HEADER)
        cp HDR_DRUM
        jr nz,file_not_wanted
        ld de,(FILE_HEADER + DRUM_LENGTH_OFFSET)
        sbc hl,de                       ; (carry clear)
        jr nz,file_not_wanted
        ld a,e
        or a
        jr nz,file_not_wanted
        ld a,d
        cp SHORT_VOICE_PAGES
        jr z,.length_right
        cp LONG_VOICE_PAGES
        jp nz,file_not_wanted
.length_right:
        call voice_sample               ; HL -> it, DE = its length
        ld a,(FILE_HEADER + DRUM_LENGTH_OFFSET + 1)
        cp d
        ld a,STORAGE_WRONG_LENGTH
        ret nz
        call samples_read
        ret c
        ld a,(selected_voice_number)
        call voice_name_ptr
        ex de,hl
        ld hl,FILE_HEADER + 1
        ld bc,VOICE_NAME_LEN
        ldir
        xor a
        ret

; samples_read: file_read for samples: a disc that fails part of the way
; through is STORAGE_PARTLY_LOADED.
samples_read:
        push hl
        call file_read
        pop de                          ; where they started
        ret nc
        cp STORAGE_FAILED
        scf
        ret nz
        sbc hl,de                       ; (carry set: one less)
        inc hl
        ld a,h
        or l
        ld a,STORAGE_FAILED
        scf
        ret z
        ld a,(storage_device)
        or a
        ld a,STORAGE_FAILED
        scf
        ret z
        ld a,STORAGE_PARTLY_LOADED
        ret

; voice_sample: HL -> the selected voice's samples, DE = their length. Carry
; clear.
voice_sample:
        ld a,(selected_voice_number)
        add a,a
        ld e,a
        ld d,0
        ld hl,voice_pages - 2
        add hl,de
        ld a,(hl)
        inc hl
        ld d,(hl)
        ld h,a
        xor a
        ld l,a
        ld e,a
        ret
voice_pages:                            ; first page and pages, voices 1-8
        db V1_PG, SHORT_VOICE_PAGES
        db V2_PG, LONG_VOICE_PAGES
        db V3_PG, LONG_VOICE_PAGES
        db V4_PG, LONG_VOICE_PAGES
        db V5_PG, SHORT_VOICE_PAGES
        db V6_PG, SHORT_VOICE_PAGES
        db V7_PG, LONG_VOICE_PAGES
        db V8_PG, LONG_VOICE_PAGES

; ---- saving -----------------------------------------------------------------
; The name is in FIRMWARE_NAME_BUFFER and B = its length. A = STORAGE_OK,
; STORAGE_CANCELLED or STORAGE_FAILED.

; The current song, which there must be, with pointers for ORIG_SONG_BASE as
; SpecDrum MX saves it.
song_save:
        push bc
        call current_song_ix            ; IX and HL -> it, BC = its length
        push bc
        ld (song_header + 3),bc
        ld de,ORIG_SONG_BASE
        ld (song_header + 1),de
        call song_rebase
        ld a,HDR_SONG
        ld (song_header),a
        ld hl,song_name
        ld de,song_header + 5
        ld bc,SONG_NAME_LEN
        ldir
        pop de                          ; the song's length
        pop bc
        ld hl,SONG_STORE
        ld ix,song_header
        ld c,SONG_FILE_HEADER_BYTES
        call file_save
        push af
        ld ix,SONG_STORE
        ld hl,ORIG_SONG_BASE
        ld de,SONG_STORE
        call song_rebase
        pop af
        ret

kit_save:
        ld a,HDR_KIT
        ld (FILE_HEADER),a
        push bc
        ld hl,kit_names
        ld de,FILE_HEADER + 1
        ld bc,KIT_HEADER_BYTES - 1
        ldir
        pop bc
        ld c,KIT_HEADER_BYTES
        ld hl,KIT_BASE
        ld de,KIT_SIZE
        jr drum_save.header_made

; The selected voice.
drum_save:
        push bc
        ld a,HDR_DRUM
        ld (FILE_HEADER),a
        ld a,(selected_voice_number)
        call voice_name_ptr
        ld de,FILE_HEADER + 1
        ld bc,VOICE_NAME_LEN
        ldir
        call voice_sample
        ld (FILE_HEADER + DRUM_LENGTH_OFFSET),de
        pop bc
        ld c,DRUM_HEADER_BYTES
.header_made:
        ld ix,FILE_HEADER
        ; fall through

; file_save: IX -> a header of C bytes, HL -> DE bytes of data, B = the name's
; length: writes the header and data as one file.
file_save:
        ld a,b
        ld (file_name_length),a
        ld b,0
        ld (file_data_address),hl
        ld (file_data_length),de
        ld (file_header_length),bc
        or a
        sbc hl,bc                       ; where the header goes
        ld (file_address),hl
        push bc
        ld de,FILE_HEADER_COVERED
        ldir
        pop bc
        push ix
        pop hl
        ld de,(file_address)
        ldir
        call voice_1_mask_set
        call file_data_flip
        call .write
        push af
        call file_data_flip
        ld hl,FILE_HEADER_COVERED
        ld de,(file_address)
        ld bc,(file_header_length)
        ldir
        pop af
        ret
.write: ld a,(file_name_length)
        ld b,a
        ld hl,FIRMWARE_NAME_BUFFER
        ld de,SCREEN_BUFFER
        call CAS_OUT_OPEN
        jr nc,.abandon
        ld hl,(file_data_length)
        ld de,(file_header_length)
        add hl,de
        ex de,hl                        ; DE = the file's length
        ld hl,(file_address)
        ld bc,0                         ; no entry address
        ld a,BINARY_FILE_TYPE
        call CAS_OUT_DIRECT
        jr nc,.abandon
        call CAS_OUT_CLOSE
        ld a,STORAGE_OK
        ret c
.abandon:
        call file_stopped
        push af
        call CAS_OUT_ABANDON
        pop af
        ret

; file_data_flip: voice 1's part of the data being saved, between memory's form
; and the file's.
file_data_flip:
        ld hl,(file_data_address)
        ld de,(file_data_length)
.byte:  ld a,h
        sub V1_PG
        cp KIT_VOICE_1_BYTES >> 8
        jr nc,.next
        ld a,(voice_1_mask)
        xor (hl)
        ld (hl),a
.next:  inc hl
        dec de
        ld a,d
        or e
        jr nz,.byte
        ret

song_header:    ds SONG_FILE_HEADER_BYTES
song_load_exact_length: db 1
song_load_filtered: db 0                ; not 0: only the name filter's song
voice_1_mask:   db 0
file_length:    dw 0                    ; of the file open to load
file_name_length: db 0
file_address:   dw 0                    ; of a save: header, then data
file_header_length: dw 0
file_data_address: dw 0
file_data_length: dw 0
