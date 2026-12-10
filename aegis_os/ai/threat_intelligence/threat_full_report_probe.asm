default rel

extern aegis_dataset_add_record
extern aegis_threat_full_report
extern aegis_calibration_sample_count
extern aegis_reliability_count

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

    ; Validation: malicious sample.
    mov ecx, 7
    mov edx, 1
    mov r8d, 1
    lea r9, [rel report]
    call aegis_threat_full_report
    cmp eax, 1
    jne .fail_malicious

    ; Severity must be 0..3.
    cmp dword [rel report+40], 3
    ja .fail_severity

    ; Recommendation must be 0..3.
    cmp dword [rel report+44], 3
    ja .fail_severity

    ; Test: benign sample.
    xor ecx, ecx
    xor edx, edx
    mov r8d, 2
    lea r9, [rel report]
    call aegis_threat_full_report
    cmp eax, 0
    jne .fail_benign

    ; Exactly two held-out predictions.
    cmp qword [rel aegis_calibration_sample_count], 2
    jne .fail_count

    ; Two reliability observations in total.
    mov rax, [rel aegis_reliability_count]
    add rax, [rel aegis_reliability_count+8]
    add rax, [rel aegis_reliability_count+16]
    add rax, [rel aegis_reliability_count+24]
    add rax, [rel aegis_reliability_count+32]
    add rax, [rel aegis_reliability_count+40]
    add rax, [rel aegis_reliability_count+48]
    add rax, [rel aegis_reliability_count+56]
    add rax, [rel aegis_reliability_count+64]
    add rax, [rel aegis_reliability_count+72]
    cmp rax, 2
    jne .fail_count

    ; Training split must be rejected.
    mov ecx, 7
    mov edx, 1
    xor r8d, r8d
    lea r9, [rel report]
    call aegis_threat_full_report
    cmp eax, 2
    jne .fail_split

    ; Rejected training sample must not be recorded.
    cmp qword [rel aegis_calibration_sample_count], 2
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
.fail_severity:
    mov eax, 40
    jmp .exit
.fail_count:
    mov eax, 50
    jmp .exit
.fail_split:
    mov eax, 60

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