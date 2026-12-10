BITS 64
DEFAULT REL

%define CLASS_BENIGN 0
%define CLASS_MALICIOUS 1

global aegis_log_scores_reset
global aegis_log_score_add
global aegis_log_score_compare

global aegis_log_benign_score
global aegis_log_malicious_score

section .bss
align 8
aegis_log_benign_score: resq 1
aegis_log_malicious_score: resq 1

section .text

; Reset both signed Q16.16 accumulators.
aegis_log_scores_reset:
    mov qword [rel aegis_log_benign_score], 0
    mov qword [rel aegis_log_malicious_score], 0
    mov eax, 1
    ret

; RCX = signed Q16.16 log contribution
; RDX = class (0 benign, 1 malicious)
; RAX = 1 success, 0 invalid class or signed overflow

aegis_log_score_add:
    cmp edx, CLASS_MALICIOUS
    ja .invalid

    test edx, edx
    jnz .malicious

    mov r8, [rel aegis_log_benign_score]
    add r8, rcx
    jo .invalid
    mov [rel aegis_log_benign_score], r8
    mov eax, 1
    ret

.malicious:
    mov r8, [rel aegis_log_malicious_score]
    add r8, rcx
    jo .invalid
    mov [rel aegis_log_malicious_score], r8
    mov eax, 1
    ret

.invalid:
    xor eax, eax
    ret

; Compare accumulated log scores.
; RAX = 0 benign, 1 malicious, 2 tie.

aegis_log_score_compare:
    mov rax, [rel aegis_log_benign_score]
    mov rdx, [rel aegis_log_malicious_score]

    cmp rdx, rax
    ja .malicious_result
    jb .benign_result

    mov eax, 2
    ret

.malicious_result:
    mov eax, 1
    ret

.benign_result:
    xor eax, eax
    ret