; =============================================================================
; ZX Spectrum hardware and ROM constants
; =============================================================================

PORT_ULA        equ $FE                 ; border (bits 0-2), MIC (bit 3), beeper (bit 4); EAR in bit 6
PORT_SPECDRUM   equ $DF                 ; Cheetah SpecDrum 8-bit DAC (unsigned)
; The DAC only decodes the low byte. The engine writes with OUT (C),A and
; B = 0: with OUT (n),A the high byte is the sample value, and values $40-$7F
; make the 48K/128K ULA treat the write as contended I/O (timing jitter).
PORT_SPECDRUM16 equ $00DF
PORT_7FFD       equ $7FFD               ; 128K paging: bits 0-2 RAM bank at C000, 3 screen, 4 ROM, 5 lock
PORT_1FFD       equ $1FFD               ; +2A/+3 extra paging (not used)

; ROM routines (48K BASIC ROM, also ROM 1 / ROM 3 on 128K machines)
ROM_CLS         equ $0D6B
ROM_CHAN_OPEN   equ $1601
ROM_PRINT_STR   equ $203C               ; DE = string, BC = length
ROM_LD_BYTES    equ $0556               ; IX = addr, DE = len, A = flag, carry set = load
ROM_SA_BYTES    equ $04C2               ; IX = addr, DE = len, A = flag

; System variables
SV_BANKM        equ $5B5C               ; 128K: last value written to 7FFD
SV_ERR_NR       equ $5C3A
SV_ERR_SP       equ $5C3D
SV_CHANS        equ $5C4F
SV_X_PTR        equ $5C5F
SV_STKEND       equ $5C65
SV_MEM          equ $5C68
SV_ATTR_P       equ $5C8D
SV_BORDCR       equ $5C48
SV_IY           equ $5C3A               ; IY must hold this for ROM routines and IM 1
SV_FRAMES       equ $5C78               ; frame counter (3 bytes), counted by the ROM's IM 1 handler

; The ROM's character set: 8 bytes per character, top row first, from $20
ROM_CHARACTER_SET equ $3D00
