BITS 64
DEFAULT REL

extern aegis_probability_ratio_q32
extern aegis_fixed_log2_q32
extern aegis_threat_analyze
extern aegis_probability_policy

global aegis_probability_ratio_q32_sysv
global aegis_fixed_log2_q32_sysv
global aegis_threat_analyze_sysv
global aegis_probability_policy_sysv

section .text

aegis_probability_ratio_q32_sysv:
    mov rcx, rdi
    mov rdx, rsi
    sub rsp, 40
    call aegis_probability_ratio_q32 wrt ..plt
    add rsp, 40
    ret

aegis_fixed_log2_q32_sysv:
    mov rcx, rdi
    sub rsp, 40
    call aegis_fixed_log2_q32 wrt ..plt
    add rsp, 40
    ret

aegis_threat_analyze_sysv:
    mov rcx, rdi
    mov rdx, rsi
    sub rsp, 40
    call aegis_threat_analyze wrt ..plt
    add rsp, 40
    ret

aegis_probability_policy_sysv:
    mov ecx, edi
    mov rdx, rsi
    sub rsp, 40
    call aegis_probability_policy wrt ..plt
    add rsp, 40
    ret
