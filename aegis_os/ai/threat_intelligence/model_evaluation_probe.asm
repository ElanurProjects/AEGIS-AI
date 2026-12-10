bits 64
default rel

extern aegis_dataset_class_balance
extern aegis_confusion_metrics
extern printf
global main

section .data

align 16
records:
    dq 1
    db 0, 1, 0
    times 5 db 0

    dq 2
    db 0, 1, 0
    times 5 db 0

    dq 3
    db 0, 1, 0
    times 5 db 0

    dq 7
    db 1, 2, 0
    times 5 db 0

    dq 15
    db 1, 2, 0
    times 5 db 0

align 8
balance_report:
    times 12 db 0

predictions:
    db 1, 1, 0, 0, 1

actual:
    db 1, 0, 0, 1, 1

align 8
metrics_report:
    times 32 db 0

msg1: db "PASS: CLASS BALANCE REPORT", 10, 0
msg2: db "PASS: CONFUSION MATRIX TP=2 FP=1 TN=1 FN=1", 10, 0
msg3: db "PASS: ACCURACY / PRECISION / RECALL / F1", 10, 0
msg4: db "PASS: INVALID LABEL REJECTED", 10, 0
msgf: db "FAIL: MODEL EVALUATION", 10, 0
done: db "AEGIS MODEL EVALUATION: RUNTIME PASS", 10, 0

section .text

main:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    ; Class balance: 3 benign, 2 malicious.
    lea rcx, [rel records]
    mov edx, 80
    lea r8, [rel balance_report]
    call aegis_dataset_class_balance

    cmp eax, 1
    jne .failure

    cmp dword [rel balance_report], 3
    jne .failure
    cmp dword [rel balance_report + 4], 2
    jne .failure
    cmp dword [rel balance_report + 8], 2000
    jne .failure

    lea rcx, [rel msg1]
    call printf

    ; Confusion matrix.
    lea rcx, [rel predictions]
    lea rdx, [rel actual]
    mov r8d, 5
    lea r9, [rel metrics_report]
    call aegis_confusion_metrics

    cmp eax, 1
    jne .failure

    cmp dword [rel metrics_report], 2
    jne .failure
    cmp dword [rel metrics_report + 4], 1
    jne .failure
    cmp dword [rel metrics_report + 8], 1
    jne .failure
    cmp dword [rel metrics_report + 12], 1
    jne .failure

    lea rcx, [rel msg2]
    call printf

    ; Expected: accuracy=6000, precision=6666,
    ; recall=6666, F1=6666 (integer division).
    cmp dword [rel metrics_report + 16], 6000
    jne .failure
    cmp dword [rel metrics_report + 20], 6666
    jne .failure
    cmp dword [rel metrics_report + 24], 6666
    jne .failure
    cmp dword [rel metrics_report + 28], 6666
    jne .failure

    lea rcx, [rel msg3]
    call printf

    ; Invalid label must be rejected.
    mov byte [rel actual + 2], 2

    lea rcx, [rel predictions]
    lea rdx, [rel actual]
    mov r8d, 5
    lea r9, [rel metrics_report]
    call aegis_confusion_metrics

    test eax, eax
    jnz .failure

    lea rcx, [rel msg4]
    call printf

    lea rcx, [rel done]
    call printf

    xor eax, eax
    jmp .exit

.failure:
    lea rcx, [rel msgf]
    call printf
    mov eax, 1

.exit:
    add rsp, 32
    pop rbp
    ret