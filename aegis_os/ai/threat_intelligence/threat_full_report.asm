default rel

extern aegis_threat_metrics_report
extern aegis_probability_policy

global aegis_threat_full_report

section .text

; RCX = feature mask
; RDX = actual label (0/1)
; R8  = split (1 validation, 2 test)
; R9  = output pointer (48 bytes)
;
; Output:
; +0 decision
; +4 malicious probability
; +8 Brier score
; +16 ECE
; +24 benign log score
; +32 malicious log score
; +40 severity
; +44 recommendation
;
; RAX = decision (2 = rejected/unknown)

aegis_threat_full_report:
    test r9, r9
    jz .invalid

    push r12
    push r13
    push r14
    push r15
    sub rsp, 88

    mov r12, rcx
    mov r13d, edx
    mov r14d, r8d
    mov r15, r9

    ; Generate the probability and calibration report.
    mov rcx, r12
    mov edx, r13d
    mov r8d, r14d
    lea r9, [rsp+32]
    call aegis_threat_metrics_report

    cmp eax, 2
    je .unknown

    ; Convert probability into operational severity.
    mov ecx, [rsp+36]
    lea rdx, [rsp+72]
    call aegis_probability_policy

    cmp rax, -1
    je .unknown

    ; Copy the 40-byte metrics report.
    mov rax, [rsp+32]
    mov [r15], rax

    mov rax, [rsp+40]
    mov [r15+8], rax

    mov rax, [rsp+48]
    mov [r15+16], rax

    mov rax, [rsp+56]
    mov [r15+24], rax

    mov rax, [rsp+64]
    mov [r15+32], rax

    ; Copy severity and recommendation.
    mov rax, [rsp+72]
    mov [r15+40], rax

    mov eax, [r15]
    jmp .finish

.unknown:
    mov qword [r15], 2
    mov dword [r15+4], 0
    mov qword [r15+8], -1
    mov qword [r15+16], -1
    mov qword [r15+24], 0
    mov qword [r15+32], 0
    mov qword [r15+40], 0
    mov eax, 2
    jmp .finish

.invalid:
    mov eax, 2
    ret

.finish:
    add rsp, 88
    pop r15
    pop r14
    pop r13
    pop r12
    ret