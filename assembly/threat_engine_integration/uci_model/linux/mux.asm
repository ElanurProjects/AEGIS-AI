BITS 64
DEFAULT REL

SECTION .text
GLOBAL aegis_mux_select

; Linux x86-64 System V ABI
; RDI = uint64_t* candidates
; RSI = uint64_t count
; EDX = selector
; RCX = optional status pointer
; RAX = selected value
; status: 0 success, 1 invalid

aegis_mux_select:
    test rdi, rdi
    jz .invalid

    test rsi, rsi
    jz .invalid

    cmp rdx, rsi
    jae .invalid

    mov rax, [rdi + rdx*8]

    test rcx, rcx
    jz .success
    mov dword [rcx], 0

.success:
    ret

.invalid:
    xor eax, eax
    test rcx, rcx
    jz .done
    mov dword [rcx], 1

.done:
    ret
