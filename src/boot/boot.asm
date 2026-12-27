; =============================================================================
; boot_main: where the program goes once machine_detect has run (main.asm).
boot_main:
        ld hl,page_main
        jp page_run
