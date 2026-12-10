BITS 64
DEFAULT REL

global aegis_fixed_log2_q32

section .text

; RCX = unsigned Q32 probability
; 1.0 = 0x100000000
;
; RAX = signed Q16.16 log2(probability)
; Returns INT64_MIN for invalid input (zero or > 1.0).
;
; Uses 16 iterative fractional bits.
; No floating-point instructions.

aegis_fixed_log2_q32:
    test rcx, rcx
    jz .invalid

    mov rax, 100000000h
    cmp rcx, rax
    ja .invalid

    push rbx

    ; Find highest set bit.
    bsr r8, rcx

    ; Integer exponent = highest_bit - 32.
    mov r9d, r8d
    sub r9d, 32

    ; Normalize to unsigned Q1.63 in [1, 2).
    mov rbx, rcx
    mov ecx, 63
    sub ecx, r8d
    shl rbx, cl

    ; Generate 16 fractional log2 bits.
    xor r10d, r10d
    xor r11d, r11d

.iteration:
    cmp r10d, 16
    jae .finish

    mov rax, rbx
    mul rbx

    ; If product >= 2^127, normalized result is product >> 64.
    bt rdx, 63
    jc .high_result

    ; Otherwise normalized result is product >> 63.
    shrd rax, rdx, 63
    mov rbx, rax
    jmp .next_bit

.high_result:
    mov rbx, rdx
    mov ecx, 15
    sub ecx, r10d
    bts r11d, ecx

.next_bit:
    inc r10d
    jmp .iteration

.finish:
    ; Q16.16 = exponent * 65536 + fractional bits.
    mov eax, r9d
    shl eax, 16
    add eax, r11d
    cdqe

    pop rbx
    ret

.invalid:
    mov rax, 8000000000000000h
    ret