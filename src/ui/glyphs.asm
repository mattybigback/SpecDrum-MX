; =============================================================================
; Glyphs: the 15 graphics of docs/UI.md, "Glyphs"
;
; print_char prints code $80 + n from glyph_bitmaps + 8 x n, as it is (glyphs
; aren't made bold). 8 bytes per glyph, top row first. This is the only copy:
; tools/screen_text.py reads them from the build.
;
; Drawn for a CRT on RF: every stroke is 2 pixels wide.
; - A grid step is two cells. A hit is one solid block across both, 12 x 6
;   pixels, with 2 pixels of margin at the outer sides and 1 row above and
;   below, so neighbouring steps and drums read apart. Off-grid is the same
;   block in outline; empty is one 2 x 2 dot in the middle of the step, a
;   pixel in each half.
; - The bar line (4 pixels wide, full height) and the beat tick (2 pixels,
;   the middle 4 rows) sit in the middle of the divider column, 4 pixels
;   from the cells either side. A bar line joins the one in the row above.
; - Box lines run through the middle of the cell (columns 3-4, rows 3-4), so
;   the corners, edges and the line of each box join up, and two boxes side
;   by side (4 columns each) have a gap of 6 pixels between them.
; =============================================================================

GLYPH_HIT_LEFT          equ $80
GLYPH_HIT_RIGHT         equ $81
GLYPH_OFF_GRID_LEFT     equ $82
GLYPH_OFF_GRID_RIGHT    equ $83
GLYPH_EMPTY_LEFT        equ $84
GLYPH_EMPTY_RIGHT       equ $85
GLYPH_BAR_LINE          equ $86
GLYPH_BEAT_TICK         equ $87
GLYPH_BOX_TOP_LEFT      equ $88
GLYPH_BOX_TOP_RIGHT     equ $89
GLYPH_BOX_BOTTOM_LEFT   equ $8A
GLYPH_BOX_BOTTOM_RIGHT  equ $8B
GLYPH_BOX_HORIZONTAL    equ $8C
GLYPH_BOX_VERTICAL      equ $8D
GLYPH_END_MARK          equ $8E
GLYPH_COUNT             equ 15          ; the token codes start after them (ui/text.asm)

glyph_bitmaps:
painter_glyphs:
; $80, $81 hit                 ; $82, $83 off-grid
;   ........ ........          ;   ........ ........
;   ..###### ######..          ;   ..###### ######..
;   ..###### ######..          ;   ..###### ######..
;   ..###### ######..          ;   ..##.... ....##..
;   ..###### ######..          ;   ..##.... ....##..
;   ..###### ######..          ;   ..###### ######..
;   ..###### ######..          ;   ..###### ######..
;   ........ ........          ;   ........ ........
        db %00000000, %00111111, %00111111, %00111111, %00111111, %00111111, %00111111, %00000000
        db %00000000, %11111100, %11111100, %11111100, %11111100, %11111100, %11111100, %00000000
        db %00000000, %00111111, %00111111, %00110000, %00110000, %00111111, %00111111, %00000000
        db %00000000, %11111100, %11111100, %00001100, %00001100, %11111100, %11111100, %00000000

; $84, $85 empty               ; $86 bar line   $87 beat tick
;   ........ ........          ;   ..####..     ........
;   ........ ........          ;   ..####..     ........
;   ........ ........          ;   ..####..     ...##...
;   .......# #.......          ;   ..####..     ...##...
;   .......# #.......          ;   ..####..     ...##...
;   ........ ........          ;   ..####..     ...##...
;   ........ ........          ;   ..####..     ........
;   ........ ........          ;   ..####..     ........
        db %00000000, %00000000, %00000000, %00000001, %00000001, %00000000, %00000000, %00000000
        db %00000000, %00000000, %00000000, %10000000, %10000000, %00000000, %00000000, %00000000
painter_glyphs_end:
        ASSERT painter_glyphs_end - painter_glyphs == 48
        ASSERT low painter_glyphs <= $100 - 48
        db %00111100, %00111100, %00111100, %00111100, %00111100, %00111100, %00111100, %00111100
        db %00000000, %00000000, %00011000, %00011000, %00011000, %00011000, %00000000, %00000000

; $88 top    $89 top     $8A bottom  $8B bottom  $8C across  $8D down
;     left       right       left        right
;   ........  ........    ...##...    ...##...    ........    ...##...
;   ........  ........    ...##...    ...##...    ........    ...##...
;   ........  ........    ...##...    ...##...    ........    ...##...
;   ...#####  #####...    ...#####    #####...    ########    ...##...
;   ...#####  #####...    ...#####    #####...    ########    ...##...
;   ...##...  ...##...    ........    ........    ........    ...##...
;   ...##...  ...##...    ........    ........    ........    ...##...
;   ...##...  ...##...    ........    ........    ........    ...##...
        db %00000000, %00000000, %00000000, %00011111, %00011111, %00011000, %00011000, %00011000
        db %00000000, %00000000, %00000000, %11111000, %11111000, %00011000, %00011000, %00011000
        db %00011000, %00011000, %00011000, %00011111, %00011111, %00000000, %00000000, %00000000
        db %00011000, %00011000, %00011000, %11111000, %11111000, %00000000, %00000000, %00000000
        db %00000000, %00000000, %00000000, %11111111, %11111111, %00000000, %00000000, %00000000
        db %00011000, %00011000, %00011000, %00011000, %00011000, %00011000, %00011000, %00011000

; $8E end mark: the divider after a partial last step (two 2-pixel lines at
; full height, like the 1985 manual's END MARKER)
;   .##..##.
;   .##..##.
;   .##..##.
;   .##..##.
;   .##..##.
;   .##..##.
;   .##..##.
;   .##..##.
        db %01100110, %01100110, %01100110, %01100110, %01100110, %01100110, %01100110, %01100110
glyph_bitmaps_end:
        ASSERT glyph_bitmaps_end - glyph_bitmaps == GLYPH_COUNT * 8

; lower_m_bitmap: the m that print_char prints in place of the ROM's. Bold
; (row OR row >> 1) fills the ROM m's one-pixel gaps and leaves a solid
; block, so this one is drawn bold already: two-pixel outer strokes, a
; one-pixel middle stroke, and the gaps kept.
;   ........
;   ........
;   .######.
;   .##.#.##
;   .##.#.##
;   .##.#.##
;   .##.#.##
;   ........
lower_m_bitmap:
        db %00000000, %00000000, %01111110, %01101011, %01101011, %01101011, %01101011, %00000000
