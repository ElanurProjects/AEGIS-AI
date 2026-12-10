BITS 64
DEFAULT REL

global aegis_nb_class_likelihood

extern aegis_benign_sample_count
extern aegis_malicious_sample_count
extern aegis_benign_feature_counts
extern aegis_malicious_feature_counts

section .text

; RCX = feature mask (bits 0..7)
; RDX = class: 0 benign, 1 malicious
; RAX = Q32 likelihood score
; Returns zero if class has no training samples.
;
; Naive Bayes with Laplace smoothing.
; Q32 multiplication may underflow for extremely small likelihoods;
; zero is reported rather than presented as a valid probability.

aegis_nb_class_likelihood:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14

    mov rsi, rcx
    mov r14, rdx

    cmp r14, 1
    ja .invalid

    test r14, r14
    jnz .malicious

    mov r12, [rel aegis_benign_sample_count]
    lea r13, [rel aegis_benign_feature_counts]
    jmp .start

.malicious:
    mov r12, [rel aegis_malicious_sample_count]
    lea r13, [rel aegis_malicious_feature_counts]

.start:
    test r12, r12
    jz .invalid

    mov ebx, 1
    shl rbx, 32
    xor edi, edi

.feature_loop:
    cmp edi, 8
    jae .prior

    mov rax, [r13+rdi*8]

    bt rsi, rdi
    jc .present

    ; P(absent | class)
    sub rax, [r13+rdi*8]
    ; Recalculate absent count = class total - present count
    mov rax, r12
    sub rax, [r13+rdi*8]
    jmp .smooth

.present:
    ; P(present | class)
    mov rax, [r13+rdi*8]

.smooth:
    inc rax
    shl rax, 32
    xor edx, edx
    mov r10, r12
    add r10, 2
    div r10
    mov r10, rax

    mov rax, rbx
    mul r10
    shrd rax, rdx, 32
    mov rbx, rax

    test rbx, rbx
    jz .underflow

    inc edi
    jmp .feature_loop

.prior:
    ; Multiply by Laplace-smoothed class prior.
    mov rax, r12
    inc rax
    shl rax, 32

    xor edx, edx
    mov r10, [rel aegis_benign_sample_count]
    add r10, [rel aegis_malicious_sample_count]
    add r10, 2
    div r10
    mov r10, rax

    mov rax, rbx
    mul r10
    shrd rax, rdx, 32
    jmp .finish

.underflow:
    xor eax, eax
    jmp .finish

.invalid:
    xor eax, eax

.finish:
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret