bits 64
default rel

global aegis_confusion_metrics

; RCX = predictions byte array
; RDX = actual labels byte array
; R8  = sample count (1..4096)
; R9  = output pointer (32 bytes)
;
; Output:
; +0 TP, +4 FP, +8 TN, +12 FN
; +16 accuracy, +20 precision
; +24 recall, +28 F1
; All metrics in basis points (0..10000).

section .text

aegis_confusion_metrics:
    test rcx, rcx
    jz .invalid
    test rdx, rdx
    jz .invalid
    test r8, r8
    jz .invalid
    cmp r8, 4096
    ja .invalid
    test r9, r9
    jz .invalid

    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15

    mov r12, rcx
    mov r13, rdx
    mov r14, r8
    mov r15, r9

    xor ebx, ebx
    xor esi, esi
    xor edi, edi
    xor r8d, r8d
    xor r10d, r10d

.loop:
    cmp r10, r14
    jae .calculate

    movzx eax, byte [r12 + r10]
    movzx ecx, byte [r13 + r10]

    cmp eax, 1
    ja .invalid_stack
    cmp ecx, 1
    ja .invalid_stack

    test eax, eax
    jz .predicted_benign

    test ecx, ecx
    jz .false_positive

    inc ebx
    jmp .next

.false_positive:
    inc esi
    jmp .next

.predicted_benign:
    test ecx, ecx
    jz .true_negative

    inc r8d
    jmp .next

.true_negative:
    inc edi

.next:
    inc r10
    jmp .loop

.calculate:
    mov [r15], ebx
    mov [r15 + 4], esi
    mov [r15 + 8], edi
    mov [r15 + 12], r8d

    ; Accuracy = (TP + TN) / total.
    mov eax, ebx
    add eax, edi
    imul rax, 10000
    xor edx, edx
    div r14
    mov [r15 + 16], eax

    ; Precision = TP / (TP + FP).
    mov ecx, ebx
    add ecx, esi
    test ecx, ecx
    jz .precision_zero

    mov eax, ebx
    imul rax, 10000
    xor edx, edx
    div rcx
    mov [r15 + 20], eax
    jmp .recall

.precision_zero:
    mov dword [r15 + 20], 0

.recall:
    ; Recall = TP / (TP + FN).
    mov ecx, ebx
    add ecx, r8d
    test ecx, ecx
    jz .recall_zero

    mov eax, ebx
    imul rax, 10000
    xor edx, edx
    div rcx
    mov [r15 + 24], eax
    jmp .f1

.recall_zero:
    mov dword [r15 + 24], 0

.f1:
    ; F1 = 2TP / (2TP + FP + FN).
    mov ecx, ebx
    add ecx, ebx
    add ecx, esi
    add ecx, r8d
    test ecx, ecx
    jz .f1_zero

    mov eax, ebx
    shl rax, 1
    imul rax, 10000
    xor edx, edx
    div rcx
    mov [r15 + 28], eax
    jmp .success

.f1_zero:
    mov dword [r15 + 28], 0

.success:
    mov eax, 1
    jmp .finish

.invalid_stack:
    xor eax, eax

.finish:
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