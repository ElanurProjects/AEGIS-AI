bits 64
default rel

extern aegis_statistical_final_report
extern aegis_reliability_reset
extern printf
global main

section .data

predictions:
    db 1, 1, 0, 0, 1

actual:
    db 1, 0, 0, 1, 1

align 8
report:
    times 48 db 0

msg1: db "PASS: CONFUSION MATRIX INTEGRATED", 10, 0
msg2: db "PASS: BRIER CALIBRATION INTEGRATED", 10, 0
msg3: db "PASS: ECE CALIBRATION INTEGRATED", 10, 0
msg4: db "PASS: FINAL REPORT SAMPLE COUNT", 10, 0
msgf: db "FAIL: STATISTICAL FINAL REPORT", 10, 0
done: db "AEGIS STATISTICAL ENGINE: FINAL RUNTIME PASS", 10, 0

section .text

main:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    ; Reset persistent metrics before this probe.
    call aegis_reliability_reset

    lea rcx, [rel predictions]
    lea rdx, [rel actual]
    mov r8d, 5
    lea r9, [rel report]

    call aegis_statistical_final_report
    test eax, eax
    jz .failure

    cmp dword [rel report + 44], 1
    jne .failure

    lea rcx, [rel msg1]
    call printf

    ; Brier score expected from probabilities 100%,100%,0%,0%,100%
    ; against labels 1,0,0,1,1: 4000 basis points.
    cmp dword [rel report + 32], 4000
    jne .failure

    lea rcx, [rel msg2]
    call printf

    ; ECE must be a valid basis-point result.
    cmp dword [rel report + 36], 0
    jb .failure
    cmp dword [rel report + 36], 10000
    ja .failure

    lea rcx, [rel msg3]
    call printf

    cmp dword [rel report + 40], 5
    jne .failure

    lea rcx, [rel msg4]
    call printf

    lea rcx, [rel done]
    call printf

    xor eax, eax
    jmp .exit

.failure:
    lea rcx, [rel msgf]
    call printf
    mov eax, 1

.exit:
    add rsp, 32
    pop rbp
    ret