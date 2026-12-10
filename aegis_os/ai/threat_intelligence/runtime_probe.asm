default rel

extern aegis_dataset_add_record
extern aegis_threat_classify
extern aegis_training_sample_count
extern aegis_benign_sample_count
extern aegis_malicious_sample_count

global main

section .text

main:
    sub rsp, 40

    ; Add benign training record: mask 0
    lea rcx, [rel record_benign_1]
    call aegis_dataset_add_record
    cmp eax, 1
    jne .fail_add

    ; Add benign training record: mask 0x80
    lea rcx, [rel record_benign_2]
    call aegis_dataset_add_record
    cmp eax, 1
    jne .fail_add

    ; Add malicious training record: mask 0x07
    lea rcx, [rel record_malicious_1]
    call aegis_dataset_add_record
    cmp eax, 1
    jne .fail_add

    ; Add malicious training record: mask 0x0F
    lea rcx, [rel record_malicious_2]
    call aegis_dataset_add_record
    cmp eax, 1
    jne .fail_add

    ; Verify training counters
    cmp qword [rel aegis_training_sample_count], 4
    jne .fail_counters

    cmp qword [rel aegis_benign_sample_count], 2
    jne .fail_counters

    cmp qword [rel aegis_malicious_sample_count], 2
    jne .fail_counters

    ; Classify malicious feature mask 0x07
    mov ecx, 7
    lea rdx, [rel classification_result]
    call aegis_threat_classify

    cmp eax, 1
    jne .fail_malicious

    cmp dword [rel classification_result+16], 1
    jne .fail_malicious

    ; Classify benign feature mask 0x00
    xor ecx, ecx
    lea rdx, [rel classification_result]
    call aegis_threat_classify

    test eax, eax
    jne .fail_benign

    cmp dword [rel classification_result+16], 0
    jne .fail_benign

    xor eax, eax
    jmp .exit

.fail_add:
    mov eax, 10
    jmp .exit

.fail_counters:
    mov eax, 20
    jmp .exit

.fail_malicious:
    mov eax, 30
    jmp .exit

.fail_benign:
    mov eax, 40

.exit:
    add rsp, 40
    ret

section .data

align 16
record_benign_1:
    dq 0
    db 0, 1, 0
    times 5 db 0

record_benign_2:
    dq 0x80
    db 0, 1, 0
    times 5 db 0

record_malicious_1:
    dq 0x07
    db 1, 1, 0
    times 5 db 0

record_malicious_2:
    dq 0x0F
    db 1, 1, 0
    times 5 db 0

section .bss
align 16
classification_result:
    resb 32