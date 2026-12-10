BITS 64
DEFAULT REL

%define RECORD_SIZE 16
%define MAX_RECORDS 4096
%define FEATURE_MASK_MAX 0FFh

%define CLASS_BENIGN 0
%define CLASS_MALICIOUS 1

%define SOURCE_NETWORK 1
%define SOURCE_SYSTEM 4

%define SPLIT_TRAIN 0
%define SPLIT_VALIDATION 1
%define SPLIT_TEST 2

global aegis_import_validate_buffer
global aegis_import_record_at

extern aegis_dataset_records
extern aegis_dataset_record_count

section .text

; RCX = buffer pointer
; RDX = byte length
; RAX = number of valid records, or 0 on invalid input.
; Validates every 16-byte record without modifying dataset.

aegis_import_validate_buffer:
    test rcx, rcx
    jz .invalid

    test rdx, rdx
    jz .invalid

    mov rax, rdx
    xor edx, edx
    mov r8d, RECORD_SIZE
    div r8

    test rdx, rdx
    jnz .invalid

    cmp rax, MAX_RECORDS
    ja .invalid

    mov r9, rax
    mov r10, rcx
    xor r11d, r11d

.validate_loop:
    cmp r11, r9
    jae .valid

    mov rax, [r10]
    cmp rax, FEATURE_MASK_MAX
    ja .invalid

    movzx eax, byte [r10+8]
    cmp eax, CLASS_MALICIOUS
    ja .invalid

    movzx eax, byte [r10+9]
    cmp eax, SOURCE_NETWORK
    jb .invalid
    cmp eax, SOURCE_SYSTEM
    ja .invalid

    movzx eax, byte [r10+10]
    cmp eax, SPLIT_TEST
    ja .invalid

    add r10, RECORD_SIZE
    inc r11
    jmp .validate_loop

.valid:
    mov rax, r9
    ret

.invalid:
    xor eax, eax
    ret

; RCX = record index
; RAX = pointer to retained record, or 0.
; Read-only accessor.

aegis_import_record_at:
    cmp rcx, MAX_RECORDS
    jae .not_found

    cmp rcx, [rel aegis_dataset_record_count]
    jae .not_found

    shl rcx, 4
    lea rax, [rel aegis_dataset_records]
    add rax, rcx
    ret

.not_found:
    xor eax, eax
    ret