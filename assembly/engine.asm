
bits 64
default rel

section .text

global aegis_add
global aegis_sub
global aegis_mul
global aegis_div
global aegis_mod
global aegis_and
global aegis_or
global aegis_xor
global aegis_not
global aegis_neg
global aegis_inc
global aegis_dec
global aegis_shl
global aegis_shr
global aegis_cmp_flags
global aegis_test_flags
global aegis_stack_add

; Arithmetic

aegis_add:
    mov rax, rcx
    add rax, rdx
    ret

aegis_sub:
    mov rax, rcx
    sub rax, rdx
    ret

aegis_mul:
    mov rax, rcx
    imul rax, rdx
    ret

; Unsigned division
; Division by zero returns 0.

aegis_div:
    test rdx, rdx
    jz .div_zero
    mov r8, rdx
    mov rax, rcx
    xor edx, edx
    div r8
    ret
.div_zero:
    xor eax, eax
    ret

; Unsigned remainder

aegis_mod:
    test rdx, rdx
    jz .mod_zero
    mov r8, rdx
    mov rax, rcx
    xor edx, edx
    div r8
    mov rax, rdx
    ret
.mod_zero:
    xor eax, eax
    ret

; Logical operations

aegis_and:
    mov rax, rcx
    and rax, rdx
    ret

aegis_or:
    mov rax, rcx
    or rax, rdx
    ret

aegis_xor:
    mov rax, rcx
    xor rax, rdx
    ret

aegis_not:
    mov rax, rcx
    not rax
    ret

aegis_neg:
    mov rax, rcx
    neg rax
    ret

; Increment / decrement

aegis_inc:
    mov rax, rcx
    inc rax
    ret

aegis_dec:
    mov rax, rcx
    dec rax
    ret

; Shift operations

aegis_shl:
    mov rax, rcx
    mov ecx, edx
    shl rax, cl
    ret

aegis_shr:
    mov rax, rcx
    mov ecx, edx
    shr rax, cl
    ret

; CMP flags:
; bit 0 = CF
; bit 1 = ZF
; bit 2 = SF
; bit 3 = OF

aegis_cmp_flags:
    cmp rcx, rdx

    setc al
    setz r10b
    sets r11b
    seto r9b

    movzx eax, al

    movzx r10d, r10b
    shl r10d, 1
    or eax, r10d

    movzx r11d, r11b
    shl r11d, 2
    or eax, r11d

    movzx r9d, r9b
    shl r9d, 3
    or eax, r9d

    ret

; TEST flags:
; bit 0 = ZF
; bit 1 = SF
; bit 2 = PF

aegis_test_flags:
    test rcx, rdx

    setz al
    sets r10b
    setp r11b

    movzx eax, al

    movzx r10d, r10b
    shl r10d, 1
    or eax, r10d

    movzx r11d, r11b
    shl r11d, 2
    or eax, r11d

    ret

; Real stack PUSH / POP operation

aegis_stack_add:
    push rcx
    push rdx
    pop r10
    pop rax
    add rax, r10
    ret

; ============================================================
; AEGIS SECURITY ENGINE - NATIVE NASM x86-64
; Recovered behavior reproduced from the previous DLL
; Windows x64 ABI
; ============================================================

global calculate_risk
global get_feature_mask
global control_decision
global analyze_packet
global analyze_visual
global logical_alu
global aegis_packet_features
global aegis_intelligence_risk

section .text

; RCX=size, RDX=rate, R8=failed, R9=unusual_port
; Return: risk score 0..100
calculate_risk:
    xor eax, eax
    xor r10d, r10d

    cmp ecx, 1400
    seta r11b
    movzx r11d, r11b
    or r10d, r11d

    cmp edx, 1000
    seta r11b
    movzx r11d, r11b
    shl r11d, 1
    or r10d, r11d

    cmp r8d, 10
    seta r11b
    movzx r11d, r11b
    shl r11d, 2
    or r10d, r11d

    test r9d, r9d
    setnz r11b
    movzx r11d, r11b
    shl r11d, 3
    or r10d, r11d

    test r10d, 1
    jz .risk_rate
    add eax, 25
.risk_rate:
    test r10d, 2
    jz .risk_failed
    add eax, 25
.risk_failed:
    test r10d, 4
    jz .risk_port
    add eax, 30
.risk_port:
    test r10d, 8
    jz .risk_finish
    add eax, 20
.risk_finish:
    cmp eax, 100
    jbe .risk_done
    mov eax, 100
.risk_done:
    ret

; RCX=size, RDX=rate, R8=failed, R9=unusual_port
; Return: feature mask
get_feature_mask:
    xor eax, eax

    cmp ecx, 1400
    seta al
    movzx eax, al

    cmp edx, 1000
    seta r10b
    movzx r10d, r10b
    shl r10d, 1
    or eax, r10d

    cmp r8d, 10
    seta r10b
    movzx r10d, r10b
    shl r10d, 2
    or eax, r10d

    test r9d, r9d
    setnz r10b
    movzx r10d, r10b
    shl r10d, 3
    or eax, r10d
    ret

; RCX=feature mask
; Return: 0 NORMAL, 1 WARNING, 2 CRITICAL
control_decision:
    and ecx, 0x0F
    xor edx, edx

.decision_count_loop:
    test ecx, ecx
    jz .decision_counted
    mov r8d, ecx
    and r8d, 1
    add edx, r8d
    shr ecx, 1
    jmp .decision_count_loop

.decision_counted:
    xor eax, eax
    cmp edx, 3
    jae .decision_critical
    test edx, edx
    jz .decision_done
    mov eax, 1
    ret

.decision_critical:
    mov eax, 2

.decision_done:
    ret

; RCX=size, RDX=rate, R8=failed, R9=unusual_port
; Return: (decision << 4) | feature_mask
analyze_packet:
    sub rsp, 0x48
    mov [rsp+0x20], rcx
    mov [rsp+0x28], rdx
    mov [rsp+0x30], r8
    mov [rsp+0x38], r9

    call get_feature_mask
    mov [rsp+0x40], eax
    mov ecx, eax
    call control_decision

    shl eax, 4
    or eax, [rsp+0x40]
    add rsp, 0x48
    ret

; RCX/RDX/R8/R9 = four visual indicators
; Return: (decision << 4) | feature_mask
; 0 indicators: NORMAL, 1-2: WARNING, 3-4: CRITICAL
analyze_visual:
    xor eax, eax

    test rcx, rcx
    jz .visual_second
    or eax, 1
.visual_second:
    test rdx, rdx
    jz .visual_third
    or eax, 2
.visual_third:
    test r8, r8
    jz .visual_fourth
    or eax, 4
.visual_fourth:
    test r9, r9
    jz .visual_classify
    or eax, 8

.visual_classify:
    mov r10d, eax
    xor edx, edx

    test r10d, 1
    jz .visual_count2
    inc edx
.visual_count2:
    test r10d, 2
    jz .visual_count3
    inc edx
.visual_count3:
    test r10d, 4
    jz .visual_count4
    inc edx
.visual_count4:
    test r10d, 8
    jz .visual_decide
    inc edx

.visual_decide:
    xor eax, eax
    cmp edx, 3
    jae .visual_critical
    test edx, edx
    jz .visual_pack
    mov eax, 1
    jmp .visual_pack
.visual_critical:
    mov eax, 2
.visual_pack:
    shl eax, 4
    or eax, r10d
    ret

; RCX=A, RDX=B, R8=operation
; 0 AND, 1 OR, 2 XOR, 3 NOT A
; Matches the recovered 32-bit operation behavior.
logical_alu:
    mov rax, rcx
    cmp r8, 0
    je .alu_and
    cmp r8, 1
    je .alu_or
    cmp r8, 2
    je .alu_xor
    cmp r8, 3
    je .alu_not
    xor eax, eax
    ret

.alu_and:
    and rax, rdx
    ret

.alu_or:
    or rax, rdx
    ret

.alu_xor:
    xor rax, rdx
    ret

.alu_not:
    not rax
    ret
; AEGIS SECURITY INTELLIGENCE RISK ENGINE
; RCX=protocol, RDX=sensitive_port, R8=large_packet
; R9=port_scan, [RSP+40]=high_traffic
; Returns risk score in EAX, capped at 100.

aegis_intelligence_risk:
    xor eax, eax

    test ecx, ecx
    jz .intel_port
    add eax, 20

.intel_port:
    test edx, edx
    jz .intel_large
    add eax, 20

.intel_large:
    test r8d, r8d
    jz .intel_scan
    add eax, 15

.intel_scan:
    test r9d, r9d
    jz .intel_traffic
    add eax, 35

.intel_traffic:
    cmp qword [rsp+40], 0
    je .intel_finish
    add eax, 20

.intel_finish:
    cmp eax, 100
    jbe .intel_done
    mov eax, 100

.intel_done:
    ret

; ============================================================
; AEGIS PACKET FEATURE EXTRACTION
; RCX = packet_size
; RDX = packet_rate
; R8  = failed_connections
; R9  = destination_port
; [RSP+40] = destination_port_available
;
; EAX bit 0 = large packet (>1400)
; EAX bit 1 = high packet rate (>1000)
; EAX bit 2 = connection resets (>10)
; EAX bit 3 = uncommon destination port
; ============================================================

aegis_packet_features:
    xor eax, eax

    cmp rcx, 1400
    jbe .pf_rate
    or eax, 1

.pf_rate:
    cmp rdx, 1000
    jbe .pf_resets
    or eax, 2

.pf_resets:
    cmp r8, 10
    jbe .pf_port
    or eax, 4

.pf_port:
    cmp qword [rsp+40], 0
    je .pf_done

    cmp r9d, 1
    jb .pf_done

    cmp r9d, 49152
    jae .pf_done

    ; Common service ports
    cmp r9d, 20
    je .pf_done
    cmp r9d, 21
    je .pf_done
    cmp r9d, 22
    je .pf_done
    cmp r9d, 23
    je .pf_done
    cmp r9d, 25
    je .pf_done
    cmp r9d, 53
    je .pf_done
    cmp r9d, 67
    je .pf_done
    cmp r9d, 68
    je .pf_done
    cmp r9d, 80
    je .pf_done
    cmp r9d, 110
    je .pf_done
    cmp r9d, 123
    je .pf_done
    cmp r9d, 143
    je .pf_done
    cmp r9d, 161
    je .pf_done
    cmp r9d, 162
    je .pf_done
    cmp r9d, 389
    je .pf_done
    cmp r9d, 443
    je .pf_done
    cmp r9d, 445
    je .pf_done
    cmp r9d, 465
    je .pf_done
    cmp r9d, 587
    je .pf_done
    cmp r9d, 993
    je .pf_done
    cmp r9d, 995
    je .pf_done
    cmp r9d, 1433
    je .pf_done
    cmp r9d, 3306
    je .pf_done
    cmp r9d, 3389
    je .pf_done
    cmp r9d, 5432
    je .pf_done
    cmp r9d, 5353
    je .pf_done
    cmp r9d, 5355
    je .pf_done
    cmp r9d, 5900
    je .pf_done
    cmp r9d, 8080
    je .pf_done
    cmp r9d, 8443
    je .pf_done
    cmp r9d, 8888
    je .pf_done
    cmp r9d, 1900
    je .pf_done

    or eax, 8

.pf_done:
    ret



global aegis_popcount64
global aegis_clz64
global aegis_ctz64
global aegis_rotl64
global aegis_rotr64
global aegis_min_u64
global aegis_max_u64
global aegis_abs_i64
global aegis_clamp_u64
global aegis_mix64

section .text

; 1. Count set bits
aegis_popcount64:
    mov rax, rcx
    xor edx, edx
.pop_loop:
    test rax, rax
    jz .pop_done
    mov r8, rax
    and r8, 1
    add rdx, r8
    shr rax, 1
    jmp .pop_loop
.pop_done:
    mov rax, rdx
    ret

; 2. Count leading zero bits
aegis_clz64:
    test rcx, rcx
    jz .clz_zero
    bsr rax, rcx
    mov rdx, 63
    sub rdx, rax
    mov rax, rdx
    ret
.clz_zero:
    mov eax, 64
    ret

; 3. Count trailing zero bits
aegis_ctz64:
    test rcx, rcx
    jz .ctz_zero
    bsf rax, rcx
    ret
.ctz_zero:
    mov eax, 64
    ret

; 4. Rotate left
aegis_rotl64:
    mov rax, rcx
    mov cl, dl
    rol rax, cl
    ret

; 5. Rotate right
aegis_rotr64:
    mov rax, rcx
    mov cl, dl
    ror rax, cl
    ret

; 6. Unsigned minimum
aegis_min_u64:
    mov rax, rcx
    cmp rax, rdx
    cmova rax, rdx
    ret

; 7. Unsigned maximum
aegis_max_u64:
    mov rax, rcx
    cmp rax, rdx
    cmovb rax, rdx
    ret

; 8. Signed absolute value
aegis_abs_i64:
    mov rax, rcx
    test rax, rax
    jns .abs_done
    neg rax
.abs_done:
    ret

; 9. Clamp value between minimum and maximum
; RCX=value, RDX=min, R8=max
aegis_clamp_u64:
    mov rax, rcx
    cmp rax, rdx
    cmovb rax, rdx
    cmp rax, r8
    cmova rax, r8
    ret

; 10. 64-bit mixing function
aegis_mix64:
    mov rax, rcx
    mov r8, 0x9E3779B97F4A7C15
    xor rax, r8
    mov r8, 0xBF58476D1CE4E5B9
    shr rax, 30
    xor rax, rcx
    imul rax, r8
    mov r8, 0x94D049BB133111EB
    mov rdx, rax
    shr rdx, 27
    xor rax, rdx
    imul rax, r8
    mov rdx, rax
    shr rdx, 31
    xor rax, rdx
    ret

global aegis_bswap64
global aegis_bswap32
global aegis_bitreverse64
global aegis_parity64
global aegis_is_power2
global aegis_align_up
global aegis_align_down
global aegis_sat_add_u64
global aegis_sat_sub_u64
global aegis_rotl32

section .text

; 1. Reverse byte order in 64-bit value
aegis_bswap64:
    mov rax, rcx
    bswap rax
    ret

; 2. Reverse byte order in 32-bit value
aegis_bswap32:
    mov eax, ecx
    bswap eax
    ret

; 3. Reverse all 64 bits
aegis_bitreverse64:
    xor eax, eax
    mov r8, rcx
    mov r9d, 64
.reverse_loop:
    shl rax, 1
    shr r8, 1
    adc rax, 0
    dec r9d
    jnz .reverse_loop
    ret

; 4. Calculate parity of all 64 bits
aegis_parity64:
    xor eax, eax
.parity_loop:
    test rcx, rcx
    jz .parity_done
    mov r8, rcx
    and r8, 1
    xor eax, r8d
    shr rcx, 1
    jmp .parity_loop
.parity_done:
    ret

; 5. Check whether value is a power of two
aegis_is_power2:
    test rcx, rcx
    jz .not_power
    lea rax, [rcx - 1]
    test rax, rcx
    jnz .not_power
    mov eax, 1
    ret
.not_power:
    xor eax, eax
    ret

; 6. Align upward; RDX must be a power of two
aegis_align_up:
    test rdx, rdx
    jz .align_up_invalid
    lea rax, [rdx - 1]
    test rax, rdx
    jnz .align_up_invalid
    lea rax, [rcx + rdx - 1]
    jc .align_up_invalid
    not rdx
    and rax, rdx
    ret
.align_up_invalid:
    mov rax, rcx
    ret

; 7. Align downward; RDX must be a power of two
aegis_align_down:
    test rdx, rdx
    jz .align_down_invalid
    lea rax, [rdx - 1]
    test rax, rdx
    jnz .align_down_invalid
    mov rax, rdx
    dec rax
    not rax
    and rax, rcx
    ret
.align_down_invalid:
    mov rax, rcx
    ret

; 8. Unsigned saturating addition
aegis_sat_add_u64:
    mov rax, rcx
    add rax, rdx
    jnc .sat_add_done
    mov rax, -1
.sat_add_done:
    ret

; 9. Unsigned saturating subtraction
aegis_sat_sub_u64:
    mov rax, rcx
    sub rax, rdx
    jnc .sat_sub_done
    xor eax, eax
.sat_sub_done:
    ret

; 10. Rotate 32-bit value left
aegis_rotl32:
    mov eax, ecx
    mov cl, dl
    rol eax, cl
    ret

global aegis_mem_copy
global aegis_mem_set
global aegis_mem_compare
global aegis_mem_xor
global aegis_checksum8
global aegis_crc32
global aegis_mem_find
global aegis_mem_count
global aegis_mem_zero
global aegis_secure_equal

section .text

; 1. Copy memory: RCX=destination, RDX=source, R8=count
aegis_mem_copy:
    mov rax, rcx
    test r8, r8
    jz .copy_done
    push rsi
    push rdi
    mov rdi, rcx
    mov rsi, rdx
    mov rcx, r8
    rep movsb
    pop rdi
    pop rsi
.copy_done:
    ret

; 2. Set memory: RCX=destination, RDX=byte, R8=count
aegis_mem_set:
    mov rax, rcx
    test r8, r8
    jz .set_done
    push rdi
    mov rdi, rcx
    mov rcx, r8
    mov al, dl
    rep stosb
    pop rdi
    mov rax, rcx
.set_done:
    ret

; 3. Compare memory: RCX=first, RDX=second, R8=count
; Returns -1, 0, or 1 (unsigned byte comparison)
aegis_mem_compare:
    xor eax, eax
    test r8, r8
    jz .compare_done
.compare_loop:
    movzx eax, byte [rcx]
    movzx r9d, byte [rdx]
    cmp eax, r9d
    jb .compare_less
    ja .compare_greater
    inc rcx
    inc rdx
    dec r8
    jnz .compare_loop
    xor eax, eax
    ret
.compare_less:
    mov rax, -1
    ret
.compare_greater:
    mov eax, 1
.compare_done:
    ret

; 4. XOR memory in place: RCX=buffer, RDX=key byte, R8=count
aegis_mem_xor:
    mov r9b, dl
    xor eax, eax
.xor_loop:
    test r8, r8
    jz .xor_done
    xor byte [rcx], r9b
    inc rcx
    inc rax
    dec r8
    jmp .xor_loop
.xor_done:
    ret

; 5. Byte checksum: RCX=buffer, RDX=count
aegis_checksum8:
    xor eax, eax
    test rdx, rdx
    jz .checksum_done
.checksum_loop:
    movzx r8d, byte [rcx]
    add eax, r8d
    inc rcx
    dec rdx
    jnz .checksum_loop
.checksum_done:
    ret

; 6. Software CRC32: RCX=buffer, RDX=count
; Standard reflected polynomial 0xEDB88320, init/final XOR FFFFFFFF
aegis_crc32:
    mov r8, rcx
    mov r9, rdx
    mov r10d, 0xFFFFFFFF
.crc_byte:
    test r9, r9
    jz .crc_finish
    movzx eax, byte [r8]
    xor r10d, eax
    mov r11d, 8
.crc_bit:
    mov eax, r10d
    and eax, 1
    shr r10d, 1
    test eax, eax
    jz .crc_next_bit
    xor r10d, 0xEDB88320
.crc_next_bit:
    dec r11d
    jnz .crc_bit
    inc r8
    dec r9
    jmp .crc_byte
.crc_finish:
    mov eax, r10d
    not eax
    ret

; 7. Find byte: RCX=buffer, RDX=target, R8=count
; Returns offset, or -1 when absent
aegis_mem_find:
    xor r9d, r9d
    mov r10b, dl
.find_loop:
    test r8, r8
    jz .find_missing
    cmp byte [rcx], r10b
    je .find_found
    inc rcx
    inc r9
    dec r8
    jmp .find_loop
.find_found:
    mov rax, r9
    ret
.find_missing:
    mov rax, -1
    ret

; 8. Count byte occurrences: RCX=buffer, RDX=target, R8=count
aegis_mem_count:
    xor rax, rax
    mov r9b, dl
.count_loop:
    test r8, r8
    jz .count_done
    cmp byte [rcx], r9b
    jne .count_next
    inc rax
.count_next:
    inc rcx
    dec r8
    jmp .count_loop
.count_done:
    ret

; 9. Zero memory: RCX=buffer, RDX=count
aegis_mem_zero:
    mov r8, rdx
    xor edx, edx
    jmp aegis_mem_set

; 10. Constant-time equality: RCX=first, RDX=second, R8=count
; Returns 1 if equal, 0 otherwise
aegis_secure_equal:
    xor r9d, r9d
.secure_loop:
    test r8, r8
    jz .secure_finish
    mov al, byte [rcx]
    xor al, byte [rdx]
    or r9b, al
    inc rcx
    inc rdx
    dec r8
    jmp .secure_loop
.secure_finish:
    test r9b, r9b
    setz al
    movzx eax, al
    ret

global aegis_fnv1a64
global aegis_crc16
global aegis_crc32c
global aegis_checksum16
global aegis_ascii_lower
global aegis_ascii_upper
global aegis_ascii_is_digit
global aegis_ascii_is_hex
global aegis_ascii_is_printable
global aegis_hamming64

section .text

; 1. FNV-1a 64-bit hash: RCX=buffer, RDX=length
aegis_fnv1a64:
    mov r8, rcx
    mov r9, rdx
    mov rax, 0xCBF29CE484222325
    mov r10, 0x100000001B3
.fnv_loop:
    test r9, r9
    jz .fnv_done
    movzx r11d, byte [r8]
    xor rax, r11
    imul rax, r10
    inc r8
    dec r9
    jmp .fnv_loop
.fnv_done:
    ret

; 2. CRC16-CCITT-FALSE: init FFFF, poly 1021
aegis_crc16:
    mov r8, rcx
    mov r9, rdx
    mov r10d, 0xFFFF
.crc16_byte:
    test r9, r9
    jz .crc16_done
    movzx eax, byte [r8]
    shl eax, 8
    xor r10w, ax
    mov r11d, 8
.crc16_bit:
    test r10w, 0x8000
    jz .crc16_shift
    shl r10w, 1
    xor r10w, 0x1021
    jmp .crc16_next
.crc16_shift:
    shl r10w, 1
.crc16_next:
    dec r11d
    jnz .crc16_bit
    inc r8
    dec r9
    jmp .crc16_byte
.crc16_done:
    movzx eax, r10w
    ret

; 3. CRC32C: reflected Castagnoli polynomial
aegis_crc32c:
    mov r8, rcx
    mov r9, rdx
    mov r10d, 0xFFFFFFFF
.crc32c_byte:
    test r9, r9
    jz .crc32c_done
    movzx eax, byte [r8]
    xor r10d, eax
    mov r11d, 8
.crc32c_bit:
    mov eax, r10d
    and eax, 1
    shr r10d, 1
    test eax, eax
    jz .crc32c_next
    xor r10d, 0x82F63B78
.crc32c_next:
    dec r11d
    jnz .crc32c_bit
    inc r8
    dec r9
    jmp .crc32c_byte
.crc32c_done:
    mov eax, r10d
    not eax
    ret

; 4. 16-bit additive checksum: RCX=buffer, RDX=length
aegis_checksum16:
    xor eax, eax
    test rdx, rdx
    jz .sum16_done
.sum16_loop:
    movzx r8d, byte [rcx]
    add ax, r8w
    inc rcx
    dec rdx
    jnz .sum16_loop
.sum16_done:
    movzx eax, ax
    ret

; 5. Convert ASCII lowercase in-place; return changed count
aegis_ascii_lower:
    xor eax, eax
    mov r8, rcx
    mov r9, rdx
.lower_loop:
    test r9, r9
    jz .lower_done
    mov r10b, byte [r8]
    cmp r10b, 'A'
    jb .lower_next
    cmp r10b, 'Z'
    ja .lower_next
    add byte [r8], 32
    inc rax
.lower_next:
    inc r8
    dec r9
    jmp .lower_loop
.lower_done:
    ret

; 6. Convert ASCII uppercase in-place; return changed count
aegis_ascii_upper:
    xor eax, eax
    mov r8, rcx
    mov r9, rdx
.upper_loop:
    test r9, r9
    jz .upper_done
    mov r10b, byte [r8]
    cmp r10b, 'a'
    jb .upper_next
    cmp r10b, 'z'
    ja .upper_next
    sub byte [r8], 32
    inc rax
.upper_next:
    inc r8
    dec r9
    jmp .upper_loop
.upper_done:
    ret

; 7. ASCII digit check: RCX=character
aegis_ascii_is_digit:
    xor eax, eax
    cmp ecx, '0'
    jb .digit_done
    cmp ecx, '9'
    ja .digit_done
    mov eax, 1
.digit_done:
    ret

; 8. ASCII hexadecimal character check
aegis_ascii_is_hex:
    mov eax, ecx
    sub eax, '0'
    cmp eax, 9
    jbe .hex_yes
    mov eax, ecx
    or eax, 0x20
    sub eax, 'a'
    cmp eax, 5
    jbe .hex_yes
    xor eax, eax
    ret
.hex_yes:
    mov eax, 1
    ret

; 9. Printable ASCII check: 0x20..0x7E
aegis_ascii_is_printable:
    xor eax, eax
    cmp ecx, 0x20
    jb .print_done
    cmp ecx, 0x7E
    ja .print_done
    mov eax, 1
.print_done:
    ret

; 10. Hamming distance: number of differing bits
aegis_hamming64:
    xor rcx, rdx
    xor eax, eax
.hamming_loop:
    test rcx, rcx
    jz .hamming_done
    mov r8, rcx
    and r8, 1
    add rax, r8
    shr rcx, 1
    jmp .hamming_loop
.hamming_done:
    ret

global aegis_port_is_sensitive
global aegis_port_is_common
global aegis_tcp_flags_mask
global aegis_risk_level
global aegis_packet_size_class
global aegis_rate_level
global aegis_ipv4_is_private
global aegis_ipv4_is_multicast
global aegis_ipv4_is_loopback
global aegis_port_is_ephemeral

section .text

; 1. Sensitive destination port check
; RCX = port
aegis_port_is_sensitive:
    xor eax, eax
    cmp ecx, 23
    je .sensitive_yes
    cmp ecx, 445
    je .sensitive_yes
    cmp ecx, 3389
    je .sensitive_yes
    cmp ecx, 4444
    je .sensitive_yes
    cmp ecx, 5555
    je .sensitive_yes
    ret
.sensitive_yes:
    mov eax, 1
    ret

; 2. Common service port check
aegis_port_is_common:
    xor eax, eax
    cmp ecx, 20
    je .common_yes
    cmp ecx, 21
    je .common_yes
    cmp ecx, 22
    je .common_yes
    cmp ecx, 25
    je .common_yes
    cmp ecx, 53
    je .common_yes
    cmp ecx, 80
    je .common_yes
    cmp ecx, 110
    je .common_yes
    cmp ecx, 143
    je .common_yes
    cmp ecx, 443
    je .common_yes
    cmp ecx, 993
    je .common_yes
    cmp ecx, 995
    je .common_yes
    cmp ecx, 8080
    je .common_yes
    ret
.common_yes:
    mov eax, 1
    ret

; 3. Return the low 8 TCP flag bits
; RCX = raw TCP flags
aegis_tcp_flags_mask:
    mov eax, ecx
    and eax, 0xFF
    ret

; 4. Convert risk score to level: 0 LOW, 1 MEDIUM, 2 HIGH
; RCX = risk score
aegis_risk_level:
    xor eax, eax
    cmp ecx, 30
    jb .risk_done
    mov eax, 1
    cmp ecx, 60
    jb .risk_done
    mov eax, 2
.risk_done:
    ret

; 5. Packet size class: 0 small, 1 normal, 2 large, 3 oversized
; RCX = bytes
aegis_packet_size_class:
    xor eax, eax
    cmp rcx, 512
    jbe .size_done
    mov eax, 1
    cmp rcx, 1400
    jbe .size_done
    mov eax, 2
    cmp rcx, 9000
    jbe .size_done
    mov eax, 3
.size_done:
    ret

; 6. Packet rate class: 0 low, 1 elevated, 2 high
; RCX = packets per second
aegis_rate_level:
    xor eax, eax
    cmp rcx, 100
    jbe .rate_done
    mov eax, 1
    cmp rcx, 1000
    jbe .rate_done
    mov eax, 2
.rate_done:
    ret

; 7. IPv4 private address check
; RCX = address in conventional numeric form, e.g. 0x0A000001
aegis_ipv4_is_private:
    mov eax, ecx
    shr eax, 24
    cmp eax, 10
    je .private_yes

    mov eax, ecx
    shr eax, 24
    cmp eax, 172
    jne .private_192
    mov eax, ecx
    shr eax, 16
    and eax, 0xFF
    cmp eax, 16
    jb .private_no
    cmp eax, 31
    jbe .private_yes

.private_192:
    mov eax, ecx
    shr eax, 24
    cmp eax, 192
    jne .private_no
    mov eax, ecx
    shr eax, 16
    and eax, 0xFF
    cmp eax, 168
    je .private_yes

.private_no:
    xor eax, eax
    ret
.private_yes:
    mov eax, 1
    ret

; 8. IPv4 multicast check: 224.0.0.0/4
aegis_ipv4_is_multicast:
    mov eax, ecx
    shr eax, 28
    cmp eax, 14
    sete al
    movzx eax, al
    ret

; 9. IPv4 loopback check: 127.0.0.0/8
aegis_ipv4_is_loopback:
    mov eax, ecx
    shr eax, 24
    cmp eax, 127
    sete al
    movzx eax, al
    ret

; 10. Dynamic/private client port range check
; RCX = port; range 49152..65535
aegis_port_is_ephemeral:
    xor eax, eax
    cmp ecx, 49152
    jb .ephemeral_done
    cmp ecx, 65535
    ja .ephemeral_done
    mov eax, 1
.ephemeral_done:
    ret

global aegis_ipv4_pack
global aegis_ipv4_valid
global aegis_ipv4_private
global aegis_ipv4_prefix_mask
global aegis_ipv4_subnet_match
global aegis_port_valid
global aegis_port_privileged
global aegis_tcp_syn_set
global aegis_tcp_connection_start
global aegis_range_check

section .text

aegis_ipv4_pack:
    cmp rcx, 255
    ja .pack_invalid
    cmp rdx, 255
    ja .pack_invalid
    cmp r8, 255
    ja .pack_invalid
    cmp r9, 255
    ja .pack_invalid
    shl ecx, 24
    shl edx, 16
    shl r8d, 8
    or ecx, edx
    or ecx, r8d
    or ecx, r9d
    mov eax, ecx
    ret
.pack_invalid:
    xor eax, eax
    ret

aegis_ipv4_valid:
    mov eax, 1
    shr rcx, 32
    jz .ipv4_valid_done
    xor eax, eax
.ipv4_valid_done:
    ret

aegis_ipv4_private:
    mov eax, ecx
    shr eax, 24
    cmp eax, 10
    je .private_yes
    mov eax, ecx
    shr eax, 20
    cmp eax, 0xAC1
    je .private_yes
    mov eax, ecx
    shr eax, 16
    cmp eax, 0xC0A8
    je .private_yes
    xor eax, eax
    ret
.private_yes:
    mov eax, 1
    ret

aegis_ipv4_prefix_mask:
    cmp ecx, 32
    ja .mask_invalid
    test ecx, ecx
    jz .mask_zero
    mov eax, -1
    mov edx, 32
    sub edx, ecx
    mov ecx, edx
    shl eax, cl
    ret
.mask_zero:
    xor eax, eax
    ret
.mask_invalid:
    xor eax, eax
    ret

; RCX=IP, RDX=network, R8=prefix
; Preserve original IP in R10D while creating mask.
aegis_ipv4_subnet_match:
    cmp r8d, 32
    ja .subnet_no
    mov r10d, ecx
    test r8d, r8d
    jz .subnet_yes
    mov r9d, -1
    mov ecx, 32
    sub ecx, r8d
    shl r9d, cl
    and r10d, r9d
    and edx, r9d
    cmp r10d, edx
    sete al
    movzx eax, al
    ret
.subnet_yes:
    mov eax, 1
    ret
.subnet_no:
    xor eax, eax
    ret

aegis_port_valid:
    test ecx, ecx
    jz .port_invalid
    cmp ecx, 65535
    ja .port_invalid
    mov eax, 1
    ret
.port_invalid:
    xor eax, eax
    ret

aegis_port_privileged:
    test ecx, ecx
    jz .priv_port_no
    cmp ecx, 1024
    jae .priv_port_no
    mov eax, 1
    ret
.priv_port_no:
    xor eax, eax
    ret

aegis_tcp_syn_set:
    test ecx, 2
    setnz al
    movzx eax, al
    ret

aegis_tcp_connection_start:
    mov eax, ecx
    and eax, 18
    cmp eax, 2
    sete al
    movzx eax, al
    ret

aegis_range_check:
    cmp rcx, rdx
    jb .range_no
    cmp rcx, r8
    ja .range_no
    mov eax, 1
    ret
.range_no:
    xor eax, eax
    ret

global aegis_variance_u64

section .text

; RCX=array pointer, RDX=count
; Population variance: E[x^2] - E[x]^2
aegis_variance_u64:
    test rdx, rdx
    jz .var_empty
    push rbx
    mov rbx, rdx
    mov r11, rdx
    xor r8, r8
    xor r9, r9
.var_loop:
    mov rax, [rcx]
    add r8, rax
    mul rax
    add r9, rax
    add rcx, 8
    dec r11
    jnz .var_loop

    mov rax, r9
    xor edx, edx
    div rbx
    mov r10, rax

    mov rax, r8
    xor edx, edx
    div rbx
    mul rax
    sub r10, rax
    mov rax, r10
    pop rbx
    ret
.var_empty:
    xor eax, eax
    ret

global aegis_array_sum
global aegis_array_min
global aegis_array_max
global aegis_array_average
global aegis_isqrt64
global aegis_threshold_exceeded
global aegis_risk_percent
global aegis_weighted_risk
global aegis_anomaly_check

section .text

; RCX=array pointer, RDX=count
aegis_array_sum:
    xor eax, eax
    test rdx, rdx
    jz .sum_done
.sum_loop:
    add rax, [rcx]
    add rcx, 8
    dec rdx
    jnz .sum_loop
.sum_done:
    ret

; RCX=array pointer, RDX=count
aegis_array_min:
    test rdx, rdx
    jz .min_empty
    mov rax, [rcx]
    add rcx, 8
    dec rdx
.min_loop:
    test rdx, rdx
    jz .min_done
    mov r8, [rcx]
    cmp r8, rax
    cmovb rax, r8
    add rcx, 8
    dec rdx
    jmp .min_loop
.min_empty:
    xor eax, eax
.min_done:
    ret

; RCX=array pointer, RDX=count
aegis_array_max:
    test rdx, rdx
    jz .max_empty
    mov rax, [rcx]
    add rcx, 8
    dec rdx
.max_loop:
    test rdx, rdx
    jz .max_done
    mov r8, [rcx]
    cmp r8, rax
    cmova rax, r8
    add rcx, 8
    dec rdx
    jmp .max_loop
.max_empty:
    xor eax, eax
.max_done:
    ret

; RCX=array pointer, RDX=count
aegis_array_average:
    test rdx, rdx
    jz .avg_empty
    xor eax, eax
    mov r8, rdx
.avg_loop:
    add rax, [rcx]
    add rcx, 8
    dec rdx
    jnz .avg_loop
    xor edx, edx
    div r8
    ret
.avg_empty:
    xor eax, eax
    ret

; RCX=value, integer square root
aegis_isqrt64:
    test rcx, rcx
    jz .sqrt_zero
    mov r8, rcx
    mov rax, rcx
    inc rax
    shr rax, 1
.sqrt_loop:
    mov r9, rax
    mov rax, r8
    xor edx, edx
    div r9
    add rax, r9
    shr rax, 1
    cmp rax, r9
    jae .sqrt_done
    jmp .sqrt_loop
.sqrt_done:
    mov rax, r9
    ret
.sqrt_zero:
    xor eax, eax
    ret

; RCX=value, RDX=threshold
aegis_threshold_exceeded:
    xor eax, eax
    cmp rcx, rdx
    setae al
    ret

; RCX=risk, RDX=maximum; returns 0..100
aegis_risk_percent:
    test rdx, rdx
    jz .risk_zero
    mov r8, rdx
    cmp rcx, r8
    jbe .risk_calc
    mov rcx, r8
.risk_calc:
    mov rax, rcx
    mov r9, 100
    mul r9
    div r8
    ret
.risk_zero:
    xor eax, eax
    ret

; RCX=risk1, RDX=weight1, R8=risk2, R9=weight2
aegis_weighted_risk:
    mov r10, rcx
    imul r10, rdx
    mov rax, r8
    imul rax, r9
    add r10, rax
    mov r11, rdx
    add r11, r9
    test r11, r11
    jz .weighted_zero
    mov rax, r10
    xor edx, edx
    div r11
    ret
.weighted_zero:
    xor eax, eax
    ret

; RCX=value, RDX=baseline, R8=allowed deviation
aegis_anomaly_check:
    cmp rcx, rdx
    jae .anomaly_positive
    sub rdx, rcx
    cmp rdx, r8
    seta al
    movzx eax, al
    ret
.anomaly_positive:
    sub rcx, rdx
    cmp rcx, r8
    seta al
    movzx eax, al
    ret

global aegis_tcp_flag_syn
global aegis_tcp_flag_ack
global aegis_tcp_flag_fin
global aegis_tcp_flag_rst
global aegis_tcp_flag_psh
global aegis_tcp_flag_urg
global aegis_tcp_flag_syn_ack
global aegis_tcp_flag_fin_ack
global aegis_udp_length_valid

section .text

aegis_tcp_flag_syn:
    mov eax, ecx
    and eax, 0x12
    cmp eax, 0x02
    sete al
    movzx eax, al
    ret

aegis_tcp_flag_ack:
    mov eax, ecx
    and eax, 0x10
    setnz al
    movzx eax, al
    ret

aegis_tcp_flag_fin:
    mov eax, ecx
    and eax, 0x01
    setnz al
    movzx eax, al
    ret

aegis_tcp_flag_rst:
    mov eax, ecx
    and eax, 0x04
    setnz al
    movzx eax, al
    ret

aegis_tcp_flag_psh:
    mov eax, ecx
    and eax, 0x08
    setnz al
    movzx eax, al
    ret

aegis_tcp_flag_urg:
    mov eax, ecx
    and eax, 0x20
    setnz al
    movzx eax, al
    ret

aegis_tcp_flag_syn_ack:
    mov eax, ecx
    and eax, 0x12
    cmp eax, 0x12
    sete al
    movzx eax, al
    ret

aegis_tcp_flag_fin_ack:
    mov eax, ecx
    and eax, 0x11
    cmp eax, 0x11
    sete al
    movzx eax, al
    ret

aegis_udp_length_valid:
    xor eax, eax
    cmp rcx, 8
    jb .udp_invalid
    cmp rcx, 65507
    ja .udp_invalid
    mov eax, 1
    ret
.udp_invalid:
    ret
; ============================================================
; AEGIS HALF ADDER
; RCX = A (0/1), RDX = B (0/1)
; EAX bit 0 = SUM, bit 1 = CARRY
; ============================================================

global aegis_half_adder
global aegis_full_adder

aegis_half_adder:
    cmp rcx, 1
    ja .half_invalid
    cmp rdx, 1
    ja .half_invalid

    mov eax, ecx
    xor eax, edx
    mov r10d, ecx
    and r10d, edx
    shl r10d, 1
    or eax, r10d
    ret

.half_invalid:
    mov eax, 0FFFFFFFFh
    ret
; ============================================================
; AEGIS FULL ADDER
; RCX = A, RDX = B, R8 = CARRY-IN (0/1)
; EAX bit 0 = SUM, bit 1 = CARRY-OUT
; ============================================================

aegis_full_adder:
    cmp rcx, 1
    ja .full_invalid
    cmp rdx, 1
    ja .full_invalid
    cmp r8, 1
    ja .full_invalid

    add ecx, edx
    add ecx, r8d
    mov eax, ecx
    and eax, 1
    shr ecx, 1
    and ecx, 1
    shl ecx, 1
    or eax, ecx
    ret

.full_invalid:
    mov eax, 0FFFFFFFFh
    ret
