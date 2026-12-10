bits 64
default rel

extern aegis_dataset_integrity_report
extern printf
global main

section .data
align 16

records:
    dq 0
    db 0, 1, 0
    times 5 db 0

    dq 7
    db 1, 2, 0
    times 5 db 0

    dq 3
    db 1, 3, 1
    times 5 db 0

    dq 15
    db 0, 4, 2
    times 5 db 0

align 8
report:
    times 64 db 0

msg1: db "PASS: FOUR UNIQUE RECORDS ACCEPTED", 10, 0
msg2: db "PASS: CLASS AND SPLIT COUNTERS", 10, 0
msg3: db "PASS: FEATURE DISTRIBUTION", 10, 0
msg4: db "PASS: DUPLICATE RECORD REJECTED", 10, 0
msg5: db "PASS: RESERVED FIELD VALIDATION", 10, 0
msgf: db "FAIL: DATASET INTEGRITY", 10, 0
done: db "AEGIS DATASET INTEGRITY: RUNTIME PASS", 10, 0

section .text

main:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    ; Valid four-record dataset.
    lea rcx, [rel records]
    mov edx, 64
    lea r8, [rel report]
    call aegis_dataset_integrity_report

    cmp eax, 1
    jne .failure

    cmp dword [rel report], 4
    jne .failure
    cmp dword [rel report + 4], 2
    jne .failure
    cmp dword [rel report + 8], 2
    jne .failure

    lea rcx, [rel msg1]
    call printf

    ; Split counters: train=2, validation=1, test=1.
    cmp dword [rel report + 12], 2
    jne .failure
    cmp dword [rel report + 16], 1
    jne .failure
    cmp dword [rel report + 20], 1
    jne .failure

    lea rcx, [rel msg2]
    call printf

    ; Feature counters: bit0=3, bit1=3, bit2=2, bit3=1.
    cmp dword [rel report + 32], 3
    jne .failure
    cmp dword [rel report + 36], 3
    jne .failure
    cmp dword [rel report + 40], 2
    jne .failure
    cmp dword [rel report + 44], 1
    jne .failure

    lea rcx, [rel msg3]
    call printf

    ; Create duplicate of first record.
    mov rax, [rel records]
    mov [rel records + 48], rax
    mov eax, [rel records + 8]
    mov [rel records + 56], eax

    lea rcx, [rel records]
    mov edx, 64
    lea r8, [rel report]
    call aegis_dataset_integrity_report

    test eax, eax
    jnz .failure

    cmp dword [rel report + 24], 1
    jne .failure

    lea rcx, [rel msg4]
    call printf

    ; Restore last record, corrupt a reserved byte.
    mov qword [rel records + 48], 15
    mov dword [rel records + 56], 0x00020400
    mov byte [rel records + 63], 1

    lea rcx, [rel records]
    mov edx, 64
    lea r8, [rel report]
    call aegis_dataset_integrity_report

    test eax, eax
    jnz .failure

    cmp dword [rel report + 28], 1
    jne .failure

    lea rcx, [rel msg5]
    call printf

    lea rcx, [rel done]
    call printf

    xor eax, eax
    jmp .exit

.failure:
    lea rcx, [rel msgf]
    call printf
    mov eax, 1

.exit:
    add rsp, 32
    pop rbp
    ret