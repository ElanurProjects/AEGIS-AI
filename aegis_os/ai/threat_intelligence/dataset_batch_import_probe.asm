default rel

extern aegis_dataset_import_buffer
extern aegis_training_sample_count
extern aegis_benign_sample_count
extern aegis_malicious_sample_count

global main

section .text

main:
    sub rsp, 40

    ; Import four records in one operation.
    lea rcx, [rel valid_records]
    mov edx, 64
    call aegis_dataset_import_buffer

    cmp rax, 4
    jne .fail_import

    ; Verify class counters.
    cmp qword [rel aegis_training_sample_count], 4
    jne .fail_training

    cmp qword [rel aegis_benign_sample_count], 2
    jne .fail_benign

    cmp qword [rel aegis_malicious_sample_count], 2
    jne .fail_malicious

    ; Invalid record in second batch.
    ; Entire batch must be rejected before insertion.
    lea rcx, [rel invalid_records]
    mov edx, 32
    call aegis_dataset_import_buffer

    cmp rax, -1
    jne .fail_invalid

    ; Training count must remain unchanged.
    cmp qword [rel aegis_training_sample_count], 4
    jne .fail_atomicity

    ; Invalid length must be rejected.
    lea rcx, [rel valid_records]
    mov edx, 63
    call aegis_dataset_import_buffer

    cmp rax, -1
    jne .fail_length

    xor eax, eax
    jmp .exit

.fail_import:
    mov eax, 10
    jmp .exit
.fail_training:
    mov eax, 20
    jmp .exit
.fail_benign:
    mov eax, 30
    jmp .exit
.fail_malicious:
    mov eax, 40
    jmp .exit
.fail_invalid:
    mov eax, 50
    jmp .exit
.fail_atomicity:
    mov eax, 60
    jmp .exit
.fail_length:
    mov eax, 70

.exit:
    add rsp, 40
    ret

section .data
align 16

valid_records:
    ; Benign training record
    dq 0
    db 0, 1, 0
    times 5 db 0

    ; Benign training record
    dq 0x80
    db 0, 1, 0
    times 5 db 0

    ; Malicious training record
    dq 0x07
    db 1, 2, 0
    times 5 db 0

    ; Malicious training record
    dq 0x0F
    db 1, 3, 0
    times 5 db 0

invalid_records:
    ; First record valid
    dq 0x01
    db 0, 1, 0
    times 5 db 0

    ; Second record invalid: class = 2
    dq 0x02
    db 2, 1, 0
    times 5 db 0