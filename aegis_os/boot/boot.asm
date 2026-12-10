BITS 16
; DIAG_MARKERS_B12J
ORG 0x7C00

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    sti

    mov [boot_drive], dl
    mov al, 'B'
    mov ah, 0x0E
    int 0x10

    ; Load first 64 sectors to physical 0x8000
    mov si, disk_packet
    mov ah, 0x42
    mov dl, [boot_drive]
    int 0x13
    jc disk_error

    mov al, '1'
    mov ah, 0x0E
    int 0x10
    ; Load next 64 sectors to physical 0x10000
    mov si, disk_packet2
    mov ah, 0x42
    mov dl, [boot_drive]
    int 0x13
    jc disk_error

    mov al, '2'
    mov ah, 0x0E
    int 0x10
    ; Load third 64 sectors to physical 0x20000
    mov si, disk_packet3
    mov ah, 0x42
    mov dl, [boot_drive]
    int 0x13
    jc disk_error

    mov al, '3'
    mov ah, 0x0E
    int 0x10
    ; Transfer control to the loaded kernel
    ; Load final 12 sectors to physical 0x20000
    mov si, disk_packet4
    mov ah, 0x42
    mov dl, [boot_drive]
    int 0x13
    jc disk_error

    mov al, '4'
    mov ah, 0x0E
    int 0x10
    mov al, 'J'
    mov ah, 0x0E
    int 0x10
    jmp 0x0000:0x8000

disk_error:
    mov si, error_message

.print_error:
    lodsb
    test al, al
    jz .halt

    mov ah, 0x0E
    int 0x10
    jmp .print_error

.halt:
    cli
    hlt
    jmp .halt

boot_drive:
    db 0

align 4
disk_packet:
    db 0x10
    db 0
    dw 64
    dw 0x8000
    dw 0x0000
    dq 1

disk_packet2:
    db 0x10
    db 0
    dw 64
    dw 0x0000
    dw 0x1000
    dq 65

disk_packet3:
    db 0x10
    db 0
    dw 64
    dw 0x0000
    dw 0x1800
    dq 129
disk_packet4:
    db 0x10
    db 0
    dw 64
    dw 0x0000
    dw 0x2000
    dq 193
error_message:
    db 'AEGIS: DISK READ ERROR', 0

times 510-($-$$) db 0
dw 0xAA55




