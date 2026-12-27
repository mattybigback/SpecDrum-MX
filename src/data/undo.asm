; =============================================================================
; Undo (docs/DATA.md, "Undo")
;
; At most UNDO_LEVELS_MAXIMUM records in all, every one for the history's
; song, in two stacks in the scratch area:
;
;   - undo records from the top down, the oldest at the top: undo record k
;     (0 = the oldest) runs from undo_record_tops[k + 1] up to
;     undo_record_tops[k];
;   - redo records from the clipboard's end up, the last undone at the top:
;     redo record k runs from redo_record_bottoms[k] up to
;     redo_record_bottoms[k + 1]. redo_record_bottoms[0] is clipboard_end:
;     the clipboard runs from SCRATCH_AREA up to it.
;
; Undo copies the region of the newest undo record, as it is, onto the redo
; stack, puts the record back into the song and lets it go; redo is the
; same the other way. So no record moves but when the oldest is dropped.
;
; A record holds a region of the song:
;
;   +0  kind: UNDO_RECORD_PATTERN or UNDO_RECORD_SONG_TAIL, which is also
;       the length of the region's first piece
;   +1  a word: the pattern number, or the tail's offset in the song
;   +3  the first piece: the pattern's beats per bar (1 byte), or the
;       song's header (6 bytes)
;   +4 or +9  the second piece: the pattern's bytes (its divisions and
;       terminator), or the song's bytes from the offset to its end
;
; Putting a record back resizes the second piece and copies both. A tail
; record needs no pointer fixed: the song doesn't move while it has a
; history. store_init clears the history when the song goes away.
;
; An edit's handler calls undo_open_pattern or undo_open_song_tail before it
; changes anything; undo_commit, after the handler, keeps the copy only if
; the region changed. An edit too big to copy is still made: undo_commit then empties the history, whose records would
; skip that edit.
; =============================================================================

UNDO_RECORD_PATTERN     equ 1           ; first piece: beats per bar
UNDO_RECORD_SONG_TAIL   equ SONG_HDR_LEN ; first piece: the song's header
UNDO_RECORD_HEADER_BYTES equ 3          ; the kind and the word
UNDO_LEVELS_MAXIMUM     equ 3
UNDO_OPEN_NONE          equ 0
UNDO_OPEN_COPIED        equ 1           ; the region is copied below the undo records
UNDO_OPEN_TOO_BIG       equ 2           ; only its checksum and length are kept
UNDO_COMMIT_TOO_BIG     equ 1           ; undo_commit's A: an edit couldn't be kept
SCRATCH_AREA_END        equ SCRATCH_AREA + SCRATCH_AREA_SIZE
        ; the largest pattern fits as one record
        ASSERT UNDO_RECORD_HEADER_BYTES + UNDO_RECORD_PATTERN + PATTERN_BYTES_MAXIMUM <= SCRATCH_AREA_SIZE

; undo_open_whole_song: undo_open_song_tail for the whole song.
undo_open_whole_song:
        ld hl,SONG_HDR_LEN
        ld a,UNDO_RECORD_SONG_TAIL
        jr undo_open

; undo_open_pattern: A = the pattern (1-64) of the current song that an
; edit is about to change.
; undo_open_song_tail: HL -> the first byte of the current song an edit may
; change (the header is always kept too).
; Either copies what may change, below the undo records, making room by
; dropping the redo records and then the oldest undo records; or, when it
; can't fit even then, keeps its checksum and length. A later open in the
; same handler replaces the copy only if it covers more (a tail more than a
; pattern, a lower tail offset more than a higher one): every open comes
; before the first change. Corrupts everything but IY.
undo_open_pattern:
        ld l,a
        ld h,0
        ld a,UNDO_RECORD_PATTERN
        jr undo_open

undo_open_song_tail:
        push hl
        call current_song_ix            ; HL -> the song
        pop de
        ret c
        ex de,hl
        or a
        sbc hl,de                       ; the offset
        ld a,h
        or a
        jr nz,.offset_ok
        ld a,l
        cp SONG_HDR_LEN
        jr nc,.offset_ok
        ld l,SONG_HDR_LEN               ; the header is its own piece
.offset_ok:
        ld a,UNDO_RECORD_SONG_TAIL
        ; fall through

; undo_open: A = kind, HL = its word.
undo_open:
        ld b,a
        ld a,(undo_open_state)
        or a
        jr z,.open
        ld a,(undo_region_kind)
        cp b
        jr c,.open                      ; a tail covers more than a pattern
        ret nz
        cp UNDO_RECORD_PATTERN
        ret z                           ; one pattern an edit
        ld de,(undo_region_parameter)
        push hl
        sbc hl,de                       ; (carry clear) carry if the new offset is lower
        pop hl
        ret nc
.open:  ld a,b
        call undo_region                ; BC = a record's size
        jr c,.nothing
        ld hl,SCRATCH_AREA_END
        ld de,(clipboard_end)
        sbc hl,de                       ; (carry clear) the room there can be
        sbc hl,bc
        jr c,.too_big
.room:  call undo_copy_space
        jr nc,.copy
        ld hl,redo_count
        ld a,(hl)
        or a
        jr z,.evict
        ld (hl),0                       ; the redo records go first
        jr .room
.evict: push bc
        call undo_evict_oldest
        pop bc
        jr .room
.copy:  ld (undo_copy_address),hl
        ex de,hl
        call undo_region_copy
        ld a,UNDO_OPEN_COPIED
        jr .state
.too_big:
        call undo_region_checksum       ; DE
        ld (undo_too_big_checksum),de
        ld hl,(undo_region_second_length)
        ld (undo_too_big_length),hl
        ld a,UNDO_OPEN_TOO_BIG
        jr .state
.nothing:
        xor a
.state: ld (undo_open_state),a
        ret

; undo_open_song_list: undo_open_song_tail from the current song's pattern
; directory: its list and the patterns created after it.
; undo_open_pattern_slot: A = an empty pattern number: undo_open_song_tail
; from where pattern_create will put it (an empty slot's address, or the
; directory past its end). Both keep every register but IX.
undo_open_song_list:
        push af
        push bc
        push de
        push hl
        jr undo_open_directory          ; undo_open_song_tail checks for a song

undo_open_pattern_slot:
        push af
        push bc
        push de
        push hl
        call pattern_find               ; HL -> where, if Z
        jr nc,undo_open_at
undo_open_directory:
        ld hl,(SONG_DIRECTORY_POINTER)
undo_open_at:
        call undo_open_song_tail
        pop hl
        pop de
        pop bc
        pop af
        ret

; undo_clipboard_reserve: BC = bytes (1 to the largest pattern): the
; clipboard becomes that size, from SCRATCH_AREA up. The redo records go,
; and then the oldest undo records until it fits. Call it with nothing open.
; Keeps BC; corrupts AF, DE, HL.
undo_clipboard_reserve:
        xor a
        ld (redo_count),a
.room:  call undo_bottom                ; keeps BC
        ld de,-SCRATCH_AREA
        add hl,de                       ; the room below the undo records
        or a
        sbc hl,bc
        jr nc,.fits
        push bc
        call undo_evict_oldest
        pop bc
        jr .room
.fits:  ld hl,SCRATCH_AREA
        add hl,bc
        ld (clipboard_end),hl
        ret

; undo_commit: after an edit's handler. If the edit changed the region the
; handler opened, its copy becomes the newest undo record (the redo records
; go, and the oldest if there are too many). A = UNDO_COMMIT_TOO_BIG if an
; edit too big to copy changed it (the history is emptied), else 0.
; Corrupts everything but IY.
undo_commit:
        ld hl,undo_open_state
        ld a,(hl)
        ld (hl),UNDO_OPEN_NONE
        or a
        ret z
        push af
        ld a,(undo_region_kind)
        ld hl,(undo_region_parameter)
        call undo_region                ; BC = its size now
        pop de                          ; D = the open state
        ld a,d
        jr c,.region_gone
        cp UNDO_OPEN_TOO_BIG
        jr z,.too_big
        call undo_bottom
        ld de,(undo_copy_address)
        sbc hl,de                       ; (carry clear) the copy's size
        sbc hl,bc
        jr nz,.keep
        inc de
        inc de
        inc de                          ; past the kind and the word
        call undo_region_compare
        ret z                           ; A = 0: nothing changed
        jr .keep
.region_gone:
        cp UNDO_OPEN_TOO_BIG
        jr z,.emptied
.keep:  xor a
        ld (redo_count),a
        ld hl,undo_count
        inc (hl)
        ld a,(hl)
        ld hl,undo_record_tops
        ld de,(undo_copy_address)       ; it lies just below the records
        call undo_word_set
        cp UNDO_LEVELS_MAXIMUM + 1
        call z,undo_evict_oldest
        xor a
        ret
.too_big:
        ld hl,(undo_region_second_length)
        ld de,(undo_too_big_length)
        sbc hl,de                       ; (carry clear)
        jr nz,.emptied
        call undo_region_checksum
        ld hl,(undo_too_big_checksum)
        or a
        sbc hl,de
        jr nz,.emptied
        xor a
        ret
.emptied:
        call undo_history_clear
        ld a,UNDO_COMMIT_TOO_BIG
        ret

; undo_step: undo the current song's last edit. redo_step: redo the last
; undone. Carry if there is nothing to do (or the song store hasn't room to
; put it back, which a history never leads to). Afterwards
; undo_region_kind and undo_region_parameter say what changed. Without room
; to keep the other way (only when the record is the last), the history is
; emptied after it. Corrupts everything but IY.
undo_step:
        xor a                           ; from the undo records
        jr undo_swap_step
redo_step:
        ld a,1                          ; from the redo records
; undo_swap_step: A = the side a record is taken from (0 undo, 1 redo).
undo_swap_step:
        ld (undo_step_side),a
.room:  ld a,(undo_step_side)
        call undo_side                  ; HL -> its count, DE -> its words
        ld a,(hl)
        sub 1                           ; the newest record's number
        ret c                           ; none: carry
        ex de,hl
        call undo_record_between        ; BC = bytes to copy to the other side
        ret c
        call undo_copy_space
        jr nc,.copy
        ld a,(undo_step_side)           ; dropping the oldest needs an undo
        ld hl,undo_count                ; record besides the one taken
        add a,(hl)
        cp 2
        jr c,undo_restore_last
        call undo_evict_oldest
        jr .room
.copy:  ld a,(undo_step_side)
        or a
        jr nz,.onto_undo
        call undo_region_copy           ; DE -> past it: the redo records' new top
        jr .copied
.onto_undo:
        push hl
        ex de,hl
        call undo_region_copy
        pop de                          ; the undo records' new bottom
.copied:
        ld (undo_copy_address),de
        call undo_record_restore
        ret c
        ld a,(undo_step_side)
        xor 1
        call undo_side                  ; the other side
        inc (hl)
        ld a,(hl)
        ex de,hl
        ld de,(undo_copy_address)
        call undo_word_set
        ld a,(undo_step_side)
        call undo_side
        dec (hl)                        ; (carry clear from undo_side)
        ret

; undo_side: A = 0 or 1 -> HL -> undo_count or redo_count, DE -> its words
; (undo_record_tops or redo_record_bottoms). Carry clear.
undo_side:
        ld hl,undo_count
        ld de,undo_record_tops
        or a
        ret z
        inc hl
        ld de,redo_record_bottoms
        ret

; undo_restore_last: put the record back with nothing kept the other way,
; then empty the history.
undo_restore_last:
        call undo_record_restore
        ret c
        ; fall through

; undo_history_clear: nothing to undo or redo. Carry clear. Corrupts A.
undo_history_clear:
        xor a
        ld (undo_count),a
        ld (redo_count),a
        ld (undo_open_state),a
        ret

; undo_evict_oldest: drop the oldest undo record (there must be one); the
; others move up. Corrupts AF, BC, DE, HL.
undo_evict_oldest:
        call undo_bottom
        ex de,hl                        ; DE = the lowest record's bottom
        ld hl,(undo_record_tops + 2)    ; the oldest's bottom
        push hl
        or a
        sbc hl,de
        ld b,h
        ld c,l                          ; the bytes below the oldest
        pop hl
        push hl
        dec hl
        ld de,SCRATCH_AREA_END - 1
        ld a,b
        or c
        jr z,.moved
        lddr                            ; up by the oldest's size
.moved: pop de
        ld hl,SCRATCH_AREA_END
        sbc hl,de                       ; (carry clear) the oldest's size
        push hl
        ld hl,undo_record_tops + 2
        ld a,(undo_count)
.tops:  dec a                           ; word k becomes word k + 1 + the size
        jr z,.counted
        ld e,l
        ld d,h                          ; DE -> word k
        inc hl
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        dec hl                          ; BC = word k + 1, HL -> it
        ex (sp),hl                      ; HL = the size
        push hl
        add hl,bc
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        pop de                          ; the size
        pop hl                          ; -> word k + 1
        push de
        jr .tops
.counted:
        pop de
        ld hl,undo_count
        dec (hl)
        ret

; undo_record_between: HL -> a word array, A = k: the record between its
; words k and k + 1 (the lower is its address) -> undo_record_address,
; undo_record_size. Fall through to undo_region for the current contents
; of the same region, giving the size to copy in BC.
undo_record_between:
        call undo_word_address
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a                          ; DE = word k, HL = word k + 1
        or a
        sbc hl,de
        jr nc,.found                    ; a redo record: word k is its address
        add hl,de
        ex de,hl                        ; DE = word k + 1, its address
        or a
        sbc hl,de                       ; its size
.found: ld (undo_record_address),de
        ld (undo_record_size),hl
        ex de,hl                        ; HL -> the record's kind and word
        ld a,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ; fall through

; undo_region: A = kind, HL = its word. Store this pair until commit
; so we can find the same region again after the edit. The kind gives
; the first piece's length. BC = a record's size. Carry if
; there is none (no song, or the pattern isn't filed). Corrupts AF, DE, HL,
; IX.
undo_region:
        ld (undo_region_kind),a
        ld (undo_region_parameter),hl
        cp UNDO_RECORD_PATTERN
        jr nz,.tail
        ld a,l
        call pattern_find               ; HL = start, BC = divisions, DE -> entry
        ret c
        scf
        ret z                           ; the slot is empty
        inc bc                          ; and the terminator
        inc de
        inc de                          ; DE -> its beats per bar
        jr .pieces
.tail:  push hl
        call current_song_ix            ; HL -> the song, BC = its length
        pop de
        ret c
        ld a,c
        sub e
        ld c,a
        ld a,b
        sbc a,d
        ld b,a                          ; the tail's length
        push hl
        add hl,de                       ; HL -> the tail
        pop de                          ; DE -> the header
.pieces:
        ld (undo_region_first),de
        ld (undo_region_second),hl
        ld (undo_region_second_length),bc
        ld a,(undo_region_kind)
        add a,UNDO_RECORD_HEADER_BYTES
        ld l,a
        ld h,0
        add hl,bc
        ld b,h
        ld c,l
        or a
        ret

; Each piece in turn as HL = address, BC = length. Keeps DE.
undo_first_piece:
        ld hl,(undo_region_first)
        ld a,(undo_region_kind)
        ld c,a
        ld b,0
        ret

undo_second_piece:
        ld hl,(undo_region_second)
        ld bc,(undo_region_second_length)
        ret

; DE -> where the record goes. Copy the header and both pieces,
; leaving DE just past the record.
undo_region_copy:
        ld hl,undo_region_kind
        ld bc,UNDO_RECORD_HEADER_BYTES
        ldir
        call undo_first_piece           ; one or six bytes
        ldir
        call undo_second_piece
        ld a,b
        or c
        ret z                           ; a tail can start at the end
        ldir
        ret

; undo_region_compare: DE -> a record's pieces: Z (and A = 0) if the region
; holds the same bytes (the caller has checked the length).
undo_region_compare:
        call undo_first_piece
        call .compare
        ret nz
        call undo_second_piece
.compare:
        ld a,b
        or c
        ret z
        ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        dec bc
        jr .compare

; undo_region_checksum: DE = a checksum of the region's bytes in order
; (two running sums, so a moved byte changes it, as SHIFT moves them).
undo_region_checksum:
        ld de,0
        call undo_first_piece
        call .sum
        call undo_second_piece
.sum:   ld a,b
        or c
        ret z
        ld a,(hl)
        add a,e
        ld e,a
        add a,d
        ld d,a
        inc hl
        dec bc
        jr .sum

; undo_record_restore: the record at undo_record_address (undo_record_size
; bytes) goes back into the song; undo_region describes its region as it
; is. Carry if the store hasn't room.
undo_record_restore:
        ld hl,(undo_record_address)
        ld a,(hl)
        cp UNDO_RECORD_PATTERN
        jr nz,.tail
        inc hl
        ld a,(hl)                       ; the pattern
        inc hl
        inc hl
        ld e,(hl)                       ; its beats per bar
        inc hl                          ; HL -> its bytes
        push hl
        ld hl,(undo_record_size)
        ld bc,-(UNDO_RECORD_HEADER_BYTES + UNDO_RECORD_PATTERN + 1)
        add hl,bc
        ld b,h
        ld c,l                          ; its divisions
        pop hl
        jp pattern_store
        ; The tail replaces everything from its start to the song's
        ; end. Nothing after it needs moving. Check the restored end
        ; before writing even the header.
.tail:  push hl
        ld hl,(undo_record_size)
        ld bc,-(UNDO_RECORD_HEADER_BYTES + UNDO_RECORD_SONG_TAIL)
        add hl,bc                       ; the record's tail
        ld b,h
        ld c,l
        ld de,(undo_region_second)
        add hl,de
        ld de,-(SONG_STORE_END + 1)
        add hl,de                       ; carry if past SONG_STORE_END
        pop hl
        ret c
        ld de,UNDO_RECORD_HEADER_BYTES
        add hl,de
        push bc
        ld de,SONG_STORE
        ld bc,SONG_HDR_LEN
        ldir
        pop bc
        ld de,(undo_region_second)
        ld a,b
        or c
        jr z,.end
        ldir
.end:   ld (song_end_address),de
        ret

; Can a record of BC bytes fit between the two stacks? Carry if not.
; Otherwise HL -> where it would go on undo, DE -> where it would go
; on redo. Keep BC, so the caller can copy in either direction.
undo_copy_space:
        call redo_top
        push hl
        call undo_bottom
        pop de
        sbc hl,de                       ; carry clear from undo_bottom
        sbc hl,bc
        ret c
        add hl,de                       ; undo bottom less the record size
        ret

; undo_bottom: HL = the lowest undo record's bottom. redo_top: HL = the
; highest redo record's top. Carry clear. Corrupt A, DE.
undo_bottom:
        ld a,(undo_count)
        ld hl,undo_record_tops
        jr undo_word_at
redo_top:
        ld a,(redo_count)
        ld hl,redo_record_bottoms
        ; fall through

; undo_word_at: HL -> a word array, A = k -> HL = its word k, carry clear.
; undo_word_set: the same, sets word k to DE. Keep A; corrupt DE.
undo_word_at:
        call undo_word_address
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ret

undo_word_set:
        push de
        call undo_word_address
        pop de
        ld (hl),e
        inc hl
        ld (hl),d
        ret

undo_word_address:
        ld e,a
        ld d,0
        add hl,de
        add hl,de
        ret

; ---- variables ----------------------------------------------------------------
undo_count:             db 0            ; undo records kept
redo_count:             db 0            ; redo records kept (together at most 3)
undo_record_tops:       dw SCRATCH_AREA_END, 0, 0, 0, 0     ; the fifth, briefly
; The clipboard runs from SCRATCH_AREA up to clipboard_end, where the redo records start.
redo_record_bottoms:
clipboard_end:          dw SCRATCH_AREA, 0, 0, 0
        ASSERT redo_count == undo_count + 1     ; undo_side
undo_open_state:        db UNDO_OPEN_NONE
undo_copy_address:      dw 0
undo_too_big_checksum:  dw 0
undo_too_big_length:    dw 0
undo_record_address:    dw 0
undo_record_size:       dw 0
undo_step_side:         db 0            ; undo_swap_step's: 0 undo, 1 redo
undo_region_kind:       db 0
undo_region_parameter:  dw 0
        ASSERT undo_region_parameter == undo_region_kind + 1 && $ - undo_region_kind == UNDO_RECORD_HEADER_BYTES
undo_region_first:      dw 0            ; address
undo_region_second:     dw 0
undo_region_second_length: dw 0
