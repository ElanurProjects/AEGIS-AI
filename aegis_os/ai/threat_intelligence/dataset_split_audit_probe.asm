bits 64
default rel

extern aegis_dataset_split_audit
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

msg_valid: db "PASS: TRAIN / VALIDATION / TEST SPLITS ACCEPTED", 10, 0
msg_bad:   db "PASS: INVALID SPLIT REJECTED", 10, 0
msg_len:   db "PASS: INVALID RECORD LENGTH REJECTED", 10, 0
msg_fail:  db "FAIL: DATASET SPLIT AUDIT", 10, 0
msg_done:  db "AEGIS DATASET SPLIT AUDIT: RUNTIME PASS", 10, 0

section .text

main:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    lea rcx, [rel records]
    mov edx, 64
    call aegis_dataset_split_audit
    cmp eax, 1
    jne .failure

    lea rcx, [rel msg_valid]
    call printf

    ; Corrupt the fourth record split value.
    mov byte [rel records + 48 + 10], 3

    lea rcx, [rel records]
    mov edx, 64
    call aegis_dataset_split_audit
    test eax, eax
    jnz .failure

    lea rcx, [rel msg_bad]
    call printf

    ; Restore record and submit invalid length.
    mov byte [rel records + 48 + 10], 2

    lea rcx, [rel records]
    mov edx, 63
    call aegis_dataset_split_audit
    test eax, eax
    jnz .failure

    lea rcx, [rel msg_len]
    call printf

    lea rcx, [rel msg_done]
    call printf

    xor eax, eax
    jmp .exit

.failure:
    lea rcx, [rel msg_fail]
    call printf
    mov eax, 1

.exit:
    add rsp, 32
    pop rbp
    ret