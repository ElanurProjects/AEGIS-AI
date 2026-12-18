BITS 64
DEFAULT REL
%include "uci_model_config.inc"

section .bss
align 16
global aegis_uci_training_count:hidden
global aegis_uci_phishing_count:hidden
global aegis_uci_legitimate_count:hidden
global aegis_uci_feature_counts:hidden

aegis_uci_training_count: resq 1
aegis_uci_phishing_count: resq 1
aegis_uci_legitimate_count: resq 1
aegis_uci_feature_counts: resq UCI_COUNTER_COUNT


section .text
global aegis_uci_get_counts

; SysV: RDI = output buffer (3 x uint64)
aegis_uci_get_counts:
    test rdi, rdi
    jz .invalid
    mov rax, [rel aegis_uci_training_count]
    mov [rdi], rax
    mov rax, [rel aegis_uci_phishing_count]
    mov [rdi+8], rax
    mov rax, [rel aegis_uci_legitimate_count]
    mov [rdi+16], rax
    xor eax, eax
    ret
.invalid:
    mov eax, 1
    ret
