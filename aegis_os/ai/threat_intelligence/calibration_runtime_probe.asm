default rel

extern aegis_calibration_add
extern aegis_calibration_brier
extern aegis_calibration_sample_count

global main

section .text

main:
    sub rsp, 40

    ; 80% prediction, actual malicious.
    mov ecx, 8000
    mov edx, 1
    call aegis_calibration_add
    cmp eax, 1
    jne .fail_add

    ; 20% prediction, actual benign.
    mov ecx, 2000
    xor edx, edx
    call aegis_calibration_add
    cmp eax, 1
    jne .fail_add

    ; Both errors are 0.2; Brier score = 400.
    call aegis_calibration_brier
    cmp rax, 400
    jne .fail_score

    cmp qword [rel aegis_calibration_sample_count], 2
    jne .fail_count

    ; Invalid probability must be rejected.
    mov ecx, 10001
    xor edx, edx
    call aegis_calibration_add
    test eax, eax
    jnz .fail_invalid

    cmp qword [rel aegis_calibration_sample_count], 2
    jne .fail_count

    xor eax, eax
    jmp .exit

.fail_add:
    mov eax, 10
    jmp .exit

.fail_score:
    mov eax, 20
    jmp .exit

.fail_count:
    mov eax, 30
    jmp .exit

.fail_invalid:
    mov eax, 40

.exit:
    add rsp, 40
    ret