; Whole-song operations. Carry on refusal.
INITIAL_SONG_BPM equ 125
INITIAL_SONG_LENGTH equ 10              ; header, one empty slot, list end

; E = divisions per beat, 1-32. Refuse if there is already a song.
song_create:
        ld a,e
        dec a
        cp MAX_DIVISIONS_PER_BEAT
        ccf
        ret c                           ; div 0 or over 32
        call current_song_ix            ; keeps A, BC = 0 if empty
        scf
        ret nz                          ; already there
        inc a
        ld (ix+4),a
        ld (ix+5),1                     ; one directory entry
        ld hl,SONG_STORE + INITIAL_SONG_LENGTH
        ld (song_end_address),hl
        ld hl,SONG_PATTERNS_START
        ld (SONG_DIRECTORY_POINTER),hl
        ld (SONG_PATTERNS_START),hl     ; empty slot 1 points to itself
        ld (SONG_PATTERNS_START + 2),bc ; zero beats per bar and list end
        ld hl,INITIAL_SONG_BPM
        call song_tempo_store           ; passes for 125 BPM at this div
        ld hl,initial_song_name
        jp song_name_copy

initial_song_name: db "Song."

; song_clean_up: erase the patterns that no step plays, then remove the
; empty directory slots. (The original's FINISH does only the second, and
; keeps patterns that aren't in the song list.) Remaining patterns are
; numbered 1, 2, 3... in memory order (the song list refers to patterns by
; address, so it doesn't change). Then MX lowers the song's resolution as
; far as every pattern allows (data/resolution.asm), which never lowers an
; original song. Carry if there is no current song.
song_clean_up:
        call song_directory
        ret c
        ld a,b                          ; the patterns, from the last slot down
.pattern:
        or a
        jr z,.slots
        push af
        call pattern_entry_find         ; HL = its address
        jr z,.next_pattern              ; an empty slot
        push hl
        call list_start
        pop de
.step:  ld a,(hl)                       ; loops; 0 ends the list
        or a
        jr z,.unplayed
        inc hl
        ld a,(hl)
        inc hl
        cp e
        ld a,(hl)
        inc hl
        jr nz,.step
        cp d
        jr nz,.step
        jr .next_pattern
.unplayed:
        pop af
        push af
        call pattern_erase
.next_pattern:
        pop af
        dec a
        jr .pattern
.slots: call song_directory
        ld d,h
        ld e,l
        ld c,0                          ; entries kept
        inc b
        jr .count
.entry: ldi                             ; copy it (LDI's BC change is undone)
        ldi
        ld a,(hl)                       ; beats per bar
        ldi
        inc bc
        inc bc
        inc bc
        or a
        jr nz,.kept
        dec de                          ; an empty slot: the next entry goes
        dec de                          ; over it
        dec de
        dec c
.kept:  inc c
.count: djnz .entry                     ; (B is 0 after it)
        ld a,(ix+5)
        sub c
        jr z,.lower                     ; no empty slots
        ld (ix+5),c
        ld c,a
        add a,a
        add a,c
        ld c,a                          ; BC = 3 bytes per slot removed (at most 192)
        ex de,hl                        ; the gap after the kept entries
        call store_shrink               ; no pointer points into the directory
.lower: call song_resolution_lowest
        jp song_resolution_lower        ; (no carry)
