default rel

extern aegis_dataset_add_record
extern aegis_threat_analyze
global main

section .text

main:
    sub rsp, 40

    lea rcx, [rel benign_record_1]
    call aegis_dataset_add_record
    cmp eax, 1
    jne .fail_dataset

    lea rcx, [rel benign_record_2]
    call aegis_dataset_add_record
    cmp eax, 1
    jne .fail_dataset

    lea rcx, [rel malicious_record_1]
    call aegis_dataset_add_record
    cmp eax, 1
    jne .fail_dataset

    lea rcx, [rel malicious_record_2]
    call aegis_dataset_add_record
    cmp eax, 1
    jne .fail_dataset

    ; Malicious fixture: mask 0x07.
    mov ecx, 7
    lea rdx, [rel result]
    call aegis_threat_analyze

    cmp eax, 1
    jne .fail_malicious
    cmp dword [rel result], 1
    jne .fail_malicious
    cmp dword [rel result+4], 5000
    jbe .fail_malicious

    ; Benign fixture: mask 0.
    xor ecx, ecx
    lea rdx, [rel result]
    call aegis_threat_analyze

    test eax, eax
    jne .fail_benign
    cmp dword [rel result], 0
    jne .fail_benign
    cmp dword [rel result+4], 5000
    jae .fail_benign

    xor eax, eax
    jmp .exit

.fail_dataset:
    mov eax, 10
    jmp .exit

.fail_malicious:
    mov eax, 20
    jmp .exit

.fail_benign:
    mov eax, 30

.exit:
    add rsp, 40
    ret

section .data
align 16

benign_record_1:
    dq 0
    db 0, 1, 0
    times 5 db 0

benign_record_2:
    dq 0x80
    db 0, 1, 0
    times 5 db 0

malicious_record_1:
    dq 0x07
    db 1, 1, 0
    times 5 db 0

malicious_record_2:
    dq 0x0F
    db 1, 1, 0
    times 5 db 0

section .bss
align 16
result:
    resb 32