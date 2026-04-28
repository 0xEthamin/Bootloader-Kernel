[BITS 16]
[ORG 0x7C00]

STAGE2_SECTORS equ 2
STAGE2_ADDR    equ 0x7E00   ; just after the boot sector

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00

    mov [bootDrive], dl

    ; Load stage2 using LBA Extended Read (int 0x13, ah=0x42).
    ; LBA 0 is the MBR (stage1 itself), so stage2 starts at LBA 1.
    mov si, dap
    mov ah, 0x42
    mov dl, [bootDrive]
    int 0x13
    jc diskError

    ; Give control to stage2
    mov dl, [bootDrive]
    jmp STAGE2_ADDR

; Disk Address Packet for LBA read.
dap:
    db 0x10                       ; size of packet (16 bytes)
    db 0                          ; reserved
    dw STAGE2_SECTORS             ; number of sectors to read
    dw STAGE2_ADDR                ; destination offset
    dw 0                          ; destination segment
    dq 1                          ; starting LBA (right after MBR)

diskError:
    mov si, DISK_ERROR_MSG
    call printString
    jmp $

printString:
    pusha
    mov ah, 0x0E               ; Teletype output
    .loop:
        lodsb                  ; AL = [DS:SI], SI++
        test al, al            ; End of string?
        je .done
        int 0x10               ; Print character in AL
        jmp .loop
    .done:
        popa
        ret

;;;;;;;;;;;; DATA ;;;;;;;;;;;;

bootDrive db 0
DISK_ERROR_MSG db "Disk read error!", 0

times 510-($-$$) db 0
dw 0xaa55