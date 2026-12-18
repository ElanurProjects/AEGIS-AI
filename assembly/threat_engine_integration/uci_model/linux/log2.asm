BITS 64
DEFAULT REL
global aegis_uci_log2_q16
section .text
aegis_uci_log2_q16:
    test rdi, rdi
    jz .zero
    bsr r9, rdi
    mov r8, rdi
    mov ecx, 31
    sub ecx, r9d
    shl r8, cl
    xor r10d, r10d
    mov r11d, 8000h
    mov ecx, 16
.loop:
    mov rax, r8
    mul r8
    shr rax, 31
    mov rdx, 100000000h
    cmp rax, rdx
    jb .no_reduce
    shr rax, 1
    or r10d, r11d
.no_reduce:
    mov r8, rax
    shr r11d, 1
    dec ecx
    jnz .loop
    mov rax, r9
    shl rax, 16
    or rax, r10
    ret
.zero:
    xor eax, eax
    ret
