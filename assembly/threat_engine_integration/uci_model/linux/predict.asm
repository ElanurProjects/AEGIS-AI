BITS 64
DEFAULT REL
%include "uci_model_config.inc"

global aegis_uci_predict
extern aegis_uci_training_count
extern aegis_uci_phishing_count
extern aegis_uci_legitimate_count
extern aegis_uci_feature_counts
extern aegis_uci_log2_q16

section .text
; SysV: RDI=30-byte feature vector
; EAX=0 phishing, 1 legitimate, 2 untrained, 3 invalid
aegis_uci_predict:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16

    mov r12, rdi
    test r12, r12
    jz .invalid
    cmp qword [rel aegis_uci_training_count], 0
    je .untrained

    xor r14d, r14d
.validate:
    movzx eax, byte [r12+r14]
    cmp eax, UCI_VALUE_COUNT
    jae .invalid
    inc r14d
    cmp r14d, UCI_FEATURE_COUNT
    jb .validate

    xor r13d, r13d
.class_loop:
    ; score = log2(class_count+1) - log2(total+2)
    test r13d, r13d
    jnz .legitimate_count
    mov rbx, [rel aegis_uci_phishing_count]
    jmp .count_ready
.legitimate_count:
    mov rbx, [rel aegis_uci_legitimate_count]
.count_ready:
    lea rdi, [rbx+1]
    call aegis_uci_log2_q16 wrt ..plt
    mov r15, rax

    mov rdi, [rel aegis_uci_training_count]
    add rdi, 2
    call aegis_uci_log2_q16 wrt ..plt
    sub r15, rax

    xor r14d, r14d
.feature_loop:
    mov eax, r13d
    imul eax, 90
    mov edx, r14d
    imul edx, 3
    add eax, edx
    movzx edx, byte [r12+r14]
    add eax, edx
    lea rbx, [rel aegis_uci_feature_counts]
    mov rdi, [rbx+rax*8]
    inc rdi
    call aegis_uci_log2_q16 wrt ..plt
    add r15, rax

    test r13d, r13d
    jnz .legit_denominator
    mov rdi, [rel aegis_uci_phishing_count]
    jmp .denominator_ready
.legit_denominator:
    mov rdi, [rel aegis_uci_legitimate_count]
.denominator_ready:
    add rdi, 3
    call aegis_uci_log2_q16 wrt ..plt
    sub r15, rax

    inc r14d
    cmp r14d, UCI_FEATURE_COUNT
    jb .feature_loop

    test r13d, r13d
    jnz .save_legitimate
    mov [rsp], r15
    mov r13d, 1
    jmp .class_loop

.save_legitimate:
    mov [rsp+8], r15
    mov rdx, r15
    sub rdx, [rsp]
    xor eax, eax
    test rdx, rdx
    jle .done
    mov eax, 1
    jmp .done

.untrained:
    mov eax, 2
    xor edx, edx
    jmp .done
.invalid:
    mov eax, 3
    xor edx, edx
.done:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
