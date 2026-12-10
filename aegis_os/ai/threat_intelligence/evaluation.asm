BITS 64
DEFAULT REL

%define CLASS_BENIGN       0
%define CLASS_MALICIOUS    1

global aegis_metrics_reset
global aegis_metrics_add
global aegis_metrics_snapshot

global aegis_metric_tp
global aegis_metric_fp
global aegis_metric_tn
global aegis_metric_fn

section .bss
align 8
aegis_metric_tp: resq 1
aegis_metric_fp: resq 1
aegis_metric_tn: resq 1
aegis_metric_fn: resq 1

section .text

; Reset all evaluation counters.
; RAX = 1
aegis_metrics_reset:
    mov qword [rel aegis_metric_tp], 0
    mov qword [rel aegis_metric_fp], 0
    mov qword [rel aegis_metric_tn], 0
    mov qword [rel aegis_metric_fn], 0
    mov eax, 1
    ret

; RCX = actual label
; RDX = predicted label
; Both must be 0 (benign) or 1 (malicious).
; RAX = 1 accepted, 0 invalid.

aegis_metrics_add:
    cmp ecx, CLASS_MALICIOUS
    ja .invalid

    cmp edx, CLASS_MALICIOUS
    ja .invalid

    test ecx, ecx
    jz .actual_benign

    ; Actual malicious
    test edx, edx
    jz .false_negative

    inc qword [rel aegis_metric_tp]
    jmp .accepted

.false_negative:
    inc qword [rel aegis_metric_fn]
    jmp .accepted

.actual_benign:
    test edx, edx
    jnz .false_positive

    inc qword [rel aegis_metric_tn]
    jmp .accepted

.false_positive:
    inc qword [rel aegis_metric_fp]

.accepted:
    mov eax, 1
    ret

.invalid:
    xor eax, eax
    ret

; RCX = output pointer to four QWORD values:
; [0] TP, [8] FP, [16] TN, [24] FN
; RAX = 1 success, 0 invalid pointer.

aegis_metrics_snapshot:
    test rcx, rcx
    jz .snapshot_invalid

    mov rax, [rel aegis_metric_tp]
    mov [rcx], rax

    mov rax, [rel aegis_metric_fp]
    mov [rcx+8], rax

    mov rax, [rel aegis_metric_tn]
    mov [rcx+16], rax

    mov rax, [rel aegis_metric_fn]
    mov [rcx+24], rax

    mov eax, 1
    ret

.snapshot_invalid:
    xor eax, eax
    ret

; Calculate evaluation metrics.
; RCX = output pointer (four QWORD values):
; [0] accuracy, [8] precision, [16] recall, [24] F1
; Values are basis points: 10000 = 100.00%.
; RAX = 1 success, 0 invalid pointer.

aegis_metrics_calculate:
    test rcx, rcx
    jz .calc_invalid

    mov r8, rcx

    ; Accuracy = (TP + TN) / (TP + FP + TN + FN)
    mov rax, [rel aegis_metric_tp]
    add rax, [rel aegis_metric_tn]

    mov r11, [rel aegis_metric_tp]
    add r11, [rel aegis_metric_fp]
    add r11, [rel aegis_metric_tn]
    add r11, [rel aegis_metric_fn]

    test r11, r11
    jz .accuracy_zero

    mov r10, 10000
    mul r10
    div r11
    mov [r8], rax
    jmp .precision

.accuracy_zero:
    mov qword [r8], 0

.precision:
    ; Precision = TP / (TP + FP)
    mov rax, [rel aegis_metric_tp]
    mov r11, rax
    add r11, [rel aegis_metric_fp]

    test r11, r11
    jz .precision_zero

    mov r10, 10000
    mul r10
    div r11
    mov [r8+8], rax
    jmp .recall

.precision_zero:
    mov qword [r8+8], 0

.recall:
    ; Recall = TP / (TP + FN)
    mov rax, [rel aegis_metric_tp]
    mov r11, rax
    add r11, [rel aegis_metric_fn]

    test r11, r11
    jz .recall_zero

    mov r10, 10000
    mul r10
    div r11
    mov [r8+16], rax
    jmp .f1

.recall_zero:
    mov qword [r8+16], 0

.f1:
    ; F1 = 2*TP / (2*TP + FP + FN)
    mov rax, [rel aegis_metric_tp]
    mov r11, rax
    shl rax, 1
    shl r11, 1
    add r11, [rel aegis_metric_fp]
    add r11, [rel aegis_metric_fn]

    test r11, r11
    jz .f1_zero

    mov r10, 10000
    mul r10
    div r11
    mov [r8+24], rax
    jmp .calc_success

.f1_zero:
    mov qword [r8+24], 0

.calc_success:
    mov eax, 1
    ret

.calc_invalid:
    xor eax, eax
    ret