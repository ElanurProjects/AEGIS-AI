bits 64
default rel

extern aegis_dataset_validated_import
extern printf
global main

section .data
align 16

schema_header:
    db 'A','E','G','I','S','D','S','1'
    dd 1
    dd 16
    dd 8
    dd 0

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

msg_import: db "PASS: VALIDATED DATASET IMPORT", 10, 0
msg_split:  db "PASS: INVALID SPLIT BLOCKED BEFORE IMPORT", 10, 0
msg_schema: db "PASS: INVALID SCHEMA BLOCKED", 10, 0
msg_fail:   db "FAIL: VALIDATED IMPORT", 10, 0
msg_done:   db "AEGIS VALIDATED DATASET PIPELINE: RUNTIME PASS", 10, 0

section .text

main:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    ; Valid header and four records.
    lea rcx, [rel schema_header]
    lea rdx, [rel records]
    mov r8d, 64
    call aegis_dataset_validated_import

    cmp rax, 4
    jne .failure

    lea rcx, [rel msg_import]
    call printf

    ; Invalid split must be rejected before import.
    mov byte [rel records + 48 + 10], 3

    lea rcx, [rel schema_header]
    lea rdx, [rel records]
    mov r8d, 64
    call aegis_dataset_validated_import

    cmp rax, -1
    jne .failure

    lea rcx, [rel msg_split]
    call printf

    ; Restore split and invalidate schema version.
    mov byte [rel records + 48 + 10], 2
    mov dword [rel schema_header + 8], 9

    lea rcx, [rel schema_header]
    lea rdx, [rel records]
    mov r8d, 64
    call aegis_dataset_validated_import

    cmp rax, -1
    jne .failure

    lea rcx, [rel msg_schema]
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