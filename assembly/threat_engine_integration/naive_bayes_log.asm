BITS 64
DEFAULT REL

%define FEATURE_COUNT 8
%define INVALID_SCORE 8000000000000000h

global aegis_nb_log_score

extern aegis_training_sample_count
extern aegis_benign_sample_count
extern aegis_malicious_sample_count
extern aegis_benign_feature_counts
extern aegis_malicious_feature_counts

extern aegis_probability_ratio_q32
extern aegis_fixed_log2_q32

section .text

; RCX = feature mask (0..255)
; RDX = class (0 benign, 1 malicious)
;
; RAX = signed Q16.16 log score
; INT64_MIN indicates invalid model/input.
;
; Uses Laplace smoothing:
; Prior: (class_count + 1) / (training_count + 2)
; Feature present: (feature_count + 1) / (class_count + 2)
; Feature absent: (class_count - feature_count + 1) / (class_count + 2)

aegis_nb_log_score:
    cmp rcx, 0FFh
    ja .invalid

    cmp edx, 1
    ja .invalid

    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32

    mov r15, rcx
    mov r14d, edx

    mov r13, [rel aegis_training_sample_count]
    test r13, r13
    jz .invalid_restore

    test r14d, r14d
    jnz .malicious_class

    mov r12, [rel aegis_benign_sample_count]
    lea rsi, [rel aegis_benign_feature_counts]
    jmp .class_ready

.malicious_class:
    mov r12, [rel aegis_malicious_sample_count]
    lea rsi, [rel aegis_malicious_feature_counts]

.class_ready:
    test r12, r12
    jz .invalid_restore

    cmp r12, r13
    ja .invalid_restore

    ; Prior probability: (class_count + 1) / (total + 2)
    mov rcx, r12
    inc rcx

    mov rdx, r13
    add rdx, 2

    call aegis_probability_ratio_q32 wrt ..plt
    test rax, rax
    jz .invalid_restore

    mov rcx, rax
    call aegis_fixed_log2_q32 wrt ..plt
    mov rbx, INVALID_SCORE
    cmp rax, rbx
    je .invalid_restore

    mov rdi, rax
    xor ebx, ebx

.feature_loop:
    cmp ebx, FEATURE_COUNT
    jae .complete

    mov r8, [rsi+rbx*8]
    cmp r8, r12
    ja .invalid_restore

    ; Default: feature absent.
    ; Numerator = class_count - feature_count + 1.
    mov rcx, r12
    sub rcx, r8
    inc rcx

    ; If feature is present: feature_count + 1.
    bt r15, rbx
    jnc .numerator_ready

    mov rcx, r8
    inc rcx

.numerator_ready:
    ; Denominator = class_count + 2.
    mov rdx, r12
    add rdx, 2

    call aegis_probability_ratio_q32 wrt ..plt
    test rax, rax
    jz .invalid_restore

    mov rcx, rax
    call aegis_fixed_log2_q32 wrt ..plt
    mov r8, INVALID_SCORE
    cmp rax, r8
    je .invalid_restore

    add rdi, rax
    jo .invalid_restore

    inc ebx
    jmp .feature_loop

.complete:
    mov rax, rdi
    jmp .finish

.invalid_restore:
    mov rax, INVALID_SCORE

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
    mov rax, INVALID_SCORE
    ret