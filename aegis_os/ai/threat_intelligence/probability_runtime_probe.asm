default rel

extern aegis_probability_from_log_delta
global main

section .text

main:
    sub rsp, 40

    ; Equal scores = 5000
    xor ecx, ecx
    call aegis_probability_from_log_delta
    cmp rax, 5000
    jne .fail_zero

    ; Positive 1.0 = approximately 6667
    mov rcx, 65536
    call aegis_probability_from_log_delta
    cmp rax, 6660
    jb .fail_positive
    cmp rax, 6670
    ja .fail_positive

    ; Negative 1.0 = approximately 3333
    mov rcx, -65536
    call aegis_probability_from_log_delta
    cmp rax, 3330
    jb .fail_negative
    cmp rax, 3340
    ja .fail_negative

    xor eax, eax
    jmp .exit

.fail_zero:
    mov eax, 10
    jmp .exit

.fail_positive:
    mov eax, 20
    jmp .exit

.fail_negative:
    mov eax, 30

.exit:
    add rsp, 40
    ret