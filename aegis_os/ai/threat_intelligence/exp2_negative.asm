default rel

global aegis_exp2_negative_q16

section .text

; RCX = signed Q16.16
; RAX = Q32.32 value of 2^(-abs(x))
; RAX = -1 for invalid INT64_MIN input

aegis_exp2_negative_q16:
    mov rax, 8000000000000000h
    cmp rcx, rax
    je .invalid

    test rcx, rcx
    jns .absolute_ready
    neg rcx

.absolute_ready:
    mov r11, rcx
    mov r8, 100000000h
    lea r9, [rel aegis_exp2_factors]
    xor r10d, r10d

.fraction_loop:
    cmp r10d, 16
    jae .integer_part

    bt r11, r10
    jnc .next_fraction

    mov rax, r8
    mul qword [r9+r10*8]
    shrd rax, rdx, 32
    mov r8, rax

.next_fraction:
    inc r10d
    jmp .fraction_loop

.integer_part:
    mov rcx, r11
    shr rcx, 16
    cmp rcx, 64
    jae .underflow

    mov cl, cl
    shr r8, cl
    mov rax, r8
    ret

.underflow:
    xor eax, eax
    ret

.invalid:
    mov rax, -1
    ret

section .rodata
align 8
aegis_exp2_factors:
    dq 3037000500
    dq 3611622603
    dq 3938502376
    dq 4112874773
    dq 4202935003
    dq 4248701965
    dq 4271771996
    dq 4283353945
    dq 4289156690
    dq 4292061010
    dq 4293513907
    dq 4294240540
    dq 4294603903
    dq 4294785595
    dq 4294876445
    dq 4294921870