BITS 64
DEFAULT REL
%include "uci_model_config.inc"

section .bss
align 16
global aegis_uci_training_count
global aegis_uci_phishing_count
global aegis_uci_legitimate_count
global aegis_uci_feature_counts

aegis_uci_training_count: resq 1
aegis_uci_phishing_count: resq 1
aegis_uci_legitimate_count: resq 1
aegis_uci_feature_counts: resq UCI_COUNTER_COUNT
