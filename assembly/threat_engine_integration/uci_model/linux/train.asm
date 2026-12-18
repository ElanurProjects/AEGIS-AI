BITS 64
DEFAULT REL
%include "uci_model_config.inc"

extern aegis_uci_training_count
extern aegis_uci_phishing_count
extern aegis_uci_legitimate_count
extern aegis_uci_feature_counts

section .text
global aegis_uci_train

; SysV: RDI=features, ESI=class, EDX=split
aegis_uci_train:
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13d, esi
    mov r14d, edx

    test r12, r12
    jz .invalid
    cmp r14d, UCI_SPLIT_TRAIN
    jne .wrong_split
    cmp r13d, UCI_CLASS_COUNT
    jae .invalid

    xor r15d, r15d
.validate:
    cmp r15d, UCI_FEATURE_COUNT
    jae .update
    movzx eax, byte [r12+r15]
    cmp eax, UCI_VALUE_COUNT
    jae .invalid
    inc r15d
    jmp .validate

.update:
    inc qword [rel aegis_uci_training_count]
    test r13d, r13d
    jnz .legitimate
    inc qword [rel aegis_uci_phishing_count]
    jmp .features
.legitimate:
    inc qword [rel aegis_uci_legitimate_count]

.features:
    xor r15d, r15d
.loop:
    cmp r15d, UCI_FEATURE_COUNT
    jae .success
    mov eax, r13d
    imul eax, 90
    mov edx, r15d
    imul edx, 3
    add eax, edx
    movzx edx, byte [r12+r15]
    add eax, edx
    lea r11, [rel aegis_uci_feature_counts]
    inc qword [r11+rax*8]
    inc r15d
    jmp .loop
.success:
    xor eax, eax
    jmp .done
.invalid:
    mov eax, 1
    jmp .done
.wrong_split:
    mov eax, 2
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    ret
