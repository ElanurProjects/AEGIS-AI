BITS 64
DEFAULT REL

global aegis_probability_ratio_q32

section .text

; RCX = numerator, RDX = denominator
; Preconditions: denominator > 0, numerator <= denominator
; RAX = floor((numerator * 2^32) / denominator)
; CF=1 on invalid input.

aegis_probability_ratio_q32:
    test rdx, rdx
    jz .invalid

    cmp rcx, rdx
    ja .invalid

    ; Dataset counters are bounded by 4096.
    ; numerator * 2^32 therefore fits in 64 bits.
    mov r8, rdx
    mov rax, rcx
    shl rax, 32
    xor edx, edx
    div r8

    clc
    ret

.invalid:
    xor eax, eax
    stc
    ret