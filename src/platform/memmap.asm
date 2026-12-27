; =============================================================================
; Memory map (see docs/MEMORY.md)
;
; Rule: everything the playback engine touches while it runs lives at $8000
; or above, which is uncontended on every model (bank 2 + bank 0 on 128K
; machines). The UI code may sit in contended RAM: it only runs when the
; engine doesn't, or between engine calls.
;
;   $5B00-$5B67  the SD browser file's path (io/sdloader.asm)
;   $5B68-$5BFF  our stack (grows down from $5C00), clear of the BASIC
;                system variables and of an Interface 1's
;   $5D80-$7FFF  low code: boot, tape, data layer, UI framework, pages
;                (contended); the BASIC loader below it is dead once we run
;   $8000-$81BF  engine data: two pages (see engine/tables.asm)
;   $81C0-...    engine code (engine_end)
;   engine_end   high code: the glyphs first (the engine will read them),
;                then UI and data code, up to the scratch area
;   $9FFA-$A3FF  scratch area: 1,030 bytes, never on tape (docs/MEMORY.md)
;   $A400-$ABFF  song store: 2,048 bytes, one song
;   $AC00-$FFFF  kit: 21,504 bytes, voices 2,3,4,5,6,7,8,1 (voice 1 last,
;                ending at the top of memory)
;
; tools/build.py reads the `NAME equ $xxxx` and `NAME equ n` lines here
; before assembling, so the constants it needs are plain numbers, checked
; against each other by the ASSERTs.
; =============================================================================

SCREEN          equ $4000
ATTRS           equ $5800
STACK_TOP       equ $5C00               ; the stack is $5B68-$5BFF (below)
STACK_BOTTOM    equ $5B68               ; the first byte after the 128K ROM's $5B00-$5B67
; MX never goes back to the 128K's BASIC, so once it runs those bytes are free
SD_BROWSER_PATH equ $5B00
SD_BROWSER_PATH_BYTES equ STACK_BOTTOM - SD_BROWSER_PATH
CODE_START      equ $5D80               ; low code (contended), 23,936
ENGINE_BASE     equ $8000               ; engine tables then engine code

; The scratch area: 1,030 bytes at a fixed place just below the song store,
; never on tape. The undo records and the clipboard share it, one from each
; end (docs/MEMORY.md, "Scratch area"). Either record may
; hold a whole pattern of the most divisions the original allows, so the
; area is that pattern's bytes and a record's header. (Pitch tuning would be
; 128K-only: a 48K keeps no copy of a voice.)
PATTERN_BYTES_MAXIMUM equ 1024          ; MAX_DIVISIONS and the terminator
SCRATCH_RECORD_HEADER_BYTES equ 6
SCRATCH_AREA    equ $9FFA
SCRATCH_AREA_SIZE equ 1030
        ASSERT SCRATCH_AREA_SIZE == PATTERN_BYTES_MAXIMUM + SCRATCH_RECORD_HEADER_BYTES
        ASSERT SCRATCH_AREA + SCRATCH_AREA_SIZE == SONG_STORE

; The song store: a fixed address, so the capacity stays the same
; as the code grows (main.asm checks the code stays below it). 2,048 bytes
; on a 48K, which leaves room for the code.
SONG_STORE      equ $A400
SONG_STORE_SIZE equ 2048
SONG_STORE_END  equ $AC00
        ASSERT SONG_STORE_END - SONG_STORE == SONG_STORE_SIZE

KIT_BASE        equ $AC00
KIT_SIZE        equ 21504
KIT_END         equ KIT_BASE + KIT_SIZE ; $10000: the top of memory
        ASSERT SONG_STORE_END == KIT_BASE

; The BASIC loader's CLEAR: while the ROM loads the program, its stack sits
; at the top of the scratch area, which no tape block covers. (LOAD ""CODE
; doesn't check RAMTOP, so the song and the kit still load above it.)
LOADER_RAMTOP   equ $A3FF               ; 41,983
        ASSERT LOADER_RAMTOP == SCRATCH_AREA + SCRATCH_AREA_SIZE - 1

; A 128K build's play buffer (docs/DESIGN_128K.md): the most song bytes the original holds, just
; below the kit in bank 2. The engine and the glyphs it reads must stay
; below it (main.asm).
ORIGINAL_SONG_STORE_SIZE equ 8192
PLAY_BUFFER_START equ $8C00
        ASSERT PLAY_BUFFER_START == KIT_BASE - ORIGINAL_SONG_STORE_SIZE

; Machine types returned by machine_detect
MACHINE_48      equ 0
MACHINE_128     equ 1
