bits 64
default rel

extern aegis_dataset_validate_schema
extern printf
global main

section .data
align 8
schema_header:
    db 'A','E','G','I','S','D','S','1'
    dd 1
    dd 16
    dd 8
    dd 0

msg_valid:   db "PASS: VALID SCHEMA ACCEPTED", 10, 0
msg_version: db "PASS: INVALID VERSION REJECTED", 10, 0
msg_size:    db "PASS: INVALID RECORD SIZE REJECTED", 10, 0
msg_fail:    db "FAIL: SCHEMA VALIDATION", 10, 0
msg_done:    db "AEGIS DATASET SCHEMA: RUNTIME PASS", 10, 0

section .text

main:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    lea rcx, [rel schema_header]
    call aegis_dataset_validate_schema
    cmp eax, 1
    jne .failure

    lea rcx, [rel msg_valid]
    call printf

    ; Invalid schema version must be rejected.
    mov dword [rel schema_header + 8], 2
    lea rcx, [rel schema_header]
    call aegis_dataset_validate_schema
    test eax, eax
    jnz .failure

    lea rcx, [rel msg_version]
    call printf

    ; Restore version, corrupt record size.
    mov dword [rel schema_header + 8], 1
    mov dword [rel schema_header + 12], 32

    lea rcx, [rel schema_header]
    call aegis_dataset_validate_schema
    test eax, eax
    jnz .failure

    lea rcx, [rel msg_size]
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