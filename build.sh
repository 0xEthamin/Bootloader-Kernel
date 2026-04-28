#!/usr/bin/env bash
#
# Build the bootloader + Rust kernel and run it under QEMU.
#
# Pipeline:
#   1. nasm    -> stage1.bin, stage2.bin    (real-mode boot)
#   2. dd      -> boot.bin                  (stage1 + stage2 padded to 3 sectors)
#   3. nasm    -> kernel_entry.o            (long-mode entry shim, ELF64)
#   4. cargo   -> libkernel.a               (Rust static library)
#   5. ld      -> full_kernel.elf           (linked with src/kernel/linker.ld)
#   6. objcopy -> full_kernel.bin           (flat binary extracted from the ELF)
#   7. cat     -> OS.bin                    (boot + kernel + zero padding)
#   8. qemu    -> run it
#
# Requires: nasm, x86_64-elf-{ld,objcopy,objdump} (or system ld/objcopy with
# elf_x86_64 emulation), cargo nightly, qemu-system-x86_64.

set -euo pipefail

# Cross binutils (same path as the original setup script)
export PATH="$PATH:/usr/local/x86_64elfgcc/bin"

# Pick whichever linker / objcopy is available
if command -v x86_64-elf-ld >/dev/null 2>&1; then
    LD=x86_64-elf-ld
elif command -v ld >/dev/null 2>&1; then
    LD="ld -m elf_x86_64"
else
    echo "Error: no suitable linker found (need x86_64-elf-ld or ld)" >&2
    exit 1
fi

if command -v x86_64-elf-objcopy >/dev/null 2>&1; then
    OBJCOPY=x86_64-elf-objcopy
else
    OBJCOPY=objcopy
fi

mkdir -p Binaries

echo "==> Assembling bootloader stages"
nasm src/boot/stage1.asm -f bin -o Binaries/stage1.bin
nasm src/boot/stage2.asm -f bin -o Binaries/stage2.bin

echo "==> Building boot.bin (3 sectors: 1 stage1 + 2 stage2)"
dd if=/dev/zero          of=Binaries/boot.bin bs=512 count=3        status=none
dd if=Binaries/stage1.bin of=Binaries/boot.bin        conv=notrunc   status=none
dd if=Binaries/stage2.bin of=Binaries/boot.bin seek=1 conv=notrunc   status=none

echo "==> Assembling padding"
nasm src/boot/zeroes.asm -f bin -o Binaries/zeroes.bin

echo "==> Assembling kernel entry shim (ELF64)"
nasm src/kernel/kernel_entry.asm -f elf64 -o Binaries/kernel_entry.o

echo "==> Building Rust kernel (release)"
cargo build --release

RUST_LIB="target/x86_64-unknown-none/release/libkernel.a"
if [ ! -f "$RUST_LIB" ]; then
    echo "Error: $RUST_LIB not found; cargo build did not produce expected output" >&2
    exit 1
fi

echo "==> Linking kernel ELF"
# --gc-sections drops unused sections (Rust pulls in some it never uses).
# --whole-archive forces the linker to keep _start and kernel_main even
# though they're "only" referenced from asm.
$LD \
    -T src/kernel/linker.ld \
    --gc-sections \
    -o Binaries/full_kernel.elf \
    Binaries/kernel_entry.o \
    --whole-archive "$RUST_LIB" --no-whole-archive

echo "==> Extracting flat binary"
$OBJCOPY -O binary Binaries/full_kernel.elf Binaries/full_kernel.bin

# Sanity check: kernel must fit in the sectors we read from disk (KERNEL_SECTORS=64)
KERNEL_SIZE=$(stat -c%s Binaries/full_kernel.bin 2>/dev/null || stat -f%z Binaries/full_kernel.bin)
KERNEL_LIMIT=$((64 * 512))
echo "    kernel size: $KERNEL_SIZE bytes (limit: $KERNEL_LIMIT)"
if [ "$KERNEL_SIZE" -gt "$KERNEL_LIMIT" ]; then
    echo "Error: kernel is bigger than KERNEL_SECTORS*512. Bump KERNEL_SECTORS in stage2.asm" >&2
    exit 1
fi

echo "==> Assembling final disk image"
cat Binaries/boot.bin Binaries/full_kernel.bin Binaries/zeroes.bin > Binaries/OS.bin

# Cleanup intermediates (matches the original build.sh behavior)
find Binaries -type f ! -name OS.bin -delete

echo "==> Booting in QEMU"
qemu-system-x86_64 \
    -drive format=raw,file=Binaries/OS.bin,index=0,if=ide \
    -m 128M \
    -display sdl \
    -serial stdio