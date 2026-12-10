default rel

global aegis_reliability_add
global aegis_expected_calibration_error
global aegis_reliability_reset

global aegis_reliability_count
global aegis_reliability_probability_sum
global aegis_reliability_positive_count

section .data
align 16
aegis_reliability_count:
    times 10 dq 0
aegis_reliability_probability_sum:
    times 10 dq 0
aegis_reliability_positive_count:
    times 10 dq 0

section .text

; RCX = probability 0..10000
; RDX = actual label 0 or 1
; RAX = 1 success, 0 invalid

aegis_reliability_add:
    cmp ecx, 10000
    ja .invalid
    cmp edx, 1
    ja .invalid

    ; Preserve label before DIV overwrites EDX.
    mov r11d, edx

    mov eax, ecx
    xor edx, edx
    mov r8d, 1000
    div r8d

    cmp eax, 9
    jbe .bin_ready
    mov eax, 9

.bin_ready:
    mov rdx, rax
    shl rdx, 3

    lea r8, [rel aegis_reliability_count]
    lea r9, [rel aegis_reliability_probability_sum]
    lea r10, [rel aegis_reliability_positive_count]

    inc qword [r8+rdx]
    add qword [r9+rdx], rcx

    test r11d, r11d
    jz .success
    inc qword [r10+rdx]

.success:
    mov eax, 1
    ret

.invalid:
    xor eax, eax
    ret


; ECE in basis points; -1 when no samples exist.

aegis_expected_calibration_error:
    push rbx
    push r12
    push r13
    push r14
    push r15

    xor r12d, r12d
    xor r13d, r13d

    lea r14, [rel aegis_reliability_count]
    lea r15, [rel aegis_reliability_probability_sum]
    lea r10, [rel aegis_reliability_positive_count]

    xor r11d, r11d

.loop:
    cmp r11d, 10
    jae .calculate

    mov rax, [r14+r11*8]
    add r12, rax
    test rax, rax
    jz .next

    mov rcx, [r15+r11*8]
    mov rdx, [r10+r11*8]
    imul rdx, rdx, 10000

    cmp rcx, rdx
    jae .positive_difference

    sub rdx, rcx
    add r13, rdx
    jmp .next

.positive_difference:
    sub rcx, rdx
    add r13, rcx

.next:
    inc r11d
    jmp .loop

.calculate:
    test r12, r12
    jz .empty

    mov rax, r13
    xor edx, edx
    div r12
    jmp .done

.empty:
    mov rax, -1

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret


aegis_reliability_reset:
    lea r8, [rel aegis_reliability_count]
    lea r9, [rel aegis_reliability_probability_sum]
    lea r10, [rel aegis_reliability_positive_count]

    xor ecx, ecx

.reset_loop:
    cmp ecx, 10
    jae .reset_done

    mov qword [r8+rcx*8], 0
    mov qword [r9+rcx*8], 0
    mov qword [r10+rcx*8], 0

    inc ecx
    jmp .reset_loop

.reset_done:
    ret