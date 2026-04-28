/* Linker script for the kernel.
 *
 * The bootloader loads the kernel at physical 0x100000 (1 MB) and jumps
 * there blindly: there is no ELF loader, just a flat binary copy. So we
 * must guarantee that:
 *   - the entry point _start sits at exactly 0x100000;
 *   - all loadable sections are contiguous starting at 0x100000;
 *   - nothing unnecessary (debug info, unwind tables, build IDs) makes it
 *     into the final image.
 *
 * We achieve the layout by placing .text.entry first, then ordering the
 * usual sections after it. The actual flat binary is produced by objcopy
 * from this ELF; objcopy keeps LOAD sections and skips the rest.
 */

ENTRY(_start)

SECTIONS
{
    . = 0x100000;

    /* The entry shim must be first so _start lives at 0x100000 */
    .text : ALIGN(16)
    {
        *(.text.entry)
        *(.text .text.*)
    }

    .rodata : ALIGN(16)
    {
        *(.rodata .rodata.*)
    }

    .data : ALIGN(16)
    {
        *(.data .data.*)
    }

    /* .bss is zero-initialized memory. objcopy -O binary does not write
     * .bss bytes to the output file, so this stays cheap on disk. */
    .bss : ALIGN(16)
    {
        *(COMMON)
        *(.bss .bss.*)
    }

    /* Drop everything we don't want in the kernel image */
    /DISCARD/ :
    {
        *(.eh_frame)
        *(.eh_frame_hdr)
        *(.note .note.*)
        *(.comment)
        *(.gnu.build-id)
        *(.gcc_except_table)
        *(.debug_*)
    }
}
