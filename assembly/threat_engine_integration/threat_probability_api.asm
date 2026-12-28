default rel

extern aegis_threat_classify
extern aegis_probability_from_log_delta

global aegis_threat_analyze

section .text

; RCX = feature mask
; RDX = output pointer (minimum 24 bytes)
;
; Output:
; +0  DWORD decision
; +4  DWORD malicious probability (0..10000)
; +8  QWORD benign log score
; +16 QWORD malicious log score
;
; RAX = decision

aegis_threat_analyze:
    cmp rcx, 0FFh
    ja .invalid
    test rdx, rdx
    jz .invalid

    push r12
    push r13
    sub rsp, 72

    mov r13, rcx
    mov r12, rdx

    mov rcx, r13
    lea rdx, [rsp+32]
    call aegis_threat_classify wrt ..plt
    mov [rsp+64], eax
    cmp eax, 2
    je .unknown

    ; Delta = malicious score - benign score.
    mov rax, [rsp+40]
    sub rax, [rsp+32]
    jo .unknown

    mov rcx, rax
    call aegis_probability_from_log_delta wrt ..plt
    cmp rax, -1
    je .unknown

    cmp rax, 10000
    jbe .store_result
    mov eax, 10000

.store_result:
    mov ecx, [rsp+64]
    mov [r12], ecx
    mov [r12+4], eax

    mov rdx, [rsp+32]
    mov [r12+8], rdx

    mov rdx, [rsp+40]
    mov [r12+16], rdx

    mov eax, [rsp+64]
    jmp .finish

.unknown:
    mov dword [r12], 2
    mov dword [r12+4], 0
    mov qword [r12+8], 0
    mov qword [r12+16], 0
    mov eax, 2
    jmp .finish

.invalid:
    mov eax, 2
    ret

.finish:
    add rsp, 72
    pop r13
    pop r12
    ret