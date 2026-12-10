default rel

global aegis_calibration_add
global aegis_calibration_brier
global aegis_calibration_sample_count
global aegis_calibration_squared_error_sum

section .text

; RCX = predicted malicious probability (0..10000)
; RDX = actual label (0 benign, 1 malicious)
; RAX = 1 accepted, 0 rejected

aegis_calibration_add:
    cmp rcx, 10000
    ja .reject

    cmp rdx, 1
    ja .reject

    cmp qword [rel aegis_calibration_sample_count], 0FFFFFFFFh
    jae .reject

    mov r8, rcx
    test edx, edx
    jz .error_ready

    mov r8, 10000
    sub r8, rcx

.error_ready:
    imul r8, r8

    add qword [rel aegis_calibration_squared_error_sum], r8
    inc qword [rel aegis_calibration_sample_count]

    mov eax, 1
    ret

.reject:
    xor eax, eax
    ret

; RAX = Brier score (0..10000)
; RAX = -1 if no samples.

aegis_calibration_brier:
    mov rcx, [rel aegis_calibration_sample_count]
    test rcx, rcx
    jz .empty

    imul rcx, 10000

    mov rax, [rel aegis_calibration_squared_error_sum]
    xor edx, edx
    div rcx
    ret

.empty:
    mov rax, -1
    ret

section .bss
align 8

aegis_calibration_sample_count:
    resq 1

aegis_calibration_squared_error_sum:
    resq 1