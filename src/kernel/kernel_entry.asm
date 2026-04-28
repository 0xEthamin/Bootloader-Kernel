; This is the very first thing executed at 0x100000 once we're in long mode.
; The linker script places this section first, so the entry point lives at
; exactly KERNEL_ADDR. We then call into Rust.

[BITS 64]

; Mark the stack as non-executable to silence ld's warning.
; (We're a kernel — there's no userspace stack policy here — but ld complains.)
section .note.GNU-stack noalloc noexec nowrite progbits

section .text.entry          ; placed first by the linker script

global _start
extern kernel_main           ; defined in Rust (see kernel.rs)

_start:
    ; DEBUG: write 'R' directly to VGA buffer to confirm we reached _start
    mov word [0xb8000 + 10], 0x0F52  ; 'R' white on black at column 5

    ; The bootloader has already set up RSP for us.
    ; Just call the Rust entry point. If it ever returns, hang.
    call kernel_main

.hang:
    cli
    hlt
    jmp .hang