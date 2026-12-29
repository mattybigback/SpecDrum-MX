; =============================================================================
; What the pages ask of the engine
; =============================================================================

; engine_play_song_from_step: HL = the song, BC = the step of its list to
; start at (from 0). Plays until the list ends or SPACE. eng_passes = the
; passes it played at: the stored tempo + 1.
; engine_loop_pattern: A = a pattern number: plays it over and over at the
; pattern tempo, at the song's divisions per beat, until SPACE. An empty
; pattern plays nothing.
; engine_live_pattern: engine_loop_pattern with live editing (live.asm), until
; SPACE or another command key. The page fills in live.asm's tables first.
; engine_preview: plays the drum keys that are down; A = the last drum, or 0.
; UP and DOWN change the tempo while a song or pattern plays: eng_passes or
; pattern_tempo_bpm is left as they set it.
; Each keeps the firmware's alternate registers and IX and IY, and turns
; interrupts on afterwards.
engine_play_song_from_step:
        ld de,(SONG_STORED_PASSES)
        inc de
        ld (eng_passes),de
        ld de,engine_run_song
        call engine_call
        ld hl,(engine_passes)           ; as UP and DOWN left it
        ld (eng_passes),hl
        ret

engine_live_pattern:
        ld de,engine_run_live
        jr engine_repeat_pattern
engine_loop_pattern:
        ld de,engine_run_list
engine_repeat_pattern:                  ; DE = the engine's routine
        ld (engine_loop_run.routine + 1),de
        call pattern_find               ; HL -> its data
        ret c
        ret z
        ld (loop_list + 1),hl
        ld a,(ix+4)                     ; the song's divisions per beat
        ld hl,(pattern_tempo_bpm)
        call tempo_convert              ; HL = passes, as a song stores them
        inc hl                          ; as played
        ld (loop_passes),hl
        ld de,engine_loop_run
        call engine_call
        ld hl,(engine_passes)
        ld de,(loop_passes)
        or a
        sbc hl,de
        ret z                           ; so a tempo never drifts by rounding
        add hl,de
        dec hl                          ; as a song stores it
        ld a,(ix+4)
        call tempo_convert
        ld (pattern_tempo_bpm),hl
        ret
engine_loop_run:
        ld hl,loop_list
        ld b,h
        ld c,l                          ; and round again
        ld de,(loop_passes)
.routine:
        jp engine_run_list

engine_preview:
        ld de,engine_run_preview

; DE = the engine's routine; HL and BC as it takes them
engine_call:
        ld (.routine + 1),de
        ex af,af'
        push af
        ex af,af'
        exx
        push bc
        push de
        push hl
        exx
        push ix
        push iy
.routine:
        call engine_run_preview
        pop iy
        pop ix
        exx
        pop hl
        pop de
        pop bc
        exx
        ex af,af'                       ; the routine's A stays the result
        pop af
        ex af,af'
        ei
        ret

loop_list:      db 1                    ; a list of one step
                dw 0
                db 0
eng_passes:     dw 0
loop_passes:    dw 0
