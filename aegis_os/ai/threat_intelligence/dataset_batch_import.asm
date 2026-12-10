default rel
bits 64

section .text
global aegis_dataset_import_buffer
extern aegis_dataset_add_record

; RCX = pointer to contiguous 16-byte records
; RDX = total byte length
; RAX = imported record count, or -1 for malformed input

aegis_dataset_import_buffer:
    test rcx, rcx
    jz .invalid
    test rdx, rdx
    jz .invalid
    cmp rdx, 65536
    ja .invalid
    test rdx, 15
    jnz .invalid

    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32

    mov r12, rcx
    mov r13, rdx
    shr r13, 4
    xor r14d, r14d
    xor r15d, r15d

.validate_loop:
    cmp r14, r13
    jae .insert_start

    mov rax, r14
    shl rax, 4
    lea rsi, [r12 + rax]

    cmp qword [rsi], 255
    ja .invalid_stack

    cmp byte [rsi + 8], 1
    ja .invalid_stack

    cmp byte [rsi + 9], 1
    jb .invalid_stack
    cmp byte [rsi + 9], 4
    ja .invalid_stack

    cmp byte [rsi + 10], 2
    ja .invalid_stack

    inc r14
    jmp .validate_loop

.insert_start:
    xor r14d, r14d

.insert_loop:
    cmp r14, r13
    jae .success

    mov rax, r14
    shl rax, 4
    lea rcx, [r12 + rax]

    call aegis_dataset_add_record
    test rax, rax
    jz .success

    inc r15
    inc r14
    jmp .insert_loop

.success:
    mov rax, r15
    jmp .finish

.invalid_stack:
    mov rax, -1

.finish:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

.invalid:
    mov rax, -1
    ret