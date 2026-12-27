; =============================================================================
; Text: the TEXT macro, which stores the UI's strings with the text dictionary
;
;       TEXT "SONG     "
;
; stores the string encoded: each word of the dictionary it uses is one
; token code (TEXT_TOKEN_FIRST + the word's index), every other character is
; itself. print_string prints the words of the tokens (ui/screen.asm). The
; macro takes one double-quoted string of printable ASCII and nothing else:
; the control codes and the 0 that ends a string go in db lines around it.
;
; The macro doesn't encode: tools/build.py runs tools/text_dictionary.py over
; every TEXT string in src/ before assembling, and writes each one's bytes
; into build/gen/text_encodings.lua and the words into
; build/gen/text_dictionary.asm (included after ui/screen.asm). The macro
; looks its string up there; a string that isn't there is an error (run
; tools/build.py). See docs/UI.md, "Text".
; =============================================================================

TEXT_TOKEN_FIRST equ $8F                ; the first token: the code after the last glyph

        INCLUDELUA "../build/gen/text_encodings.lua"

        LUA PASS1
        -- text_emit: the bytes of the string in the define TEXT_LITERAL (as
        -- written in the source, quotes included)
        function text_emit()
            local literal = sj.get_define("TEXT_LITERAL")
            local encoded = text_encodings[literal]
            if encoded == nil then
                sj.error("TEXT string not in build/gen/text_encodings.lua (build with tools/build.py)", literal)
                return
            end
            for _, code in ipairs(encoded) do
                sj.add_byte(code)
            end
        end
        ENDLUA

; A macro's arguments don't reach a Lua block in it, so the string goes
; through a define.
        MACRO TEXT literal
        DEFINE+ TEXT_LITERAL literal
        LUA ALLPASS
        text_emit()
        ENDLUA
        ENDM
