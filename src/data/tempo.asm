; =============================================================================
; Tempo: BPM <-> passes per division
;
; A song stores its tempo as passes per division. The original converts both
; ways with the same formula, worked out with the ROM calculator, so it
; rounds halves up:
;     passes = 150000 / (BPM x div)        BPM shown = 150000 / (passes x div)
; Kept exactly, so typed tempos store the values the original stores.
; Integer maths here: round(n / x) = floor((2n + x) / 2x).
; =============================================================================

PASSES_PER_MINUTE equ 150000

; tempo_convert: HL x A = x; HL = 150000 / x rounded half up, at most 65535
; (0 if x is 0). Works both ways: HL = BPM gives passes, HL = passes gives
; the BPM to show. Corrupts everything but IX, IY.
tempo_convert:
        call multiply_hl_a              ; CHL = x
        ld a,c
        or h
        or l
        ret z                           ; x = 0: HL = 0
        push hl
        ld de,2 * PASSES_PER_MINUTE & $FFFF
        add hl,de
        ld (divide_numerator),hl
        ld a,c
        adc a,2 * PASSES_PER_MINUTE >> 16
        ld (divide_numerator + 2),a     ; 2n + x
        pop hl
        add hl,hl
        rl c
        ex de,hl                        ; CDE = 2x, below 2^23
        ; (2n + x) / 2x, 24 bits each. The remainder is in AHL. Each bit of
        ; the numerator shifts out of its top into the remainder, and the
        ; quotient bit before it shifts in at its bottom: the restoring
        ; subtraction leaves carry = NOT that bit.
        xor a
        ld h,a
        ld l,a
        ld b,24
        scf                             ; (no quotient bit before the first)
.bit:   ccf                             ; carry = the last quotient bit
        push hl
        ld hl,divide_numerator
        rl (hl)
        inc hl
        rl (hl)
        inc hl
        rl (hl)
        pop hl
        adc hl,hl
        rla                             ; (carry clear: the remainder was below 2^23)
        sbc hl,de                       ; does the denominator go?
        sbc a,c
        jr nc,.next                     ; yes
        add hl,de                       ; no: the remainder back (carry set)
        adc a,c
.next:  djnz .bit
        ccf                             ; carry = the last quotient bit
        ld hl,(divide_numerator)        ; the quotient's top 23 bits, under a 0
        adc hl,hl                       ; HL = its low 16 bits
        ld a,(divide_numerator + 2)
        adc a,a
        ret z                           ; no higher bits
        ld hl,$FFFF                     ; too big: the largest tempo there is
        ret

; song_tempo_store: IX -> a song, HL = a tempo in BPM: the song's tempo,
; as passes for its divisions per beat. Corrupts everything but IX, IY.
song_tempo_store:
        ld a,(ix+4)                     ; divisions per beat
        call tempo_convert              ; HL = passes
; song_passes_store: IX -> a song, HL = passes: its tempo. Keeps every
; register.
song_passes_store:
        ld (ix+2),l
        ld (ix+3),h
        ret

; multiply_hl_a: CHL = HL x A (24 bits), B = 0. Corrupts AF, DE.
multiply_hl_a:
        ex de,hl
        ld hl,0
        ld c,l
        ld b,8
.bit:   add hl,hl
        rl c
        add a,a
        jr nc,.next
        add hl,de
        jr nc,.next
        inc c
.next:  djnz .bit
        ret

; divide16: unsigned HL / DE (DE nonzero) -> HL = quotient, DE = remainder.
; Shift one input bit into the remainder and return a quotient bit to E.
; At most 16 bits have entered the remainder, so ADC always clears carry.
; Corrupts AF; BC = the divisor.
divide16:
        ld b,d
        ld c,e
        ld de,0
        ld a,16
.bit:   add hl,hl
        ex de,hl
        adc hl,hl
        sbc hl,bc
        jr nc,.fits
        add hl,bc
        dec e                           ; cancel the INC when the divisor didn't fit
.fits:
        inc e
        ex de,hl
        dec a
        jr nz,.bit
        ret

divide_numerator:   ds 3
