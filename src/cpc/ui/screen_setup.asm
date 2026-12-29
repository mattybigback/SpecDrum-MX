; =============================================================================
; The screen's setting up, once, through the firmware: mode 1 shown as 32 by
; 24 characters, the green monitor's four pens, and the ROM's font copied to
; where print_char reads it (screen.asm). Include it at $4000 or above: it
; pages the lower ROM in.
; =============================================================================

KL_L_ROM_ENABLE equ $B906
KL_L_ROM_DISABLE equ $B909
SCR_SET_MODE    equ $BC0E
SCR_SET_INK     equ $BC32
SCR_SET_BORDER  equ $BC38

CRTC_SELECT     equ $BC00
CRTC_WRITE      equ $BD00

ROM_FONT        equ $3800               ; 256 characters of 8 bytes, in the lower ROM

; screen_start: leaves the screen clear. Uses every register but the
; alternate ones, which the firmware keeps.
screen_start:
        ASSERT screen_start >= $4000
        ld a,1
        call SCR_SET_MODE
        ; colour numbers: on a green monitor each is a brightness
        ld bc,0
        call SCR_SET_BORDER
        xor a
        ld bc,0
        call SCR_SET_INK
        ld a,1
        ld bc,26 * 257                  ; bright
        call SCR_SET_INK
        ld a,2
        ld bc,13 * 257                  ; half bright
        call SCR_SET_INK
        ld a,3
        ld bc,26 * 256                  ; flashing
        call SCR_SET_INK
        ld hl,crtc_settings
.crtc:  ld a,(hl)
        inc hl
        cp $FF
        jr z,.font
        ld bc,CRTC_SELECT
        out (c),a
        ld a,(hl)
        inc hl
        ld bc,CRTC_WRITE
        out (c),a
        jr .crtc
.font:  call screen_clear
        call KL_L_ROM_ENABLE
        ld hl,ROM_FONT + ' ' * 8
        ld de,FONT_LOW
        ld bc,($60 - ' ') * 8
        ldir
        ld de,FONT_HIGH
        ld bc,($80 - $60) * 8
        ldir
        jp KL_L_ROM_DISABLE

; register, value
crtc_settings:
        db 1, SCREEN_ROW_BYTES / 2      ; characters shown across
        db 2, 42                        ; where the line's sync comes: centred
        db 6, SCREEN_ROWS               ; rows shown
        db $FF
