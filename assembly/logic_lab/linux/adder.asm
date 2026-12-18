bits 64
default rel

section .text

global aegis_half_adder
global aegis_full_adder

; System V ABI:
; RDI=A, RSI=B
; EAX bit 0=SUM, bit 1=CARRY
; Invalid input: 0xFFFFFFFF

aegis_half_adder:
    cmp rdi, 1
    ja .half_invalid
    cmp rsi, 1
    ja .half_invalid

    mov eax, edi
    xor eax, esi
    mov ecx, edi
    and ecx, esi
    shl ecx, 1
    or eax, ecx
    ret

.half_invalid:
    mov eax, 0FFFFFFFFh
    ret

; System V ABI:
; RDI=A, RSI=B, RDX=CARRY-IN

aegis_full_adder:
    cmp rdi, 1
    ja .full_invalid
    cmp rsi, 1
    ja .full_invalid
    cmp rdx, 1
    ja .full_invalid

    mov eax, edi
    add eax, esi
    add eax, edx

    mov ecx, eax
    and eax, 1
    shr ecx, 1
    and ecx, 1
    shl ecx, 1
    or eax, ecx
    ret

.full_invalid:
    mov eax, 0FFFFFFFFh
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
