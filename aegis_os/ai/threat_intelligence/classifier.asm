BITS 64
DEFAULT REL

%define CLASS_BENIGN       0
%define CLASS_MALICIOUS    1
%define CLASS_UNKNOWN      2

global aegis_nb_classify
extern aegis_nb_class_likelihood
extern aegis_benign_sample_count
extern aegis_malicious_sample_count

section .text

; RCX = feature mask
; RDX = optional output pointer:
;       [0] benign Q32 score
;       [8] malicious Q32 score
; RAX = 0 benign, 1 malicious, 2 unknown

aegis_nb_classify:
    sub rsp, 72

    mov [rsp+32], rcx
    mov [rsp+40], rdx

    ; Both classes require training records.
    cmp qword [rel aegis_benign_sample_count], 0
    je .unknown

    cmp qword [rel aegis_malicious_sample_count], 0
    je .unknown

    ; Calculate benign score.
    mov rcx, [rsp+32]
    xor edx, edx
    call aegis_nb_class_likelihood
    mov [rsp+48], rax

    ; Calculate malicious score.
    mov rcx, [rsp+32]
    mov edx, 1
    call aegis_nb_class_likelihood
    mov [rsp+56], rax

    ; Optional result structure.
    mov r10, [rsp+40]
    test r10, r10
    jz .compare

    mov rax, [rsp+48]
    mov [r10], rax
    mov rax, [rsp+56]
    mov [r10+8], rax

.compare:
    mov rax, [rsp+48]
    mov r10, [rsp+56]

    test rax, rax
    jz .unknown

    test r10, r10
    jz .unknown

    cmp rax, r10
    je .unknown
    ja .benign

    mov eax, CLASS_MALICIOUS
    jmp .finish

.benign:
    mov eax, CLASS_BENIGN
    jmp .finish

.unknown:
    mov eax, CLASS_UNKNOWN

.finish:
    add rsp, 72
    ret