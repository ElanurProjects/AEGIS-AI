default rel

extern aegis_reliability_add
extern aegis_expected_calibration_error
extern aegis_reliability_reset
extern aegis_reliability_count
extern aegis_reliability_positive_count

global main

section .text
main:
    sub rsp, 40

    ; 80% prediction, malicious outcome.
    mov ecx, 8000
    mov edx, 1
    call aegis_reliability_add
    cmp eax, 1
    jne .fail_add

    ; 20% prediction, benign outcome.
    mov ecx, 2000
    xor edx, edx
    call aegis_reliability_add
    cmp eax, 1
    jne .fail_add

    ; ECE expected: 2000 basis points.
    call aegis_expected_calibration_error
    cmp rax, 2000
    jne .fail_ece

    ; Bin 8: one positive record.
    cmp qword [rel aegis_reliability_count+64], 1
    jne .fail_bins
    cmp qword [rel aegis_reliability_positive_count+64], 1
    jne .fail_bins

    ; Probability 10000 must be accepted into bin 9.
    mov ecx, 10000
    mov edx, 1
    call aegis_reliability_add
    cmp eax, 1
    jne .fail_boundary

    cmp qword [rel aegis_reliability_count+72], 1
    jne .fail_boundary

    ; Reset all bins.
    call aegis_reliability_reset

    cmp qword [rel aegis_reliability_count+64], 0
    jne .fail_reset
    cmp qword [rel aegis_reliability_count+72], 0
    jne .fail_reset

    call aegis_expected_calibration_error
    cmp rax, -1
    jne .fail_reset

    xor eax, eax
    jmp .exit

.fail_add:
    mov eax, 10
    jmp .exit
.fail_ece:
    mov eax, 20
    jmp .exit
.fail_bins:
    mov eax, 30
    jmp .exit
.fail_boundary:
    mov eax, 40
    jmp .exit
.fail_reset:
    mov eax, 50

.exit:
    add rsp, 40
    ret