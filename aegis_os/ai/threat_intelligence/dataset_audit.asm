BITS 64
DEFAULT REL

%define RECORD_SIZE 16
%define CLASS_MALICIOUS 1
%define SPLIT_TRAIN 0
%define SPLIT_VALIDATION 1
%define SPLIT_TEST 2
%define MAX_RECORDS 4096

global aegis_dataset_audit

extern aegis_dataset_records
extern aegis_dataset_record_count

section .text

; RCX = output pointer, six QWORD counters:
; [0] training benign
; [8] training malicious
; [16] validation benign
; [24] validation malicious
; [32] test benign
; [40] test malicious
;
; RAX = 1 success, 0 invalid pointer/count.

aegis_dataset_audit:
    test rcx, rcx
    jz .invalid

    push rbx
    push rsi
    push rdi
    push r12

    mov rdi, rcx

    mov rbx, [rel aegis_dataset_record_count]
    cmp rbx, MAX_RECORDS
    ja .invalid_restore

    ; Clear six output counters.
    xor eax, eax
    mov ecx, 6
    mov rsi, rdi

.clear_loop:
    mov [rsi], rax
    add rsi, 8
    loop .clear_loop

    lea rsi, [rel aegis_dataset_records]
    xor r12d, r12d

.record_loop:
    cmp r12, rbx
    jae .success

    movzx eax, byte [rsi+8]
    movzx edx, byte [rsi+10]

    cmp eax, CLASS_MALICIOUS
    ja .next_record

    cmp edx, SPLIT_TEST
    ja .next_record

    ; Index = split * 2 + class
    lea ecx, [edx*2+eax]
    inc qword [rdi+rcx*8]

.next_record:
    add rsi, RECORD_SIZE
    inc r12
    jmp .record_loop

.success:
    mov eax, 1
    jmp .finish

.invalid_restore:
    xor eax, eax

.finish:
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

.invalid:
    xor eax, eax
    ret