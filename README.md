# x86 Bootloader + Rust Kernel

A complete x86 boot chain that goes from the BIOS all the way to a
freestanding Rust kernel running in 64-bit long mode.

## What it does

1. **Stage 1** (`src/boot/stage1.asm`) — 512-byte MBR. Reads stage 2 from
   disk via LBA and jumps to it.
2. **Stage 2** (`src/boot/stage2.asm`) — Loads the kernel, sets up the
   GDT, enables the A20 line, switches to 32-bit protected mode, checks
   for CPUID and long mode support, builds identity-mapped page tables
   for the first 2 MB, switches to 64-bit long mode, sets up a stack,
   and jumps to the kernel at `0x100000`.
3. **Kernel** (`src/kernel/kernel.rs`) — A `no_std` Rust kernel that
   prints to the VGA text buffer and halts. The entry point is a small
   asm shim (`kernel_entry.asm`) that calls into Rust.

The bootloader is split in two stages because the work needed to reach
long mode doesn't fit in the 512 bytes of an MBR.

## Build & run

Requires `nasm`, `qemu-system-x86_64`, `cargo` (nightly with `rust-src`),
and either `x86_64-elf-binutils` or the system `binutils` (`ld`,
`objcopy`).

```sh
rustup toolchain install nightly
rustup default nightly
rustup component add rust-src --toolchain nightly

./build.sh
```

`build.sh` assembles the bootloader, builds the Rust kernel as a
staticlib, links everything with `src/kernel/linker.ld`, extracts a
flat binary with `objcopy`, concatenates it all into `Binaries/OS.bin`,
and boots it under QEMU.

## Project layout

```
.
├── build.sh                     # full build + run pipeline
├── Cargo.toml                   # Rust kernel crate (staticlib)
├── .cargo/config.toml           # build-std for x86_64-unknown-none
└── src/
    ├── boot/
    │   ├── stage1.asm           # MBR, loads stage 2
    │   ├── stage2.asm           # PM/LM transition, calls kernel
    │   └── zeroes.asm           # disk image padding
    └── kernel/
        ├── kernel.rs            # Rust kernel entry (no_std)
        ├── kernel_entry.asm     # asm shim that calls kernel_main
        └── linker.ld            # section layout for the flat binary
```

## Notes

- Disk reads use LBA Extended Read (`int 0x13 ah=0x42`) for consistent
  behavior across floppy and HDD emulation.
- The kernel is built for the built-in `x86_64-unknown-none` Rust
  target. No custom target JSON is required.
- See `RAPPORT.md` for a detailed write-up of the C → Rust port,
  including bugs encountered and how they were fixed.