default rel

extern aegis_exp2_negative_q16
global aegis_probability_from_log_delta

section .text

; RCX = malicious_log_score - benign_log_score (signed Q16.16)
; RAX = malicious probability in basis points: 0..10000
; 10000 = 100.00%, 7500 = 75.00%

aegis_probability_from_log_delta:
    push rbx
    sub rsp, 32

    mov rbx, rcx
    call aegis_exp2_negative_q16 wrt ..plt
    cmp rax, -1
    je .invalid

    mov r8, rax
    mov r9, 100000000h
    add r9, r8

    test rbx, rbx
    js .negative_delta

    ; P = 1 / (1 + 2^(-delta))
    mov rax, 42949672960000
    xor edx, edx
    div r9
    jmp .finish

.negative_delta:
    ; P = 2^delta / (1 + 2^delta)
    imul rax, r8, 10000
    xor edx, edx
    div r9
    jmp .finish

.invalid:
    mov rax, -1

.finish:
    add rsp, 32
    pop rbx
    ret