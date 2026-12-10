bits 64
default rel

global aegis_dataset_split_audit

; RCX = pointer to contiguous 16-byte records
; RDX = total byte length
; RAX = 1 valid, 0 invalid
;
; Record:
; +8 class: 0 benign, 1 malicious
; +9 source: 1..4
; +10 split: 0 train, 1 validation, 2 test

section .text

aegis_dataset_split_audit:
    test rcx, rcx
    jz .invalid

    test rdx, rdx
    jz .invalid

    cmp rdx, 65536
    ja .invalid

    test rdx, 15
    jnz .invalid

    push rbx
    push rsi
    push r12
    push r13

    mov r12, rcx
    mov r13, rdx
    shr r13, 4
    xor ebx, ebx

.loop:
    cmp rbx, r13
    jae .valid

    mov rax, rbx
    shl rax, 4
    lea rsi, [r12 + rax]

    cmp qword [rsi], 255
    ja .bad

    cmp byte [rsi + 8], 1
    ja .bad

    cmp byte [rsi + 9], 1
    jb .bad
    cmp byte [rsi + 9], 4
    ja .bad

    cmp byte [rsi + 10], 2
    ja .bad

    inc rbx
    jmp .loop

.valid:
    mov eax, 1
    jmp .finish

.bad:
    xor eax, eax

.finish:
    pop r13
    pop r12
    pop rsi
    pop rbx
    ret

.invalid:
    xor eax, eax
    ret