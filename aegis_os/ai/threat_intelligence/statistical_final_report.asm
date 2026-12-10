bits 64
default rel

global aegis_statistical_final_report

extern aegis_confusion_metrics
extern aegis_calibration_add
extern aegis_calibration_brier
extern aegis_reliability_add
extern aegis_expected_calibration_error

; RCX predictions
; RDX actual labels
; R8 sample count
; R9 output report (48 bytes)
;
; Report:
; +0 TP, +4 FP, +8 TN, +12 FN
; +16 accuracy, +20 precision, +24 recall, +28 F1
; +32 Brier, +36 ECE
; +40 evaluated sample count
; +44 status

section .text

aegis_statistical_final_report:
    test rcx, rcx
    jz .invalid
    test rdx, rdx
    jz .invalid
    test r8, r8
    jz .invalid
    test r9, r9
    jz .invalid
    cmp r8, 4096
    ja .invalid

    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64

    mov r12, rcx
    mov r13, rdx
    mov r14, r8
    mov r15, r9

    ; Clear report.
    xor eax, eax
    mov rcx, 6
    mov rdi, r15
    rep stosq

    ; Confusion matrix and classification metrics.
    mov rcx, r12
    mov rdx, r13
    mov r8, r14
    lea r9, [rsp + 32]
    call aegis_confusion_metrics
    test eax, eax
    jz .failure

    mov eax, [rsp + 32]
    mov [r15], eax
    mov eax, [rsp + 36]
    mov [r15 + 4], eax
    mov eax, [rsp + 40]
    mov [r15 + 8], eax
    mov eax, [rsp + 44]
    mov [r15 + 12], eax
    mov eax, [rsp + 48]
    mov [r15 + 16], eax
    mov eax, [rsp + 52]
    mov [r15 + 20], eax
    mov eax, [rsp + 56]
    mov [r15 + 24], eax
    mov eax, [rsp + 60]
    mov [r15 + 28], eax
    ; Calculate calibration for every prediction.
    xor ebx, ebx

.calibration_loop:
    cmp rbx, r14
    jae .calibration_finish

    movzx ecx, byte [r12 + rbx]
    imul ecx, 10000
    movzx edx, byte [r13 + rbx]

    call aegis_calibration_add
    test eax, eax
    jz .failure

    ; Reliability uses the same prediction and label.
    movzx ecx, byte [r12 + rbx]
    imul ecx, 10000
    movzx edx, byte [r13 + rbx]

    call aegis_reliability_add
    test eax, eax
    jz .failure

    inc rbx
    jmp .calibration_loop

.calibration_finish:
    call aegis_calibration_brier
    cmp rax, -1
    je .failure
    mov [r15 + 32], eax

    call aegis_expected_calibration_error
    cmp rax, -1
    je .failure
    mov [r15 + 36], eax

    mov eax, r14d
    mov [r15 + 40], eax
    mov dword [r15 + 44], 1

    mov eax, 1
    jmp .finish

.failure:
    xor eax, eax

.finish:
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

.invalid:
    xor eax, eax
    ret