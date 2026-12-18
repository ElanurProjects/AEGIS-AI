default rel
section .text

global aegis_workload_sum
global aegis_smt_distribute

; uint64_t aegis_workload_sum(const uint64_t *tasks, uint64_t count)
aegis_workload_sum:
    xor eax, eax
    test rdi, rdi
    jz .sum_done
    test rsi, rsi
    jz .sum_done
    xor ecx, ecx
.sum_loop:
    add rax, [rdi + rcx*8]
    inc rcx
    cmp rcx, rsi
    jb .sum_loop
.sum_done:
    ret

; void aegis_smt_distribute(
;   const uint64_t *tasks, uint64_t count,
;   uint64_t *lane0, uint64_t *lane1,
;   uint64_t *counts_out)
; Greedy least-loaded two-lane distribution.
aegis_smt_distribute:
    test rdi, rdi
    jz .invalid
    test rdx, rdx
    jz .invalid
    test rcx, rcx
    jz .invalid
    test r8, r8
    jz .invalid

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40

    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    mov rbx, r8

    mov qword [rbp-48], 0     ; lane0 count
    mov qword [rbp-56], 0     ; lane1 count
    mov qword [rbp-64], 0     ; lane0 load
    mov qword [rbp-72], 0     ; lane1 load
    mov qword [rbp-80], 0     ; index

.loop:
    mov r10, [rbp-80]
    cmp r10, r13
    jae .finish

    mov rax, [r12 + r10*8]
    mov r11, [rbp-64]
    cmp r11, [rbp-72]
    ja .to_lane1

.to_lane0:
    mov r10, [rbp-48]
    mov [r14 + r10*8], rax
    inc qword [rbp-48]
    add [rbp-64], rax
    jmp .next

.to_lane1:
    mov r10, [rbp-56]
    mov [r15 + r10*8], rax
    inc qword [rbp-56]
    add [rbp-72], rax

.next:
    inc qword [rbp-80]
    jmp .loop

.finish:
    mov rax, [rbp-48]
    mov [rbx], rax
    mov rax, [rbp-56]
    mov [rbx+8], rax

    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    xor eax, eax
    ret

.invalid:
    mov eax, 1
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
