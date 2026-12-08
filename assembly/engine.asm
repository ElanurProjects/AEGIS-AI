
bits 64
default rel

section .text

global aegis_add
global aegis_sub
global aegis_mul
global aegis_div
global aegis_mod
global aegis_and
global aegis_or
global aegis_xor
global aegis_not
global aegis_neg
global aegis_inc
global aegis_dec
global aegis_shl
global aegis_shr
global aegis_cmp_flags
global aegis_test_flags
global aegis_stack_add

; Arithmetic

aegis_add:
    mov rax, rcx
    add rax, rdx
    ret

aegis_sub:
    mov rax, rcx
    sub rax, rdx
    ret

aegis_mul:
    mov rax, rcx
    imul rax, rdx
    ret

; Unsigned division
; Division by zero returns 0.

aegis_div:
    test rdx, rdx
    jz .div_zero
    mov r8, rdx
    mov rax, rcx
    xor edx, edx
    div r8
    ret
.div_zero:
    xor eax, eax
    ret

; Unsigned remainder

aegis_mod:
    test rdx, rdx
    jz .mod_zero
    mov r8, rdx
    mov rax, rcx
    xor edx, edx
    div r8
    mov rax, rdx
    ret
.mod_zero:
    xor eax, eax
    ret

; Logical operations

aegis_and:
    mov rax, rcx
    and rax, rdx
    ret

aegis_or:
    mov rax, rcx
    or rax, rdx
    ret

aegis_xor:
    mov rax, rcx
    xor rax, rdx
    ret

aegis_not:
    mov rax, rcx
    not rax
    ret

aegis_neg:
    mov rax, rcx
    neg rax
    ret

; Increment / decrement

aegis_inc:
    mov rax, rcx
    inc rax
    ret

aegis_dec:
    mov rax, rcx
    dec rax
    ret

; Shift operations

aegis_shl:
    mov rax, rcx
    mov ecx, edx
    shl rax, cl
    ret

aegis_shr:
    mov rax, rcx
    mov ecx, edx
    shr rax, cl
    ret

; CMP flags:
; bit 0 = CF
; bit 1 = ZF
; bit 2 = SF
; bit 3 = OF

aegis_cmp_flags:
    cmp rcx, rdx

    setc al
    setz r10b
    sets r11b
    seto r9b

    movzx eax, al

    movzx r10d, r10b
    shl r10d, 1
    or eax, r10d

    movzx r11d, r11b
    shl r11d, 2
    or eax, r11d

    movzx r9d, r9b
    shl r9d, 3
    or eax, r9d

    ret

; TEST flags:
; bit 0 = ZF
; bit 1 = SF
; bit 2 = PF

aegis_test_flags:
    test rcx, rdx

    setz al
    sets r10b
    setp r11b

    movzx eax, al

    movzx r10d, r10b
    shl r10d, 1
    or eax, r10d

    movzx r11d, r11b
    shl r11d, 2
    or eax, r11d

    ret

; Real stack PUSH / POP operation

aegis_stack_add:
    push rcx
    push rdx
    pop r10
    pop rax
    add rax, r10
    ret
