; =============================================================================
; Page manager
;
; The machine's files provide KEY_COMMAND_OR_RETURN (platform/key_macros.asm), engine_preview (play the drum
; keys held; A = the last drum, or 0) and undo_too_big_message.
;
; A page is a descriptor of four addresses:
;   dw draw         draws the whole page; the screen is already clear, the
;                   print position is 0, 0 and print_attribute ATTR_TEXT
;   dw keys         its key table: PAGE_KEY key, handler ... db KEY_NONE
;   dw help         its help-line string
;   dw drum         called with A = the drum (1-8) just before a drum key
;                   the page's table doesn't take is played: the pattern
;                   page selects the drum with it, the others give
;                   page_drum_select_none. Called again after the preview
;                   if another drum was last. May use every register but IY,
;                   and must be quick (under about 2 ms): the key is down.
;
; page_run reads keys for ever. A key goes to the page's own table first;
; SPACE and BREAK go back if the page's table doesn't take them. Keys 1-8 not in
; the page's table go to the page's drum routine and then play the drum
; (engine_preview). A handler is called with A = the key and returns with
; RET; it may use every register but IY. engine_preview, and a handler that
; plays, run the engine, which uses the alternate registers too.
;
; The pages open are a stack (page_stack), the first page at the bottom.
; page_open, page_back and page_redraw only ask for the change: the page is
; drawn when the handler has returned, before the next key. A draw may ask
; for another (a page whose pattern was erased goes back): page_loop draws
; until none is asked for.
;
; Every routine may corrupt AF, BC, DE and HL unless its comment says
; otherwise, and keeps IX, IY and the alternate registers, except page_run,
; which never returns, and whose loop corrupts every register but IY.
; =============================================================================

PAGE_STACK_DEPTH_MAX equ 6              ; pages open at once, the first included
PAGE_DESCRIPTOR_DRAW equ 0              ; the offsets of a descriptor's addresses
PAGE_DESCRIPTOR_KEYS equ 2
PAGE_DESCRIPTOR_HELP equ 4
PAGE_DESCRIPTOR_DRUM equ 6

; PAGE_KEY key, handler: one entry of a page's key table
        MACRO PAGE_KEY key, handler
        db key
        dw handler
        ENDM

; page_run: HL -> the first page. Never returns: draws the page, from a
; clear screen, and its help, then reads keys and calls their handlers, for
; ever.
page_run:
        ld (page_stack),hl
        ld hl,1 * 256 + 1               ; one page open, and a draw asked for
        ld (page_stack_depth),hl        ; and page_redraw_requested
        ASSERT page_redraw_requested == page_stack_depth + 1
; page_loop_commit: where every key's handling returns: what the handler
; changed becomes an undo step (data/undo.asm), or the help line says it
; couldn't be kept.
page_loop_commit:
        call page_commit
page_loop:
        ld hl,page_loop_commit
        push hl                         ; what follows returns to page_loop_commit
        ld a,(page_redraw_requested)
        or a
        jr nz,page_draw                 ; the draw may ask for another
        ld a,(help_line_content)
        dec a                           ; HELP_LINE_HANDLER?
        ASSERT HELP_LINE_HANDLER == 1
        call z,page_help_draw           ; a handler's help: the page's again
        call key_wait
        push af
        ld a,(help_line_content)
        or a                            ; HELP_LINE_PAGE?
        call nz,page_help_draw          ; a message goes at the next key
        pop af
        KEY_COMMAND_OR_RETURN           ; a key may do nothing here
        ld c,a
        ld e,PAGE_DESCRIPTOR_KEYS
        call page_descriptor_word       ; HL -> the page's key table
        call page_key_find
        jr z,.handler
        ld a,c
        cp KEY_SPACE                    ; every page's: back
        jr z,page_back
        cp KEY_BREAK
        jr z,page_back
        sub '1'
        cp 8
        ret nc                          ; not a key of this page
        ld e,PAGE_DESCRIPTOR_DRUM
        call page_descriptor_word       ; keeps C, the key
        ld a,c
        sub '0'                         ; the drum, 1-8
        push hl                         ; the page's drum routine
        push af
        call jump_to_hl                 ; select the first drum immediately
        call engine_preview
        pop bc                          ; B = the first drum
        pop hl
        or a
        ret z                           ; the engine saw no drum key
        cp b
        ret z
        jp (hl)
.handler:
        ld a,c
        push de
        ret                             ; to the handler, A = the key

; page_commit: what has changed since the last undo open becomes an undo
; step, or the help line says it couldn't be kept. Also used by the
; pattern page's live play, which commits as it goes.
page_commit:
        call undo_commit
        dec a                           ; UNDO_COMMIT_TOO_BIG?
        ASSERT UNDO_COMMIT_TOO_BIG == 1
        ret nz
        ld hl,undo_too_big_message
        jp help_message

; page_back: goes back to the page this one was opened from, as it was left.
; Does nothing on the first page. Undo and redo last for one visit to a page,
; so page_back and page_open empty the history. The clipboard stays.
page_back:
        ld hl,page_stack_depth
        ld a,(hl)
        dec a
        ret z
        ld (hl),a
        call undo_history_clear
; page_redraw: the page is drawn again, from a clear screen, before the
; next key. Keeps BC, DE, HL.
page_redraw:
        ld a,1
        ld (page_redraw_requested),a
; page_drum_select_none: the drum routine of a page that has no drum to
; select (every page but the pattern page).
page_drum_select_none:
        ret

; page_draw: clears the screen and draws the current page and its help. A
; message on the help line stays: then only rows 0-21 are cleared.
page_draw:
        xor a
        ld (page_redraw_requested),a
        ld a,(help_line_content)
        cp HELP_LINE_MESSAGE
        ld bc,0 * 256 + HELP_LINE_ROW   ; rows 0-21
        call z,clear_rows               ; leaves Z, B = 22 and C = 0
        call nz,screen_clear            ; leaves BC = 0
        ld b,c                          ; row 0, column 0
        call print_at_text
        ld e,c                          ; PAGE_DESCRIPTOR_DRAW
        ASSERT PAGE_DESCRIPTOR_DRAW == 0
        call page_descriptor_word
        call jump_to_hl                 ; the page's draw routine
        ld a,(help_line_content)
        cp HELP_LINE_MESSAGE
        ret z
; page_help_draw: shows the current page's help on the help line.
page_help_draw:
        ld e,PAGE_DESCRIPTOR_HELP
        call page_descriptor_word
        xor a                           ; HELP_LINE_PAGE
        ASSERT HELP_LINE_PAGE == 0
        jp help_line_print

; page_open: HL -> a page: it is drawn instead of this one, and page_back
; comes back here. With PAGE_STACK_DEPTH_MAX pages open already, it takes
; the place of this one instead, so page_back goes to the page before.
page_open:
        call undo_history_clear         ; keeps HL
        push hl
        ld hl,page_stack_depth
        ld a,(hl)
        cp PAGE_STACK_DEPTH_MAX
        jr nc,.replace
        inc (hl)
.replace:
        call page_stack_entry
        pop de
        ld (hl),e
        inc hl
        ld (hl),d
        jr page_redraw

; page_below_is: HL -> a page's descriptor. Z if the page under the current
; one is that page; NZ if it isn't, or if only one page is open. DE = HL
; as given. Keeps BC.
page_below_is:
        push hl
        call page_stack_entry           ; A = 2 x the pages open
        pop de
        cp 4
        ret c                           ; one page open: NZ
        dec hl
        ld a,(hl)
        dec hl
        cp d
        ret nz
        ld a,(hl)
        cp e
        ret

; page_descriptor_word: E = an offset in a descriptor (PAGE_DESCRIPTOR_...)
; -> HL = that word of the current page's descriptor. Keeps BC.
page_descriptor_word:
        ld d,0
        push de
        call page_stack_entry
        call read_word                  ; HL -> the descriptor
        pop de
        add hl,de
; read_word: HL -> a word: HL = the word. Keeps BC, DE.
read_word:
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret

; page_stack_entry: HL -> the current page's entry in page_stack, A = 2 x
; the pages open. Keeps BC.
page_stack_entry:
        ld a,(page_stack_depth)
        add a,a
        ld e,a
        ld d,0
        ld hl,page_stack - 2
        add hl,de
        ret

; page_key_find: HL -> a key table, C = a key (not KEY_NONE) -> Z and DE =
; its handler if the table has the key; NZ if not. Keeps BC.
page_key_find:
        ld a,(hl)
        inc hl
        ld e,(hl)                       ; past the end: 2 bytes after the table
        inc hl
        ld d,(hl)
        inc hl
        cp c
        ret z
        or a                            ; KEY_NONE: the end of the table
        jr nz,page_key_find
        inc a                           ; NZ
        ret

; jump_to_hl: CALL it to call the routine at HL.
jump_to_hl:
        jp (hl)

page_stack:     ds 2 * PAGE_STACK_DEPTH_MAX     ; descriptor addresses, the first page first
page_stack_depth: db 0                  ; pages open (1 to PAGE_STACK_DEPTH_MAX)
page_redraw_requested: db 0             ; not 0: draw the page before the next key
