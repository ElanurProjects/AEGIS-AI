bits 64
default rel

global aegis_dataset_validate_schema

; RCX -> 24-byte schema header
; Layout:
; +0  8 bytes magic: AEGISDS1
; +8  DWORD schema version = 1
; +12 DWORD record size = 16
; +16 DWORD feature count = 8
; +20 DWORD reserved = 0
; RAX = 1 valid, 0 invalid

section .text

aegis_dataset_validate_schema:
    test rcx, rcx
    jz .invalid

    cmp dword [rcx], 0x49474541
    jne .invalid
    cmp dword [rcx + 4], 0x31534453
    jne .invalid

    cmp dword [rcx + 8], 1
    jne .invalid

    cmp dword [rcx + 12], 16
    jne .invalid

    cmp dword [rcx + 16], 8
    jne .invalid

    cmp dword [rcx + 20], 0
    jne .invalid

    mov eax, 1
    ret

.invalid:
    xor eax, eax
    ret