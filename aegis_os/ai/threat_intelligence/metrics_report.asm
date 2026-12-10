BITS 64
DEFAULT REL

global aegis_metrics_compute_report

extern aegis_metric_tp
extern aegis_metric_fp
extern aegis_metric_tn
extern aegis_metric_fn

section .text

; RCX = output pointer (4 QWORD values)
; [0] Accuracy basis points
; [8] Precision basis points
; [16] Recall basis points
; [24] F1 basis points
; 10000 = 100.00%
; RAX = 1 success, 0 invalid pointer

aegis_metrics_compute_report:
    test rcx, rcx
    jz .invalid

    push rbx
    push rdi

    mov rdi, rcx

    mov r8,  [rel aegis_metric_tp]
    mov r9,  [rel aegis_metric_fp]
    mov r10, [rel aegis_metric_tn]
    mov r11, [rel aegis_metric_fn]

    ; Accuracy = (TP + TN) / total
    mov rax, r8
    add rax, r10

    mov rbx, r8
    add rbx, r9
    add rbx, r10
    add rbx, r11

    test rbx, rbx
    jz .accuracy_zero

    imul rax, 10000
    xor edx, edx
    div rbx
    mov [rdi], rax
    jmp .precision

.accuracy_zero:
    mov qword [rdi], 0

.precision:
    ; Precision = TP / (TP + FP)
    mov rax, r8
    mov rbx, r8
    add rbx, r9

    test rbx, rbx
    jz .precision_zero

    imul rax, 10000
    xor edx, edx
    div rbx
    mov [rdi+8], rax
    jmp .recall

.precision_zero:
    mov qword [rdi+8], 0

.recall:
    ; Recall = TP / (TP + FN)
    mov rax, r8
    mov rbx, r8
    add rbx, r11

    test rbx, rbx
    jz .recall_zero

    imul rax, 10000
    xor edx, edx
    div rbx
    mov [rdi+16], rax
    jmp .f1

.recall_zero:
    mov qword [rdi+16], 0

.f1:
    ; F1 = 2TP / (2TP + FP + FN)
    mov rax, r8
    shl rax, 1

    mov rbx, rax
    add rbx, r9
    add rbx, r11

    test rbx, rbx
    jz .f1_zero

    imul rax, 10000
    xor edx, edx
    div rbx
    mov [rdi+24], rax
    jmp .done

.f1_zero:
    mov qword [rdi+24], 0

.done:
    mov eax, 1
    pop rdi
    pop rbx
    ret

.invalid:
    xor eax, eax
    ret