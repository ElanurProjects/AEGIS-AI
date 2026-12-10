bits 64
default rel

global aegis_dataset_validated_import

extern aegis_dataset_validate_schema
extern aegis_dataset_split_audit
extern aegis_dataset_import_buffer

; RCX = schema header (24 bytes)
; RDX = records buffer
; R8  = buffer length
; RAX = imported record count, or -1 on rejection

section .text

aegis_dataset_validated_import:
    test rcx, rcx
    jz .invalid
    test rdx, rdx
    jz .invalid
    test r8, r8
    jz .invalid

    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    sub rsp, 40

    mov r12, rcx
    mov r13, rdx
    mov r14, r8

    ; 1. Schema validation.
    mov rcx, r12
    call aegis_dataset_validate_schema
    test eax, eax
    jz .reject

    ; 2. Validate all dataset records before insertion.
    mov rcx, r13
    mov rdx, r14
    call aegis_dataset_split_audit
    test eax, eax
    jz .reject

    ; 3. Import only after both validations pass.
    mov rcx, r13
    mov rdx, r14
    call aegis_dataset_import_buffer
    jmp .finish

.reject:
    mov rax, -1

.finish:
    add rsp, 40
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