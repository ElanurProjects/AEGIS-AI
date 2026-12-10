default rel

extern aegis_probability_policy

global main

section .text

main:
    sub rsp, 40

    ; 10% -> LOW
    mov ecx, 1000
    lea rdx, [rel result]
    call aegis_probability_policy
    cmp eax, 0
    jne .fail_low
    cmp dword [rel result+4], 0
    jne .fail_low

    ; 20% boundary -> LOW
    mov ecx, 2000
    lea rdx, [rel result]
    call aegis_probability_policy
    cmp eax, 0
    jne .fail_low

    ; 20.01% -> GUARDED
    mov ecx, 2001
    lea rdx, [rel result]
    call aegis_probability_policy
    cmp eax, 1
    jne .fail_guarded

    ; 50% boundary -> GUARDED
    mov ecx, 5000
    lea rdx, [rel result]
    call aegis_probability_policy
    cmp eax, 1
    jne .fail_guarded

    ; 50.01% -> HIGH
    mov ecx, 5001
    lea rdx, [rel result]
    call aegis_probability_policy
    cmp eax, 2
    jne .fail_high

    ; 75% boundary -> HIGH
    mov ecx, 7500
    lea rdx, [rel result]
    call aegis_probability_policy
    cmp eax, 2
    jne .fail_high

    ; 75.01% -> CRITICAL
    mov ecx, 7501
    lea rdx, [rel result]
    call aegis_probability_policy
    cmp eax, 3
    jne .fail_critical
    cmp dword [rel result+4], 3
    jne .fail_critical

    ; 100% -> CRITICAL
    mov ecx, 10000
    lea rdx, [rel result]
    call aegis_probability_policy
    cmp eax, 3
    jne .fail_critical

    ; Invalid probability must be rejected.
    mov ecx, 10001
    lea rdx, [rel result]
    call aegis_probability_policy
    cmp rax, -1
    jne .fail_invalid

    ; Null output must be rejected.
    xor ecx, ecx
    xor edx, edx
    call aegis_probability_policy
    cmp rax, -1
    jne .fail_invalid

    xor eax, eax
    jmp .exit

.fail_low:
    mov eax, 10
    jmp .exit
.fail_guarded:
    mov eax, 20
    jmp .exit
.fail_high:
    mov eax, 30
    jmp .exit
.fail_critical:
    mov eax, 40
    jmp .exit
.fail_invalid:
    mov eax, 50

.exit:
    add rsp, 40
    ret

section .bss
align 8
result:
    resb 8