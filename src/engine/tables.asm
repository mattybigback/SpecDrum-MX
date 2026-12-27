; =============================================================================
; Engine data: two 256-byte pages at ENGINE_BASE, all uncontended. Page
; alignment lets the engine index them with a single byte (ld l,a).
;
; engine_page (ENGINE_BASE):
;   $00-$71   voice triggers: division code -> page after the voice (at the
;             code) and the voice's first page (next to it)
;   $12-$1C   initial recording state for each take
;   $42-$7D   gaps between triggers: state, song lists, channel A's silence
;   $80-$BD   clean slot order (through pass 3 slot 6)
;   $F0-$F6   eng_start's initial engine state
;   gaps between triggers and keyboard rows: shared padding for NEXT_SLOT
;   keyboard  one state byte per half-row at the row's port high byte
;             ($FE..$7F), one action base per row at that ^ ROW_BASE_XOR,
;             the scan counter at KT_COUNTER
;   $FF       END_PAT (a silent division; its terminator is the next page)
; action_page (ENGINE_BASE + 256):
;   32-byte blocks in pairs: OR values, then AND masks 32 bytes above.
;   Pair 0 holds silence, live editor state and the no-op action.
;   The engine code follows the last pair.
; =============================================================================

; ---- kit layout: voices sit in the original block order 2,3,4,5,6,7,8,1 ----
V2_PG           equ KIT_BASE >> 8
V3_PG           equ V2_PG + 12          ; 3072 bytes = 12 pages
V4_PG           equ V3_PG + 12
V5_PG           equ V4_PG + 12
V6_PG           equ V5_PG + 8           ; 2048 bytes = 8 pages
V7_PG           equ V6_PG + 8
V8_PG           equ V7_PG + 12
V1_PG           equ V8_PG + 12
KIT_END_PG      equ V1_PG + 8
        ASSERT KIT_END_PG == KIT_END >> 8

ENGINE_PAGE_HI  equ ENGINE_BASE >> 8
ACTION_PAGE_HI  equ ENGINE_PAGE_HI + 1
KT              equ ENGINE_BASE
KT_HI           equ ENGINE_PAGE_HI
KT_COUNTER      equ KT + $FC            ; the half-row being scanned (port high byte)
KT_ROW1         equ KT + $FD            ; A, S, D (bit 2), F, G
KT_ROW4         equ KT + $EF            ; 0, 9 (bit 1), 8, 7, 6
KT_ROW5         equ KT + $DF            ; P, O, I, U, Y
KT_ROW6         equ KT + $BF            ; ENTER (bit 0), L (bit 1), K, J, H
KT_ROW7         equ KT + $7F            ; SPACE (bit 0), SYMBOL SHIFT, M, N, B
PLAY_STOP_KEY_BIT equ 2                 ; D in KT_ROW1
ROW_BASE_XOR    equ $C1                 ; row state offset ^ this = its action base
TRIG_HI         equ ENGINE_PAGE_HI

; Silence: a silent channel reads 8 bytes, then its task points it back at
; the start (see T_CHAN). Channel A is pre-biased, so its silence is $80s.
SILENCE_A       equ ENGINE_BASE + $72   ; 8 x $80
SILENCE_A_PG    equ SILENCE_A >> 8
SILENCE_A_LO    equ SILENCE_A & $FF
SILENCE_BC      equ ACTION_PAGE_HI * 256 ; 8 x $00: the no-op OR block
SILENCE_BC_PG   equ ACTION_PAGE_HI
SILENCE_BC_LO   equ 0

; END_PAT is one silent division (the last byte of engine_page) followed by
; the first byte of action_page ($00, so fetch stays there). While IX points
; into action_page the song is over; nothing else ever points IX there.
END_PAT         equ ENGINE_BASE + $FF
EXIT_PAT        equ ACTION_PAGE_HI * 256
EXIT_HI         equ ACTION_PAGE_HI

; ---- key actions ------------------------------------------------------------
; A row's newly pressed keys (bit set = pressed) OR its action base index an
; AND mask and an OR value applied to the engine's trigger byte D. Every
; key pressed in the same scan acts, so a chord of drums on one half-row
; plays together; when two keys want the same channel the lower bit wins.
; Rows without actions share the no-op pair. Defaults: 1-8 play the voices.
; Rows: 3 = 1,2,3,4,5; 4 = 0,9,8,7,6.
        LUA ALLPASS
          -- {row, bit, and, or}
          KEYS = {
            {3, 0, 0xFE, 0x01},     -- 1: voice 1, channel A
            {3, 1, 0xF1, 0x02},     -- 2: voice 2, channel B
            {3, 2, 0xF1, 0x08},     -- 3: voice 3
            {3, 3, 0xF1, 0x0E},     -- 4: voice 4
            {3, 4, 0x8F, 0x10},     -- 5: voice 5, channel C
            {4, 4, 0x8F, 0x20},     -- 6: voice 6
            {4, 3, 0x8F, 0x30},     -- 7: voice 7
            {4, 2, 0x8F, 0x40},     -- 8: voice 8
          }
          ACTION = {}               -- action page bytes
          for i = 0, 255 do ACTION[i] = nil end
          ROW_BASE = {}
          local function fill_pair(pair, row)
            local or_base, and_base = pair * 64, pair * 64 + 32
            for x = 0, 31 do
              local a, o = 0xFF, 0
              for bit = 4, 0, -1 do -- lowest bit applied last: it wins
                if row and x & (1 << bit) ~= 0 then
                  for _, k in ipairs(KEYS) do
                    if k[1] == row and k[2] == bit then
                      a = a & k[3]
                      o = (o & k[3]) | k[4]
                    end
                  end
                end
              end
              ACTION[or_base + x] = o
              ACTION[and_base + x] = a
            end
            return and_base
          end
          local noop = 0x3F       -- all five key bits already set
          ACTION_PAIRS = 1
          for row = 0, 7 do
            ROW_BASE[row] = noop
            for _, k in ipairs(KEYS) do
              if k[1] == row and ROW_BASE[row] == noop then
                ROW_BASE[row] = fill_pair(ACTION_PAIRS, row)
                ACTION_PAIRS = ACTION_PAIRS + 1
              end
            end
          end
          assert(ACTION_PAIRS <= 4, "more action rows than the page holds")

          -- engine_page
          PAGE, OWNER = {}, {}
          local function put(offset, value, owner)
            assert(OWNER[offset] == nil, string.format(
              "engine_page $%02X: %s collides with %s", offset, owner, tostring(OWNER[offset])))
            PAGE[offset], OWNER[offset] = value & 0xFF, owner
          end
          for row = 0, 7 do
            local state = 0xFF ~ (1 << row)
            put(state, 0xFF, "row state")
            put(state ~ _c("ROW_BASE_XOR"), ROW_BASE[row], "row base")
          end
          put(_c("KT_COUNTER") & 0xFF, 0x7F, "scan counter")
          put(0xFF, 0, "END_PAT")
          -- Division codes after masking with the channel's bits: A = $01,
          -- B = $02/$08/$0E, C = $10/$20/$30/$40. The other values of the B
          -- and C fields are never written; they play silence. The page
          -- after the voice sits at the code, its first page next to it
          -- (below for A, above for B and C).
          local V = {[0x01] = _c("V1_PG"), [0x02] = _c("V2_PG"), [0x08] = _c("V3_PG"),
                     [0x0E] = _c("V4_PG"), [0x10] = _c("V5_PG"), [0x20] = _c("V6_PG"),
                     [0x30] = _c("V7_PG"), [0x40] = _c("V8_PG")}
          local LEN = {[0x01] = 8, [0x02] = 12, [0x08] = 12, [0x0E] = 12,
                       [0x10] = 8, [0x20] = 8, [0x30] = 12, [0x40] = 12}
          local codes = {0x01}
          for c = 0x02, 0x0E, 2 do codes[#codes + 1] = c end
          for c = 0x10, 0x70, 0x10 do codes[#codes + 1] = c end
          for _, c in ipairs(codes) do
            local first, after = _c("SILENCE_BC_PG"), _c("SILENCE_BC_PG")
            if V[c] then first, after = V[c], V[c] + LEN[c] end
            put(c, after, "trigger end")
            put(c == 0x01 and 0x00 or c + 1, first, "trigger start")
          end
          -- Between calls, sjasmplus emits an ordinary run of instructions
          -- or data. Claim those bytes in the same collision map as the
          -- triggers and keyboard, then fill up to the next run.
          local run_start = 0
          function engine_page_until(limit)
            local offset = sj.current_address - _c("ENGINE_BASE")
            assert(offset <= limit, "engine data past next run")
            for i = run_start, offset - 1 do put(i, 0, "engine data") end
            for i = offset, limit - 1 do _pc("db " .. (PAGE[i] or 0)) end
            run_start = limit
          end
        ENDLUA

        ALIGN 256
engine_page:
        ASSERT engine_page == ENGINE_BASE
        LUA ALLPASS
          engine_page_until(0x12)
        ENDLUA

; The initial state of a take fits between two channel C trigger pairs.
; Copied to record_events through last_drum_action_address below.
RECORD_BEFORE_FIRST_STEP equ 2          ; track increments this on the first tick
record_initial_state:
        db 0, 1, RECORD_BEFORE_FIRST_STEP ; events, step position, steps begun
        dw 0                            ; countdown
        db 0, $FF                       ; waiting OR value and AND mask
        dw action_page + 32             ; no-op until a drum is pressed
record_initial_state_end:
        LUA ALLPASS
          engine_page_until(0x22)
        ENDLUA

; Shared NEXT_SLOT endings. A jump into a run of NOPs takes 10 + 4n T,
; plus its ending (0, 7, 9 or 10 T) and RET.
        ds 9, 0
pad_nine:
        ld a,i
        ret
        LUA ALLPASS
          engine_page_until(0x42)
        ENDLUA
eng_reps:       db 0                    ; plays left of the current entry
eng_bg:         db 0                    ; must follow eng_reps
eng_tdir:       db 0                    ; tempo keys at the last division
eng_exit:       db 0
eng_idle:       db 0
eng_endA:       db 0                    ; page where each channel's voice ends
eng_endB:       db 0
eng_endC:       db 0                    ; eng_bg to here: engine_initial_state
eng_nextpat:    dw 0
eng_lpp:        dw 0                    ; next list entry + 1
eng_restart:    dw 0                    ; eng_lpp when the list runs out
        ASSERT eng_bg == eng_reps + 1 && $ == ENGINE_BASE + $50
        LUA ALLPASS
          engine_page_until(0x52)
        ENDLUA

; ---- engine-internal song lists (entries: loops, pattern; 0 ends) ---------
; After a song's own list: one silent division (so the last division gets its
; full length), then EXIT_PAT, which ctl recognises.
tail_list:      db 1
                dw END_PAT
                db 255
                dw EXIT_PAT
                db 0
loop_list:      db 255
                dw 0
                db 0
preview_pat:    db 0, $80
        LUA ALLPASS
          engine_page_until(0x62)
        ENDLUA

; Recording only. Restore this block at the start of each take. The track
; task walks the first three bytes with L. The two waiting bytes form one
; action, just like a key apply (low byte OR value, high byte AND mask).
record_events:                  db 0
record_step_position:           db 1    ; divisions until a step starts, including this one
record_step_start_state:        db 0    ; 0/1 consumed by timer, 2 before the first tick
record_waiting_countdown:       dw 0
record_waiting_or_value:        db 0
record_waiting_and_mask:        db $FF
last_drum_action_address:       dw action_page + 32 ; also captured in previews
record_state_end:
        ASSERT record_initial_state_end - record_initial_state == record_state_end - record_events
engine_stack_pointer: dw 0              ; the caller's SP while the loop runs
        LUA ALLPASS
          engine_page_until(0x72)
        ENDLUA
        ASSERT $ == SILENCE_A
        ds 8, $80
        LUA ALLPASS
          engine_page_until(0x80)
        ENDLUA

; Live play's tables fit between keyboard rows 7 and 6 (the clean slot
; table that eng_start copies is below $8000: engine/setup.asm).
; live_step_table: per visible step (the pattern page fills it), the first
; division's address (high byte 0 when the step is absent), the voices in
; its later divisions, their count (0-47) and the step number.
live_step_table:        ds 8 * 5
        ASSERT high live_step_table == high ($ - 1)
; The voice bit of each legal channel code (slot_live_toggle's live_bit).
; Channel C's codes rotate into 1..4 and use the last four entries.
live_voice_bits:
        db 0,1,2,0,0,0,0,0,4,0,0,0,0,0,8,16,32,64,128
        ASSERT high live_voice_bits == high ($ - 1)
        LUA ALLPASS
          engine_page_until(0xC0)
        ENDLUA
        ds 15, 0
pad_return:
        ret
        ds 12, 0
pad_seven:
        cp 0
        ret
        LUA ALLPASS
          engine_page_until(0xE0)
        ENDLUA
        ds 12, 0
pad_ten:
        jp pad_return
        LUA ALLPASS
          engine_page_until(0xF0)
        ENDLUA
; eng_start copies these to eng_bg..eng_endC: the pattern after the first
; to be worked out, no tempo key, no exit, the idle count, all silent.
engine_initial_state:
        db 1, $FF, 0, IDLE_N, SILENCE_A_PG, SILENCE_BC_PG, SILENCE_BC_PG
ENGINE_INITIAL_STATE_SIZE equ $ - engine_initial_state
        ASSERT ENGINE_INITIAL_STATE_SIZE == eng_endC + 1 - eng_bg
        LUA ALLPASS
          engine_page_until(0x100)
        ENDLUA

; One name_row_cells entry: drum, its code and its row (ui/grid.asm,
; grid_voice_rows; test_engine.py checks them all).
        MACRO NAME_ROW_ENTRY entry_drum, entry_code, entry_row
        ASSERT $ == name_row_cells + (((((entry_code) >> 1) | (((entry_code) & 1) << 7)) ^ (entry_code)) & 31)
        ASSERT ((entry_code) < 9) == ((entry_row) < 8) ; name_row_high's test
        db low (ATTRS + 32 * (entry_row) + VOICE_NAME_LEN)
        ENDM

action_page:
        ASSERT action_page == ACTION_PAGE_HI * 256
        ; Rows without drums OR their five key bits into $3F, always
        ; selecting the same no-op at offsets 63 (AND) and 31 (OR).
        ; Keep 0..7 silent and 32 as the initial no-op AND mask.
        ds 8, 0
live_edit_made:         db 0
; The live capture slot keeps its clock here, in unused action-page bytes.
live_elapsed_update:                    ; 46
        jp z,live_elapsed_count         ; 10
        ld (live_elapsed_step),a        ; 13
        ld hl,2                         ; 10  track saw the step last superframe
        ld (record_superframes_into_step),hl ; 16 = 95
        ret                             ; 10 = 105
        ds 15 - ($ - live_elapsed_update)
live_key_latch_qwert:   db 0
live_paint_request:     db 0
live_remaining:         db 0
live_key_latch_yuiop:   db 0
live_drum_and_mask:     db $FE
live_drum_or_code:      db 1
name_code_shown:        db 1            ; the highlighted name's drum (engine.asm)
        ASSERT name_code_shown == live_drum_or_code + 1 ; head_idle loads both
        ASSERT $ == action_page + 31
        db 0, $FF
; The name highlight's rows (engine.asm, name_lookup), indexed by the
; drum's code hashed, (code rotated right one ^ code) & 31: each the low
; byte of the attribute just past the drum's name. The live variables
; fill the gaps between them.
name_row_cells:
        NAME_ROW_ENTRY 8, $40, 13
        NAME_ROW_ENTRY 1, $01, 4
        ds 1                            ; free
        NAME_ROW_ENTRY 2, $02, 6
        ds 4                            ; free
        NAME_ROW_ENTRY 7, $30, 12
        NAME_ROW_ENTRY 4, $0E, 8
        ds 2                            ; free
        NAME_ROW_ENTRY 3, $08, 7
        ds 3                            ; free
        NAME_ROW_ENTRY 6, $20, 11
live_toggle_and_mask:   db 0
live_toggle_or_code:    db 0
live_paint_step:        dw 0
live_head_cell:         db 0            ; the play head's cell (engine.asm)
        ds 2                            ; free
        NAME_ROW_ENTRY 5, $10, 10
        ds 5                            ; free
        ASSERT $ == action_page + 63
        db $FF
        LUA ALLPASS
          for i = 64, ACTION_PAIRS * 64 - 1 do _pc("db " .. ACTION[i]) end
        ENDLUA
        ASSERT {SILENCE_BC} == 0 && {SILENCE_BC + 2} == 0 && {SILENCE_BC + 4} == 0 && {SILENCE_BC + 6} == 0
        ASSERT ({EXIT_PAT} & $FF) < $80
