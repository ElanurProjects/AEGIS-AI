BITS 64
DEFAULT REL

%define MAX_RECORDS 4096
%define CLASS_BENIGN 0
%define CLASS_MALICIOUS 1
%define SOURCE_NETWORK 1
%define SOURCE_SYSTEM 4
%define SPLIT_TRAIN 0
%define SPLIT_VALIDATION 1
%define SPLIT_TEST 2

global aegis_dataset_validate_record
global aegis_dataset_add_record
global aegis_dataset_records
global aegis_dataset_record_count
global aegis_validation_record_count
global aegis_test_record_count
global aegis_benign_feature_counts
global aegis_malicious_feature_counts

extern aegis_training_sample_count
extern aegis_benign_sample_count
extern aegis_malicious_sample_count

section .bss
align 16
aegis_dataset_records:
    resb MAX_RECORDS * 16

align 8
aegis_dataset_record_count:
    resq 1
aegis_validation_record_count:
    resq 1
aegis_test_record_count:
    resq 1

align 8
aegis_benign_feature_counts:
    resq 8
aegis_malicious_feature_counts:
    resq 8

section .text

; Record:
; +0  QWORD feature mask
; +8  BYTE class
; +9  BYTE source
; +10 BYTE split
; +11..15 reserved

aegis_dataset_validate_record:
    test rcx, rcx
    jz .invalid

    mov rax, [rcx]
    cmp rax, 0FFh
    ja .invalid

    movzx eax, byte [rcx+8]
    cmp eax, CLASS_MALICIOUS
    ja .invalid

    movzx eax, byte [rcx+9]
    cmp eax, SOURCE_NETWORK
    jb .invalid
    cmp eax, SOURCE_SYSTEM
    ja .invalid

    movzx eax, byte [rcx+10]
    cmp eax, SPLIT_TEST
    ja .invalid

    mov eax, 1
    ret

.invalid:
    xor eax, eax
    ret

; RCX = pointer to 16-byte record
; RAX = 1 accepted, 0 rejected
; Stores record and updates training-only statistics.

aegis_dataset_add_record:
    push rbx
    push rsi
    push rdi
    push r12
    push r13

    test rcx, rcx
    jz .reject

    mov rsi, rcx

    mov rax, [rsi]
    cmp rax, 0FFh
    ja .reject

    movzx r13d, byte [rsi+8]
    cmp r13d, CLASS_MALICIOUS
    ja .reject

    movzx eax, byte [rsi+9]
    cmp eax, SOURCE_NETWORK
    jb .reject
    cmp eax, SOURCE_SYSTEM
    ja .reject

    movzx r12d, byte [rsi+10]
    cmp r12d, SPLIT_TEST
    ja .reject

    mov rax, [rel aegis_dataset_record_count]
    cmp rax, MAX_RECORDS
    jae .reject

    shl rax, 4
    lea rdi, [rel aegis_dataset_records]
    add rdi, rax

    mov rax, [rsi]
    mov [rdi], rax
    mov rax, [rsi+8]
    mov [rdi+8], rax

    inc qword [rel aegis_dataset_record_count]

    cmp r12d, SPLIT_TRAIN
    je .training

    cmp r12d, SPLIT_VALIDATION
    je .validation

    inc qword [rel aegis_test_record_count]
    jmp .accepted

.validation:
    inc qword [rel aegis_validation_record_count]
    jmp .accepted

.training:
    inc qword [rel aegis_training_sample_count]

    test r13d, r13d
    jnz .malicious

    inc qword [rel aegis_benign_sample_count]
    lea r8, [rel aegis_benign_feature_counts]
    jmp .count_features

.malicious:
    inc qword [rel aegis_malicious_sample_count]
    lea r8, [rel aegis_malicious_feature_counts]

.count_features:
    mov rbx, [rsi]
    xor r10d, r10d

.feature_loop:
    cmp r10d, 8
    jae .accepted

    bt rbx, r10
    jnc .next_feature

    inc qword [r8+r10*8]

.next_feature:
    inc r10d
    jmp .feature_loop

.accepted:
    mov eax, 1
    jmp .finish

.reject:
    xor eax, eax

.finish:
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret