; =============================================================================
; The firmware's tape and disc: switching between them, and keeping it off the
; screen. Both are reached with the same CAS calls: AMSDOS takes them over for
; disc, and its |TAPE and |DISC commands say which they reach.
;
; The firmware's own screen is 40 columns wide, so nothing of it may be shown:
; its text output is replaced, and AMSDOS is told to ask no "Retry, Ignore or
; Cancel?" about a disc. The replacement also reads the disc's catalogue
; (io/disc_browser.asm).
;
; Names given to the firmware are built in FIRMWARE_NAME_BUFFER, which no ROM
; covers.
; =============================================================================

KL_FIND_COMMAND equ $BCD4
KL_FAR_PCHL     equ $001B
TXT_OUT_ACTION  equ $BDD9               ; where TXT OUTPUT sends every character
AMSDOS_MESSAGE_FLAG equ $BE78           ; not 0: AMSDOS prints nothing and asks nothing
LOW_JUMP_INSTRUCTION equ $CF            ; RST 1: jump with the ROMs as the address says
LOW_JUMP_ROMS_OFF equ $C000

CAS_NOISY       equ $BC6B
CAS_IN_OPEN     equ $BC77
CAS_IN_CLOSE    equ $BC7A
CAS_IN_ABANDON  equ $BC7D
CAS_IN_CHAR     equ $BC80
CAS_OUT_OPEN    equ $BC8C
CAS_OUT_CLOSE   equ $BC8F
CAS_OUT_ABANDON equ $BC92
CAS_OUT_DIRECT  equ $BC98
CAS_CATALOG     equ $BC9B

SOFT_END_OF_FILE equ $1A                ; CAS IN CHAR reports it, but it is data
BINARY_FILE_TYPE equ 2
FILE_TYPE_MASK  equ $0E                 ; the type, without the protection bit
NO_MESSAGES     equ $FF

FIRMWARE_BUFFER_BYTES equ 2048          ; what a CAS open or catalogue asks for

STORAGE_TAPE    equ 0
STORAGE_DISC    equ 1

; storage_start: once AMSDOS has started (or hasn't: a 464 with no drive).
storage_start:
        call storage_silence
        ld hl,storage_disc_command
        ld b,storage_disc_command_end - storage_disc_command
        call storage_command_find       ; carry if AMSDOS is there
        ld a,0
        rla
        ld (storage_disc_present),a
        or a
        ret z
        ld a,STORAGE_DISC
        ld (storage_device),a
        ld a,NO_MESSAGES                ; fail, rather than ask what to do
        ld (AMSDOS_MESSAGE_FLAG),a
        ret

; storage_silence: no cassette prompts, and nothing the firmware prints shows.
storage_silence:
        ld a,NO_MESSAGES
        call CAS_NOISY
        ld a,LOW_JUMP_INSTRUCTION
        ld (TXT_OUT_ACTION),a
        ld hl,storage_text_output + LOW_JUMP_ROMS_OFF
        ld (TXT_OUT_ACTION + 1),hl
        ret

; storage_select: A = STORAGE_TAPE or STORAGE_DISC: later CAS calls reach it.
; Without a disc drive there is only tape, and no command to give.
storage_select:
        ld (storage_device),a
        call storage_silence
        ld a,(storage_disc_present)
        or a
        ret z
        ld a,(storage_device)
        or a
        ld hl,storage_tape_command
        ld b,storage_tape_command_end - storage_tape_command
        jr z,.find
        ld hl,storage_disc_command
        ld b,storage_disc_command_end - storage_disc_command
.find:  call storage_command_find
        ret nc
        xor a                           ; no parameters
        jp KL_FAR_PCHL

; storage_command_find: HL -> a command's name, B = its length: carry if a ROM
; has it, then HL and C as KL FAR PCHL wants them.
storage_command_find:
        ld c,b
        ld b,0
        ld de,FIRMWARE_NAME_BUFFER
        ldir
        ld hl,FIRMWARE_NAME_BUFFER
        jp KL_FIND_COMMAND

; TXT OUT ACTION, reached by a low jump with both ROMs off: A = a character the
; firmware prints. Keeps every register.
storage_text_output:
        push af
        push bc
        push de
        push hl
        call disc_catalogue_character
        pop hl
        pop de
        pop bc
        pop af
        ret
        ASSERT $ <= $4000               ; a low jump reaches no higher

storage_tape_command: db "TAP", 'E' + $80
storage_tape_command_end:
storage_disc_command: db "DIS", 'C' + $80
storage_disc_command_end:

storage_disc_present: db 0
storage_device: db STORAGE_TAPE         ; STORAGE_TAPE or STORAGE_DISC
