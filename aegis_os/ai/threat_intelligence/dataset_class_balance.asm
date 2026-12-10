bits 64
default rel

global aegis_dataset_class_balance

; RCX = records pointer
; RDX = byte length
; R8  = output pointer (12 bytes)
; Output: benign, malicious, imbalance basis points

section .text

aegis_dataset_class_balance:
    test rcx, rcx
    jz .invalid
    test rdx, rdx
    jz .invalid
    test r8, r8
    jz .invalid
    cmp rdx, 65536
    ja .invalid
    test rdx, 15
    jnz .invalid

    push rbx
    push rsi
    push r12
    push r13
    push r14
    push r15

    mov r12, rcx
    mov r13, rdx
    shr r13, 4
    mov r14, r8
    xor ebx, ebx
    xor esi, esi
    xor r15d, r15d

.loop:
    cmp r15, r13
    jae .calculate

    mov rax, r15
    shl rax, 4
    lea rax, [r12 + rax]

    cmp byte [rax + 8], 1
    ja .invalid_stack

    cmp byte [rax + 8], 0
    jne .malicious

    inc ebx
    jmp .next

.malicious:
    inc esi

.next:
    inc r15
    jmp .loop

.calculate:
    mov [r14], ebx
    mov [r14 + 4], esi

    mov eax, ebx
    add eax, esi
    test eax, eax
    jz .invalid_stack

    ; Imbalance = abs(benign - malicious) / total * 10000
    mov ecx, ebx
    cmp ecx, esi
    jae .benign_larger
    mov ecx, esi
    sub ecx, ebx
    jmp .ratio

.benign_larger:
    sub ecx, esi

.ratio:
    mov eax, ecx
    imul rax, 10000
    xor edx, edx
    mov ecx, ebx
    add ecx, esi
    div rcx

    mov [r14 + 8], eax
    mov eax, 1
    jmp .finish

.invalid_stack:
    xor eax, eax

.finish:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rsi
    pop rbx
    ret

.invalid:
    xor eax, eax
    ret