bits 64
default rel

global aegis_dataset_integrity_report

; RCX = records pointer
; RDX = byte length
; R8  = 64-byte report pointer
; RAX = 1 valid, 0 invalid or duplicate
;
; Report:
; +0  total records
; +4  benign records
; +8  malicious records
; +12 training records
; +16 validation records
; +20 test records
; +24 duplicate count
; +28 invalid count
; +32..63 eight DWORD feature counters

section .text

aegis_dataset_integrity_report:
    test rcx, rcx
    jz .invalid
    test rdx, rdx
    jz .invalid
    test r8, r8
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
    mov r14, r8
    xor r15d, r15d

    ; Clear 64-byte report.
    xor eax, eax
    mov rcx, 8
    mov rdi, r14
    rep stosq

.record_loop:
    cmp r15, r13
    jae .all_valid

    mov rax, r15
    shl rax, 4
    lea rsi, [r12 + rax]

    ; Validate feature mask.
    cmp qword [rsi], 255
    ja .bad_record

    ; Validate class.
    cmp byte [rsi + 8], 1
    ja .bad_record

    ; Validate source.
    cmp byte [rsi + 9], 1
    jb .bad_record
    cmp byte [rsi + 9], 4
    ja .bad_record

    ; Validate split.
    cmp byte [rsi + 10], 2
    ja .bad_record

    ; Reserved bytes must be zero.
    cmp dword [rsi + 11], 0
    jne .bad_record
    cmp byte [rsi + 15], 0
    jne .bad_record

    ; Check duplicate records against previous records.
    xor ebx, ebx

.duplicate_loop:
    cmp rbx, r15
    jae .count_record

    mov rax, rbx
    shl rax, 4
    lea rdi, [r12 + rax]

    ; Compare meaningful record fields.
    mov rax, [rsi]
    cmp rax, [rdi]
    jne .next_previous

    mov eax, [rsi + 8]
    cmp eax, [rdi + 8]
    jne .next_previous

    jmp .duplicate_found

.next_previous:
    inc rbx
    jmp .duplicate_loop

.duplicate_found:
    inc dword [r14 + 24]
    xor eax, eax
    jmp .finish

.count_record:
    inc dword [r14]

    cmp byte [rsi + 8], 0
    jne .malicious
    inc dword [r14 + 4]
    jmp .count_split

.malicious:
    inc dword [r14 + 8]

.count_split:
    movzx eax, byte [rsi + 10]
    inc dword [r14 + rax*4 + 12]

    ; Count each active feature bit.
    mov rax, [rsi]
    xor ebx, ebx

.feature_loop:
    cmp ebx, 8
    jae .next_record

    bt rax, rbx
    jnc .next_feature

    inc dword [r14 + rbx*4 + 32]

.next_feature:
    inc ebx
    jmp .feature_loop

.next_record:
    inc r15
    jmp .record_loop

.bad_record:
    inc dword [r14 + 28]
    xor eax, eax
    jmp .finish

.all_valid:
    mov eax, 1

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
    xor eax, eax
    ret