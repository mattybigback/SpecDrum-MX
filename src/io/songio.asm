; =============================================================================
; Songs on tape, in the original program's format
;
;   header  flag $FF, 10 bytes: $20, load address, length, 5-character name
;   data    flag $FF, the song image, pointers made for the load address
;
; Saves always use the first address in the original store. Restore
; the in-memory pointers even if SPACE interrupts either tape block.
HDR_SONG        equ $20

tape_save_song:
        call current_song_ix            ; HL and IX -> the resident song
        ld a,TAPE_NOTHING
        jp z,tape_status_return
        ld (song_header + 3),bc
        ld de,ORIG_SONG_BASE
        ld (song_header + 1),de
        call song_rebase
        ld hl,song_name
        ld de,song_header + 5
        ld bc,SONG_NAME_LEN
        ldir
        ld a,HDR_SONG
        ld (song_header),a
        ld ix,song_header
        ld de,10
        ld hl,SONG_STORE
        ld bc,(song_header + 3)
        ld a,$FF
        call tape_save_blocks
        push af
        ld ix,SONG_STORE
        call song_rebase_from_header
        pop af
        ret

; IX -> the resident song. Undo a save's relocation or relocate a load.
song_rebase_from_header:
        ld hl,(song_header + 1)
        ld de,SONG_STORE
        jp song_rebase

; tape_find_song: wait for the header of a song called HL (5 characters; a
; name that starts with a space matches any song) and load it into
; song_header. Other blocks are skipped. A = status: TAPE_OK, or TAPE_BREAK
; with carry (Z for both).
tape_find_song:
        push hl
.search:
        ld hl,song_header
        ld bc,10 * 256 + $FF            ; B = length, C = flag
        call tape_header_load_at
        jr c,.done                      ; BREAK
        cp HDR_SONG
        jr nz,.search
        pop hl
        push hl
        ld a,(hl)
        cp ' '
        jr z,.found
        ld de,song_header + 5
        ld b,SONG_NAME_LEN
.compare:
        ld a,(de)
        cp (hl)
        jr nz,.search
        inc de
        inc hl
        djnz .compare
.found: xor a
.done:  pop hl
        ret

; A dump is a series of ordinary songs. Stop after its first pair.
tape_load_dump:
        ld hl,any_song_name
tape_load_song:
        call tape_find_song
        jp c,tape_status_return
        ; fall through

; Replace the song once its header is found. Leave the store empty
; until the complete image passes validation. A bad checksum alone
; permits recovery, as in the original.
tape_load_song_data:
        call store_init
        ld de,(song_header + 3)
        ld hl,SONG_STORE_SIZE
        or a
        sbc hl,de
        ld a,TAPE_NOROOM
        jp c,tape_status_return
        ld a,d
        or e
        ld a,TAPE_BADSONG
        jp z,tape_status_return
        ld ix,SONG_STORE
        ld a,$FF
        call tape_load
        cp TAPE_ERR
        jp nc,tape_status_return
        push af
        ld ix,SONG_STORE
        ld hl,(song_header + 1)
        ld bc,(song_header + 3)
        call song_check
        jr c,.bad_song
        ld (song_end_address),de        ; end checked by song_check
        call song_rebase_from_header
        ld hl,song_header + 5
        call song_name_copy
        pop af
        jp tape_status_return
.bad_song:
        pop af
        ld a,TAPE_BADSONG
        jp tape_status_return

any_song_name:  db ' '                  ; a leading space: any song

; Kept here, not with the other tape variables in the slot table
; (engine.asm): the tests read it, and a refused load must leave the engine
; area as it was.
song_header:        ds 10               ; $20, address, length, name
