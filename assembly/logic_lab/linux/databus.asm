BITS 64
DEFAULT REL

SECTION .text
GLOBAL aegis_bus_pack
GLOBAL aegis_bus_data
GLOBAL aegis_bus_control
GLOBAL aegis_bus_validate_control

; RDI = data (uint32), RSI = control (uint32)
; RAX = control[31:0] | data[31:0]
aegis_bus_pack:
    mov eax, edi
    mov rdx, rsi
    shl rdx, 32
    or rax, rdx
    ret

; RDI = packed bus, EAX = data
aegis_bus_data:
    mov eax, edi
    ret

; RDI = packed bus, EAX = control
aegis_bus_control:
    mov rax, rdi
    shr rax, 32
    ret

; RDI = control signals; bits 0-7 allowed
; EAX = 0 valid, 1 invalid
aegis_bus_validate_control:
    cmp rdi, 0FFh
    ja .invalid
    xor eax, eax
    ret
.invalid:
    mov eax, 1
    ret

SECTION .note.GNU-stack noalloc noexec nowrite progbits
