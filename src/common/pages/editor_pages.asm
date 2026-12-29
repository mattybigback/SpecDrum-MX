; =============================================================================
; What the song, pattern and file pages share: the pattern being edited,
; going back and forth between pages, undo and redo, and a refused edit.
; =============================================================================

; The pattern and file pages can open one another. Reuse the page below
; when it is the one requested, so going back never cycles between the two.
page_open_or_return:
        call page_below_is              ; DE -> the requested descriptor
        jp z,page_back
        ex de,hl
        jp page_open

; pattern_page_refused: A = the reason an edit was refused, HL -> the
; message for EDIT_NOT_POSSIBLE: shows that, or " No room".
pattern_page_refused:
        cp EDIT_OUT_OF_MEMORY
        jr nz,.message
        ld hl,main_out_of_memory_message
.message:
        jp help_message

; The undo and redo keys: the current song's last edit undone, or the last
; undone done again, and the page drawn again. The pattern page shows the
; pattern that changed.
page_undo:
        call undo_step
        ld hl,undo_nothing_message
        jr page_undo_done
page_redo:
        call redo_step
        ld hl,redo_nothing_message
page_undo_done:
        jp c,help_message
        ld a,(undo_region_kind)
        cp UNDO_RECORD_PATTERN
        jp nz,page_redraw               ; the pattern page draws the same pattern
        ld a,(undo_region_parameter)
        ld (edited_pattern_number),a
        jp page_redraw

pattern_page_not_possible_message:
        TEXT " Not possible in this song"
        db 0
undo_nothing_message:
        TEXT " Nothing to undo"
        db 0
redo_nothing_message:
        TEXT " Nothing to redo"
        db 0

edited_pattern_number:  dw 1            ; the pattern being edited: a byte, and 0 for ld de
