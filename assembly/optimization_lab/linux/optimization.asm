bits 64
default rel

section .text
global aegis_opt_select
global aegis_opt_sum
global aegis_opt_memory

; RDI=count, RSI=memory_bytes, RDX=energy_budget
; RAX: 0=LOW_LATENCY, 1=BALANCED, 2=THROUGHPUT
aegis_opt_select:
    xor eax, eax
    cmp rdi, 64
    jb .select_done
    mov eax, 1
    cmp rdi, 4096
    jb .select_done
    cmp rdx, rsi
    jb .select_done
    mov eax, 2
.select_done:
    ret

; RDI=uint64 array, RSI=count, RDX=mode
; RAX=sum (uint64 modulo arithmetic)
aegis_opt_sum:
    xor rax, rax
    test rsi, rsi
    jz .sum_done
    cmp rdx, 2
    jne .sum_scalar

.sum_unrolled:
    cmp rsi, 4
    jb .sum_tail
    add rax, [rdi]
    add rax, [rdi+8]
    add rax, [rdi+16]
    add rax, [rdi+24]
    add rdi, 32
    sub rsi, 4
    jmp .sum_unrolled

.sum_tail:
    test rsi, rsi
    jz .sum_done
    add rax, [rdi]
    add rdi, 8
    dec rsi
    jmp .sum_tail

.sum_scalar:
    add rax, [rdi]
    add rdi, 8
    dec rsi
    jnz .sum_scalar

.sum_done:
    ret

; RDI=count, RSI=item_size, RAX=bytes
aegis_opt_memory:
    mov rax, rdi
    imul rax, rsi
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
