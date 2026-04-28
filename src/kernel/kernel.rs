//! Kernel entry point in Rust.
//!
//! This is intentionally minimal: it prints a message to the VGA text buffer
//! and halts. It mirrors what the old C kernel did, but lays the groundwork
//! for a real kernel (VGA writer struct, panic handler, halt loop, etc.).

#![no_std]
#![no_main]

use core::panic::PanicInfo;

/// Standard VGA color codes (low nibble = foreground, high nibble = background).
#[allow(dead_code)]
#[repr(u8)]
#[derive(Clone, Copy)]
pub enum Color {
    Black = 0x0,
    Blue = 0x1,
    Green = 0x2,
    Cyan = 0x3,
    Red = 0x4,
    Purple = 0x5,
    Brown = 0x6,
    Grey = 0x7,
    DarkGrey = 0x8,
    LightBlue = 0x9,
    LightGreen = 0xA,
    LightCyan = 0xB,
    LightRed = 0xC,
    LightPurple = 0xD,
    Yellow = 0xE,
    White = 0xF,
}

const VGA_BUFFER: *mut u16 = 0xb8000 as *mut u16;
const VGA_WIDTH: usize = 80;

/// Build a VGA cell: (background << 12) | (foreground << 8) | char.
const fn vga_entry(c: u8, fg: Color, bg: Color) -> u16 
{
    let color = ((bg as u8) << 4) | (fg as u8);
    ((color as u16) << 8) | c as u16
}

/// Write `s` at row `row`, starting at column 0, with the given colors.
/// Non-ASCII bytes are replaced with '?'.
fn vga_print(row: usize, s: &str, fg: Color, bg: Color) 
{
    let offset = row * VGA_WIDTH;
    for (i, byte) in s.bytes().enumerate() 
    {
        if i >= VGA_WIDTH 
        {
            break;
        }
        let ch = if (0x20..=0x7e).contains(&byte) { byte } else { b'?' };
        unsafe 
        {
            VGA_BUFFER.add(offset + i).write_volatile(vga_entry(ch, fg, bg));
        }
    }
}

/// Clear the whole VGA text buffer.
fn vga_clear(bg: Color) 
{
    let blank = vga_entry(b' ', Color::White, bg);
    for i in 0..(VGA_WIDTH * 25) 
    {
        unsafe { VGA_BUFFER.add(i).write_volatile(blank); }
    }
}


/// Called from `kernel_entry.asm` (which is itself jumped to at 0x100000).
///
/// `extern "C"` so the calling convention matches the SysV AMD64 ABI used
/// by the asm shim. `#[no_mangle]` so the symbol name stays `kernel_main`.
#[no_mangle]
pub extern "C" fn kernel_main() -> ! 
{
    vga_clear(Color::Black);
    vga_print(0, "Hello from Rust, in x86_64 long mode", Color::Green, Color::Black);
    vga_print(2, "Kernel POC: bootloader -> Rust link OK.", Color::LightCyan, Color::Black);

    halt_loop();
}

/// Halt forever. `cli; hlt` in a loop is the standard idiom: HLT can wake
/// on interrupts, so we re-loop in case anything (NMI, etc.) ever wakes us.
fn halt_loop() -> ! 
{
    loop 
    {
        unsafe 
        {
            core::arch::asm!("cli", "hlt", options(nomem, nostack));
        }
    }
}


#[panic_handler]
fn panic(_info: &PanicInfo) -> ! 
{
    vga_print(24, "KERNEL PANIC", Color::White, Color::Red);
    halt_loop()
}