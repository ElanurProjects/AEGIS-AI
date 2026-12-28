default rel

global aegis_probability_policy
global aegis_policy_thresholds

section .data
align 8

; Basis points: 20%, 50%, 75%.
aegis_policy_thresholds:
    dd 2000
    dd 5000
    dd 7500

section .text

; RCX = malicious probability (0..10000)
; RDX = output pointer (8 bytes)
;
; Output:
; +0 DWORD severity: 0 LOW, 1 GUARDED, 2 HIGH, 3 CRITICAL
; +4 DWORD recommendation:
;     0 NORMAL_MONITORING
;     1 ENHANCED_MONITORING
;     2 SECURITY_REVIEW
;     3 ISOLATION_RECOMMENDED
;
; RAX = severity, or -1 for invalid input.

aegis_probability_policy:
    cmp ecx, 10000
    ja .invalid
    test rdx, rdx
    jz .invalid

    cmp ecx, 2000
    ja .guarded

    xor eax, eax
    xor r8d, r8d
    jmp .store

.guarded:
    cmp ecx, 5000
    ja .high

    mov eax, 1
    mov r8d, 1
    jmp .store

.high:
    cmp ecx, 7500
    ja .critical

    mov eax, 2
    mov r8d, 2
    jmp .store

.critical:
    mov eax, 3
    mov r8d, 3

.store:
    mov [rdx], eax
    mov [rdx+4], r8d
    ret

.invalid:
    mov rax, -1
    ret