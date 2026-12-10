default rel

extern aegis_threat_analyze
extern aegis_calibration_add
extern aegis_calibration_brier
extern aegis_reliability_add
extern aegis_expected_calibration_error

global aegis_threat_metrics_report

section .text

; RCX = feature mask
; RDX = actual label (0 benign, 1 malicious)
; R8  = split (1 validation, 2 test)
; R9  = output pointer (40 bytes)
;
; Output:
; +0  DWORD decision
; +4  DWORD malicious probability
; +8  QWORD Brier score
; +16 QWORD ECE
; +24 QWORD benign log score
; +32 QWORD malicious log score
;
; RAX = decision; 2 means invalid/unknown.

aegis_threat_metrics_report:
    test r9, r9
    jz .invalid

    cmp ecx, 255
    ja .invalid
    cmp edx, 1
    ja .invalid
    cmp r8d, 1
    jb .invalid
    cmp r8d, 2
    ja .invalid

    push r12
    push r13
    push r14
    push r15
    sub rsp, 72

    mov r12, rcx
    mov r13d, edx
    mov r14d, r8d
    mov r15, r9

    mov rcx, r12
    lea rdx, [rsp+32]
    call aegis_threat_analyze

    cmp eax, 2
    je .unknown

    ; Record Brier sample.
    mov ecx, [rsp+36]
    mov edx, r13d
    call aegis_calibration_add
    test eax, eax
    jz .unknown

    ; Record reliability-bin sample.
    mov ecx, [rsp+36]
    mov edx, r13d
    call aegis_reliability_add
    test eax, eax
    jz .unknown

    ; Decision and probability.
    mov eax, [rsp+32]
    mov [r15], eax

    mov eax, [rsp+36]
    mov [r15+4], eax

    ; Brier score.
    call aegis_calibration_brier
    mov [r15+8], rax

    ; ECE.
    call aegis_expected_calibration_error
    mov [r15+16], rax

    ; Class log scores.
    mov rax, [rsp+40]
    mov [r15+24], rax

    mov rax, [rsp+48]
    mov [r15+32], rax

    mov eax, [r15]
    jmp .finish

.unknown:
    mov qword [r15], 2
    mov dword [r15+4], 0
    mov qword [r15+8], -1
    mov qword [r15+16], -1
    mov qword [r15+24], 0
    mov qword [r15+32], 0
    mov eax, 2
    jmp .finish

.invalid:
    mov eax, 2
    ret

.finish:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    ret