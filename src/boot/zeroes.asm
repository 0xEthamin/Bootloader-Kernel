times 40960 db 0   ; 80 sectors of 512 bytes

; Padding to ensure the disk read in stage2 (KERNEL_SECTORS = 64) never
; runs past the end of the image. We add some margin (80 > 64) for safety.