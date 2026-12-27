; =============================================================================
; SD browser loader: the part of native SD that stays in memory
; (docs/DATA.md, "SD files")
;
; The browser itself (sd/browser.asm) is a file on the card. It runs in the
; pixels of the top third of the screen, hidden by black ink on black paper,
; so it needs no other RAM: the clipboard and the song stay where they are.
; Nothing in it is time-critical, so contended RAM doesn't matter.
; =============================================================================

SD_BROWSER_BASE equ SCREEN
SD_BROWSER_AREA_BYTES equ 2048          ; screen rows 0-7
SD_BROWSER_ROWS equ 8

ESXDOS_OPEN     equ $9A
ESXDOS_CLOSE    equ $9B
ESXDOS_READ     equ $9D
ESXDOS_WRITE    equ $9E
ESXDOS_OPEN_DIRECTORY equ $A3
ESXDOS_READ_DIRECTORY equ $A4
ESXDOS_GET_DIRECTORY equ $A8
ESXDOS_CHANGE_DIRECTORY equ $A9
ESXDOS_DELETE   equ $AD
ESXDOS_DEFAULT_DRIVE equ '*'
ESXDOS_MODE_READ equ $01
ESXDOS_MODE_CREATE equ $06              ; write, and refuse a name that exists
ESXDOS_ERROR_EXISTS equ $12

; What the browser is open for: it lists, loads and saves only that.
SD_PURPOSE_SONG equ 0
SD_PURPOSE_KIT  equ 1
SD_PURPOSE_DRUM equ 2                   ; the selected voice (selected_voice_number)

;
; sd_browser_path_set: called at boot, after esxdos_probe: SD_BROWSER_PATH =
; the current folder and MXSD.BIN. The browser moves to other folders, so the
; path is whole. The folder is the root if esxDOS can't say, or if the name is
; too long to keep. esxDOS writes the name to the screen before it is drawn.
; Uses every register but IY.
        MACRO SD_BROWSER_BOOT_PATH
SD_BROWSER_FOLDER_MAXIMUM equ SD_BROWSER_PATH_BYTES - (sd_browser_file_name_end - sd_browser_file_name)
sd_browser_path_set:
        ld a,(esxdos_drive)
        or a
        ret z
        ld a,ESXDOS_DEFAULT_DRIVE
        ld ix,SD_BROWSER_BASE
        rst $08
        db ESXDOS_GET_DIRECTORY
        di
        ld hl,SD_BROWSER_BASE
        jr nc,.copy
.root:  ld hl,sd_root_folder
.copy:  ld de,SD_BROWSER_PATH
        ld b,SD_BROWSER_FOLDER_MAXIMUM + 1
.character:
        ld a,(hl)                       ; the name ends in '/'
        inc hl
        or a
        jr z,.file_name
        ld (de),a
        inc e
        djnz .character
        jr .root
.file_name:
        ld hl,sd_browser_file_name
        ld bc,sd_browser_file_name_end - sd_browser_file_name
        ldir
        ret

sd_browser_file_name: db "MXSD.BIN", 0
sd_browser_file_name_end:
sd_root_folder: db "/", 0
        ENDM

; The SD card page's keys open it (pages/loadsave.asm), and that page opens
; only if there is a card. sd_browse: A = the purpose: loads the browser and runs it, if it is
; the one made with this build. sd_browser_checksum covers its length, its bytes and
; the checksum of this program, which is its last word.
sd_browse_songs:
        xor a
        ASSERT SD_PURPOSE_SONG == 0
        jr sd_browse
sd_browse_drums:
        ld a,SD_PURPOSE_DRUM
        jr sd_browse
sd_browse_kits:
        ld a,SD_PURPOSE_KIT
sd_browse:
        ld (sd_purpose),a
        ld hl,ATTRS
        ld de,ATTRS + 1
        ld bc,SD_BROWSER_ROWS * SCREEN_COLUMNS - 1
        ld (hl),b                       ; 0: black on black
        ldir
        ld a,ESXDOS_DEFAULT_DRIVE
        ld b,ESXDOS_MODE_READ
        ld ix,SD_BROWSER_PATH
        rst $08
        db ESXDOS_OPEN
        jr c,.refused
        push af                         ; the handle
        ld ix,SD_BROWSER_BASE
        ld bc,sd_browser_end - sd_browser + 1   ; a byte more shows a longer file
        rst $08
        db ESXDOS_READ
        pop af
        push bc                         ; the bytes read
        rst $08
        db ESXDOS_CLOSE
        pop bc
        ld hl,sd_browser_end - sd_browser
        or a
        sbc hl,bc
        jr nz,.refused
        ex de,hl                        ; DE = 0: the checksum
        ld hl,SD_BROWSER_BASE
.sum:   ld a,(hl)                       ; E += the byte, D += E
        inc hl
        add a,e
        ld e,a
        add a,d
        ld d,a
        dec bc
        ld a,b
        or c
        jr nz,.sum
        ld hl,(sd_browser_checksum)
        sbc hl,de                       ; (carry clear)
        jr nz,.refused
        call SD_BROWSER_BASE
        jp page_redraw
.refused:
        ld hl,sd_no_browser_message
        call help_message
        jp page_redraw

sd_purpose:     db SD_PURPOSE_SONG
sd_browser_checksum: dw 0               ; set as the build ends (sd/browser.asm)
esxdos_drive:   db 0                    ; default drive at boot, 0 if unavailable
sd_no_browser_message:
        TEXT " MXSD.BIN missing or wrong"
        db 0
