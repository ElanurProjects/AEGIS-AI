BITS 64
DEFAULT REL
global aegis_uci_reset
extern aegis_uci_training_count
extern aegis_uci_phishing_count
extern aegis_uci_legitimate_count
extern aegis_uci_feature_counts
%include "uci_model_config.inc"

section .text
aegis_uci_reset:
    push rdi
    mov qword [rel aegis_uci_training_count], 0
    mov qword [rel aegis_uci_phishing_count], 0
    mov qword [rel aegis_uci_legitimate_count], 0
    lea rdi, [rel aegis_uci_feature_counts]
    xor eax, eax
    mov ecx, UCI_COUNTER_COUNT
    rep stosq
    pop rdi
    xor eax, eax
    ret
