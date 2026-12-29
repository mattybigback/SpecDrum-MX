; =============================================================================
; Memory map (docs/DESIGN_MEMORY.md)
; =============================================================================

CODE_START      equ $0040               ; above the firmware's restarts
SCRATCH_AREA    equ $4AFA               ; undo and clipboard; boot code first
SCRATCH_AREA_SIZE equ 1030
PATTERN_BYTES_MAXIMUM equ 1024
SCRATCH_RECORD_HEADER_BYTES equ 6
SONG_STORE      equ $4F00
SONG_STORE_SIZE equ 2048
SONG_STORE_END  equ $5700
KIT_BASE        equ $5700
KIT_SIZE        equ 21504
KIT_END         equ KIT_BASE + KIT_SIZE
FIRMWARE_NAME_BUFFER equ $ABEC          ; names given to the firmware: no ROM covers it
STACK_TOP       equ FIRMWARE_NAME_BUFFER
FREE_MEMORY_END equ $B0FF               ; the last byte below the firmware's variables
        ASSERT SCRATCH_AREA + SCRATCH_AREA_SIZE == SONG_STORE
        ASSERT KIT_END < STACK_TOP

; A file's own header, which comes first when it is loaded whole
SONG_FILE_HEADER_BYTES equ 10           ; $20, load address, length, name
KIT_FILE_HEADER_BYTES equ 57            ; 'c' and eight 7-character names
