default rel
section .text
global aegis_metrics_sum
global aegis_metrics_memory_bytes
global aegis_metrics_energy_nj

; RDI=array pointer, RSI=item count, RAX=sum
aegis_metrics_sum:
    xor eax, eax
    test rsi, rsi
    jz .sum_done
.sum_loop:
    add rax, [rdi]
    add rdi, 8
    dec rsi
    jnz .sum_loop
.sum_done:
    ret

; RDI=item count, RSI=item size, RAX=bytes
aegis_metrics_memory_bytes:
    mov rax, rdi
    mul rsi
    ret

; RDI=operation count, RSI=estimated nJ per operation
; RAX=estimated energy in nJ (low 64 bits)
aegis_metrics_energy_nj:
    mov rax, rdi
    mul rsi
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
