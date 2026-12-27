; One song lives at SONG_STORE in the original in-memory format. Its
; pointers are absolute. Only tape I/O changes their base address.
SONG_NAME_LEN   equ 5
ORIG_SONG_BASE  equ $D800               ; where the original keeps song 1
SONG_HDR_LEN    equ 6                   ; dir_ptr, passes, div, count
MAX_DIVISIONS_PER_BEAT equ 32

; The one resident song has a fixed address in each build. Its directory
; moves as patterns grow, but the word pointing there stays put.
SONG_DIRECTORY_POINTER  equ SONG_STORE
SONG_STORED_PASSES      equ SONG_STORE + 2
SONG_DIRECTORY_COUNT    equ SONG_STORE + 5
SONG_PATTERNS_START     equ SONG_STORE + SONG_HDR_LEN

; Invalidate everything that refers to the previous image, even when its
; replacement has the same name, step length and pattern numbers.
store_init:
        call undo_history_clear         ; A = 0
        ld (clipboard_pattern_number),a
        ld hl,SCRATCH_AREA
        ld (clipboard_end),hl
        ld hl,0
        ld (song_page_step_number),hl
        ld (song_page_first_box_step_number),hl
        ld hl,SONG_STORE
        ld (song_end_address),hl
        ld hl,song_name
        ld b,SONG_NAME_LEN
; spaces_fill: B spaces (1-255) from HL on; HL -> just past them. Keeps the
; flags.
spaces_fill:
        ld (hl),' '
        inc hl
        djnz spaces_fill
        ret

song_name_copy:
        ld de,song_name
        ld bc,SONG_NAME_LEN
        ldir
        or a
        ret

; current_song_ix also sets IX to the song. Both entries keep A and
; return HL = the start, BC = the length, Z and carry if empty.
current_song_ix:
        ld ix,SONG_STORE
song_addr:
        ld hl,(song_end_address)
        ld de,SONG_STORE
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ex de,hl
        ret nz
        scf
        ret

; HL -> the directory, B = entry count (possibly zero), IX -> the song.
; Carry if there's no song. Keeps A.
song_directory:
        call current_song_ix
        ret c
        ld hl,(SONG_DIRECTORY_POINTER)
        ld b,(ix+5)
        ret

; store_free: HL = bytes of song memory left, DE = the end of the used
; part. Carry clear. Keeps A.
store_free:
        ld de,(song_end_address)
        ld hl,SONG_STORE_END
        or a
        sbc hl,de
        ret

; Make BC bytes of room at HL. The caller adjusts internal pointers.
; Carry if there is no room. Keeps BC on success.
store_grow:
        push hl
        call store_free                 ; DE = the used end
        sbc hl,bc                       ; (carry clear)
        ex de,hl                        ; HL = the used end
        pop de                          ; DE -> where the room goes
        ret c
        push bc
        push hl
        add hl,bc
        ld (song_end_address),hl
        dec hl
        ex (sp),hl                      ; (SP) = where the last byte goes
        sbc hl,de                       ; bytes to move (carry clear)
        ld b,h
        ld c,l
        add hl,de
        dec hl                          ; HL -> the last byte
        pop de
        jr z,.moved
        lddr
.moved: pop bc
        ret

; store_shrink: remove BC bytes at HL.
; Returns BC = minus the bytes removed, carry clear.
store_shrink:
        push hl
        add hl,bc                       ; first byte kept (carry clear)
        ex de,hl
        ld hl,(song_end_address)
        sbc hl,de                       ; bytes to move
        ld b,h
        ld c,l
        ex de,hl                        ; HL -> the first byte kept
        pop de                          ; DE -> where it goes
        jr z,.moved
        ldir
.moved: ld (song_end_address),de
        ex de,hl                        ; HL = the new end, DE = the old
        sbc hl,de                       ; (carry clear)
        ld b,h
        ld c,l                          ; BC = minus the bytes
        or a
        ret

; word_add_if_after: if the word at HL is at or above edit_threshold, add BC
; to it. HL += 2. Corrupts A, DE.
word_add_if_after:
        ld e,(hl)
        inc hl
        ld d,(hl)
        dec hl
        push hl
        ld hl,(edit_threshold)
        scf
        sbc hl,de                       ; carry if the word >= the threshold
        pop hl
        jr c,word_add
        inc hl
        inc hl
        ret

; word_add: the word at HL += BC; HL += 2. Corrupts A.
word_add:
        ld a,(hl)
        add a,c
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,b
        ld (hl),a
        inc hl
        ret

; song_rebase: the song image at IX has pointers made for base address HL;
; change them for base address DE (adds DE - HL to every pointer).
; Corrupts AF, BC, DE, HL.
song_rebase:
        ex de,hl
        or a
        sbc hl,de
        ld b,h
        ld c,l                          ; BC = new - old
        ld l,(ix+0)
        ld h,(ix+1)                     ; directory, old address
        or a
        sbc hl,de                       ; its offset in the image
        push ix
        pop de
        ex de,hl                        ; HL -> the image, DE = that offset
        call word_add                   ; dir_ptr
        add hl,de
        dec hl
        dec hl                          ; HL -> directory
        ld e,(ix+5)                     ; count
        inc e
        jr .next_entry
.dir:   call word_add                   ; pattern pointer
        inc hl                          ; beats per bar
.next_entry:
        dec e
        jr nz,.dir
.list:  ld a,(hl)                       ; loops; 0 ends the list
        or a
        ret z
        inc hl
        call word_add
        jr .list

; song_check: is the BC-byte image at IX, with pointers made for base address
; HL, a song this program can use? Carry set if not. Every routine that edits
; or plays a song relies on its layout, and a loaded song comes from a tape
; that may be damaged or made by another program, so this checks all of it:
;
;   - divisions per beat 1-32, at most 64 directory entries;
;   - the directory starts at least 6 bytes in and inside the image (so the
;     image is at least 7 bytes long);
;   - the patterns fill the area from offset 6 to the directory exactly, in
;     directory order: each entry points where the one before it ended (an
;     empty slot too: that's where its pattern would go), and a filed
;     pattern is at least one division (bit 7 clear) and a terminator (bit 7
;     set);
;   - every song-list step plays a filed pattern, and the list's 0 is the
;     image's last byte.
;
; A walk that leaves the image (a directory or list that runs past its end,
; a pattern with no terminator before the directory) only reads, and always
; ends refused: the patterns' end must then meet the directory, or the
; list's 0 the image's last byte, from beyond it. Every pointer of an
; accepted song points inside the image, so rebasing it only writes inside
; it. On success DE points just past the image. Keeps IX.
song_check_refused:
        scf
        ret

song_check:
        ex de,hl                        ; DE = the base
        push ix
        pop hl
        add hl,bc
        ld (check_end),hl
        sbc hl,bc                       ; (carry clear) HL -> the image again
        sbc hl,de
        ld (check_base_to_image),hl     ; add to a pointer: its place in the image
        ; the directory: 6 <= its offset < length
        ld l,(ix+0)
        ld h,(ix+1)
        or a
        sbc hl,de
        jr c,song_check_refused
        ld de,SONG_HDR_LEN
        sbc hl,de
        jr c,song_check_refused
        add hl,de
        sbc hl,bc                       ; (carry clear)
        jr nc,song_check_refused
        add hl,bc                       ; the offset again
        push ix
        pop de
        add hl,de
        ld (check_directory),hl
        ld hl,SONG_HDR_LEN
        add hl,de
        ld (check_pattern),hl           ; where the first pattern must start
        ld a,(ix+4)                     ; divisions per beat
        dec a
        cp MAX_DIVISIONS_PER_BEAT
        jr nc,song_check_refused
        ld a,(ix+5)                     ; directory entries
        cp MAX_PATTERNS + 1
        jr nc,song_check_refused
        ; the directory, entry by entry
        ld hl,(check_directory)
        ld b,a
        inc b
        jr .next_entry
.entry: ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ld hl,(check_base_to_image)
        add hl,de                       ; HL -> its pattern
        ld de,(check_pattern)
        or a
        sbc hl,de
        add hl,de
        pop de                          ; DE -> beats per bar
        jr nz,song_check_refused        ; not where the last pattern ended
        ld a,(de)
        inc de
        or a
        jr z,.empty                     ; an empty slot
        bit 7,(hl)
        jr nz,song_check_refused        ; no divisions
.division:
        ld a,(hl)
        inc hl
        rla
        jr nc,.division                 ; to just past the terminator
        ld (check_pattern),hl
.empty: ex de,hl                        ; HL -> the next entry
.next_entry:
        djnz .entry
        push hl                         ; HL -> the song list
        ld hl,(check_pattern)           ; the patterns end at the directory
        ld de,(check_directory)
        or a
        sbc hl,de
        pop hl
        jr nz,.refused
        ; the song list, step by step
.step:  ld a,(hl)                       ; loops; 0 ends the list
        or a
        jr z,.list_end
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)                       ; DE = the pattern it plays
        inc hl
        push hl
        ld hl,(check_directory)         ; is it a filed pattern's pointer?
        ld b,(ix+5)
        call pattern_directory_search
        pop hl
        ret c
        jr .step
.list_end:                              ; the 0 is the image's last byte
        inc hl
        ld de,(check_end)
        sbc hl,de                       ; (carry clear)
        ret z
.refused:
        scf
        ret

; ---- changing the size of the current song ----------------------------------
; song_insert_bytes / song_remove_bytes: HL = address, BC = bytes, inside
; the song. The pointers that lie after the change move with it. The caller says which those are:
;   edit_first_entry   directory entries from this index (0-based) on;
;   edit_threshold     the directory pointer and song-list pointers at or
;                      above this address (as it was before the change).
; Entries are chosen by index because empty slots share the address of the
; next pattern: an empty slot before the change and one after it can point
; at the same byte. Insert: carry set (nothing changed) if there isn't room.
; song_insert_bytes keeps BC when it succeeds (pattern_insert_divisions
; relies on it).
; Changes to the directory or the song list move no pointer of the song's
; own: no pointer points into them. They call store_grow or store_shrink
; directly. (The end of an empty directory is the directory pointer itself,
; so a threshold there would wrongly move it.)

song_insert_bytes:
        call store_grow                 ; keeps BC
        ret c
        jr song_move_pointers

song_remove_bytes:
        call store_shrink               ; BC = minus the bytes
        ; fall through

; song_move_pointers: add BC to the current song's pointers that lie after
; the change (see above). Carry clear.
song_move_pointers:
        ld hl,SONG_DIRECTORY_POINTER
        call word_add_if_after          ; the directory pointer
        ld hl,(SONG_DIRECTORY_POINTER)
        ld a,(SONG_DIRECTORY_COUNT)
        ld e,a
        ld a,(edit_first_entry)
        ld d,a                          ; entries before the first that moves
        inc e
        jr .next_entry
.entry: inc d
        dec d
        jr z,.moves
        dec d
        inc hl
        inc hl
        jr .beats
.moves: call word_add
.beats: inc hl                          ; beats per bar
.next_entry:
        dec e
        jr nz,.entry
.list:  ld a,(hl)                       ; loops; 0 ends the list
        or a
        ret z
        inc hl
        call word_add_if_after
        jr .list

; ---- variables ----------------------------------------------------------------
check_base_to_image: dw 0              ; song_check: image address - base
check_end:      dw 0                    ; the image's end
check_directory: dw 0                   ; the directory in the image
check_pattern:  dw 0                    ; where the next pattern must start
edit_threshold: dw 0
edit_first_entry: db 0

; The build supplies the preloaded song's name, or spaces.
song_end_address: dw songs_end
song_name:
        INCLUDE "../build/gen/song_name.asm"
        ASSERT $ - song_name == SONG_NAME_LEN
