BITS 64
DEFAULT REL

%define CLASS_BENIGN 0
%define CLASS_MALICIOUS 1
%define CLASS_UNKNOWN 2
%define INVALID_SCORE 8000000000000000h

global aegis_threat_classify

extern aegis_nb_log_score

section .text

; RCX = feature mask (0..255)
; RDX = output pointer (minimum 32 bytes)
;
; Output:
; +0  QWORD benign log score (Q16.16)
; +8  QWORD malicious log score (Q16.16)
; +16 DWORD decision (0 benign, 1 malicious, 2 unknown)
; +20 DWORD reserved
;
; RAX = decision, or 2 on invalid input/model.

aegis_threat_classify:
    cmp rcx, 0FFh
    ja .invalid

    test rdx, rdx
    jz .invalid

    push rbx
    push rsi
    push rdi
    push r12
    sub rsp, 40

    mov r12, rdx
    mov rsi, rcx

    ; Benign score
    mov rcx, rsi
    xor edx, edx
    call aegis_nb_log_score wrt ..plt
    mov rbx, 8000000000000000h
    cmp rax, rbx
    je .unknown

    mov [r12], rax

    ; Malicious score
    mov rcx, rsi
    mov edx, 1
    call aegis_nb_log_score wrt ..plt
    cmp rax, rbx
    je .unknown

    mov [r12+8], rax

    ; Higher log probability wins.
    mov rdi, [r12]
    cmp rax, rdi
    ja .malicious
    jb .benign

    jmp .unknown

.malicious:
    mov dword [r12+16], CLASS_MALICIOUS
    mov eax, CLASS_MALICIOUS
    jmp .finish

.benign:
    mov dword [r12+16], CLASS_BENIGN
    mov eax, CLASS_BENIGN
    jmp .finish

.unknown:
    mov qword [r12], 0
    mov qword [r12+8], 0
    mov dword [r12+16], CLASS_UNKNOWN
    mov eax, CLASS_UNKNOWN

.finish:
    add rsp, 40
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

.invalid:
    mov eax, CLASS_UNKNOWN
    ret