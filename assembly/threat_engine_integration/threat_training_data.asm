BITS 64
DEFAULT REL

global aegis_benign_feature_counts
global aegis_malicious_feature_counts

section .data
align 8

; Eight feature counters per class.
; Zero values are intentional: no fabricated training data.

aegis_benign_feature_counts:
    times 8 dq 0

aegis_malicious_feature_counts:
    times 8 dq 0
