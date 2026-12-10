default rel

extern aegis_dataset_add_record
extern aegis_threat_metrics_report

global main

section .text

main:
    sub rsp, 40

    lea rcx, [rel benign_record]
    call aegis_dataset_add_record
    cmp eax, 1
    jne .fail_data

    lea rcx, [rel benign_record_2]
    call aegis_dataset_add_record
    cmp eax, 1
    jne .fail_data

    lea rcx, [rel malicious_record]
    call aegis_dataset_add_record
    cmp eax, 1
    jne .fail_data

    lea rcx, [rel malicious_record_2]
    call aegis_dataset_add_record
    cmp eax, 1
    jne .fail_data

    ; Held-out malicious evaluation.
    mov ecx, 7
    mov edx, 1
    mov r8d, 1
    lea r9, [rel report]
    call aegis_threat_metrics_report
    cmp eax, 1
    jne .fail_malicious

    ; Held-out benign evaluation.
    xor ecx, ecx
    xor edx, edx
    mov r8d, 2
    lea r9, [rel report]
    call aegis_threat_metrics_report
    cmp eax, 0
    jne .fail_benign

    ; Both metrics must now be available.
    cmp qword [rel report+8], 0
    jl .fail_metrics
    cmp qword [rel report+8], 10000
    ja .fail_metrics

    cmp qword [rel report+16], 0
    jl .fail_metrics
    cmp qword [rel report+16], 10000
    ja .fail_metrics

    ; Training split must be rejected.
    mov ecx, 7
    mov edx, 1
    xor r8d, r8d
    lea r9, [rel report]
    call aegis_threat_metrics_report
    cmp eax, 2
    jne .fail_split

    xor eax, eax
    jmp .exit

.fail_data:
    mov eax, 10
    jmp .exit
.fail_malicious:
    mov eax, 20
    jmp .exit
.fail_benign:
    mov eax, 30
    jmp .exit
.fail_metrics:
    mov eax, 40
    jmp .exit
.fail_split:
    mov eax, 50

.exit:
    add rsp, 40
    ret

section .data
align 16

benign_record:
    dq 0
    db 0, 1, 0
    times 5 db 0

benign_record_2:
    dq 0x80
    db 0, 1, 0
    times 5 db 0

malicious_record:
    dq 0x07
    db 1, 1, 0
    times 5 db 0

malicious_record_2:
    dq 0x0F
    db 1, 1, 0
    times 5 db 0

section .bss
align 16
report:
    resb 48