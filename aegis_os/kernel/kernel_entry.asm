BITS 16
; AEGIS_KERNEL_DIAG_TUV
ORG 0x8000

stage2_start:
    cli
    cld

    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00

    ; AEGIS_KERNEL_DIAG_RLIS
    mov ax, 0xB800
    mov es, ax
    mov word [es:3840], 0x0F52
    xor ax, ax
    mov es, ax

    in al, 0x92
    or al, 00000010b
    out 0x92, al

    xor ax, ax
    mov es, ax
    mov di, 0x1000
    mov cx, 0x1800
    rep stosw

    mov dword [0x1000], 0x2003
    mov dword [0x2000], 0x3003

    mov di, 0x3000
    mov eax, 0x83
    mov cx, 512

.setup_pages:
    mov dword [es:di], eax
    mov dword [es:di+4], 0
    add eax, 0x200000
    add di, 8
    loop .setup_pages

    lgdt [gdt_descriptor]

    mov eax, cr4
    or eax, 1 << 5
    mov cr4, eax

    mov eax, 0x1000
    mov cr3, eax

    mov ecx, 0xC0000080
    rdmsr
    or eax, 1 << 8
    wrmsr

    mov eax, cr0
    or eax, 0x80000001
    mov cr0, eax

    jmp 0x08:long_mode_start

align 8

gdt_start:
    dq 0
    dq 0x00AF9A000000FFFF
    dq 0x00CF92000000FFFF
gdt_end:

gdt_descriptor:
    dw gdt_end - gdt_start - 1
    dd gdt_start

BITS 64

long_mode_start:
    cld
    mov rax, 0xB8000
    mov word [rax+3842], 0x0F4C

    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov ss, ax

    mov rsp, 0x90000
    mov rdi, 0xB8000

    call init_interrupts
    mov rax, 0xB8000
    mov word [rax+3844], 0x0F49
    call scheduler_init
    call aegis_service_boot_init_v38
    call aegis_task_ipc_init_v47
    call aegis_ai_runtime_bootstrap_v22
    call aegis_v100_service_integrate
    call aegis_v100_startup_audit
    call aegis_ai_runtime_heap_bind_v36
    call aegis_service_manager_boot_v41
    call aegis_ai_runtime_heap_bind_v25
    call aegis_threat_kernel_init
    mov rax, 0xB8000
    mov word [rax+3846], 0x0F53

    mov word [0xB8F08], 0x0F54
    mov rsi, kernel_message
    call print_string
    mov word [0xB8F0A], 0x0F55

    mov rsi, welcome_message
    call print_string
    mov word [0xB8F0C], 0x0F56

    lea r8, [rel command_buffer]
    lea rdx, [rel scancode_table]

    mov word [0xB8F0E], 0x0F57

main_loop:
    mov rsi, prompt
    call print_string

    xor ecx, ecx

keyboard_loop:
    cli
    mov bl, [rel keyboard_tail]
    cmp bl, [rel keyboard_head]
    je .keyboard_empty

    movzx ebx, bl
    lea rsi, [rel keyboard_buffer]
    mov al, [rsi+rbx]

    inc bl
    and bl, 63
    mov [rel keyboard_tail], bl

    sti
    jmp keyboard_process_scancode

.keyboard_empty:
    sti
    hlt
    jmp keyboard_loop

keyboard_process_scancode:
    cmp al, 0x80
    jae keyboard_loop

    cmp al, 0x1C
    je enter_key

    cmp al, 0x0E
    je backspace_key

    movzx ebx, al
    mov al, [rdx+rbx]

    test al, al
    jz keyboard_loop

    cmp rcx, 63
    jae keyboard_loop

    mov [r8+rcx], al
    inc rcx
    call put_char

    jmp keyboard_loop

backspace_key:
    test rcx, rcx
    jz keyboard_loop

    dec rcx
    sub rdi, 2
    mov word [rdi], 0x0F20

    jmp keyboard_loop

enter_key:
    mov byte [r8+rcx], 0

    mov al, 13
    call put_char

    call process_command

    jmp main_loop

process_command:
    push rdi

    lea rsi, [rel command_buffer]
    lea rdi, [rel cmd_help]
    mov ecx, 5
    repe cmpsb

    pop rdi
    je show_help

    push rdi

    lea rsi, [rel command_buffer]
    lea rdi, [rel cmd_info]
    mov ecx, 5
    repe cmpsb

    pop rdi
    je show_info

    push rdi

    lea rsi, [rel command_buffer]
    lea rdi, [rel cmd_clear]
    mov ecx, 6
    repe cmpsb

    pop rdi
    je clear_screen

    push rdi
    lea rsi, [rel command_buffer]
    lea rdi, [rel cmd_version]
    mov ecx, 8
    repe cmpsb
    pop rdi
    je show_version

    push rdi
    lea rsi, [rel command_buffer]
    lea rdi, [rel cmd_cpu]
    mov ecx, 4
    repe cmpsb
    pop rdi
    je show_cpu

    push rdi
    lea rsi, [rel command_buffer]
    lea rdi, [rel cmd_mem]
    mov ecx, 4
    repe cmpsb
    pop rdi
    je show_mem

    mov rsi, unknown_message
    call print_string
    ret

show_help:
    mov rsi, help_message
    call print_string
    ret

show_info:
    mov rsi, info_message
    call print_string
    ret

show_version:
    mov rsi, version_message
    call print_string
    ret

show_cpu:
    mov rsi, cpu_label
    call print_string

    ; CPUID leaf 0: vendor and maximum basic leaf
    xor eax, eax
    cpuid
    mov [rel cpu_vendor], ebx
    mov [rel cpu_vendor+4], edx
    mov [rel cpu_vendor+8], ecx
    mov [rel cpu_max_leaf], eax

    mov rsi, cpu_vendor
    call print_string

    mov al, 13
    call put_char

    ; CPUID leaf 1: processor feature flags
    mov eax, 1
    cpuid

    mov rsi, cpu_feature_label
    call print_string

    ; Display a compact feature indicator from EDX bit 26 (SSE2)
    test edx, 1 << 26
    jz .no_sse2
    mov rsi, sse2_yes
    call print_string
    jmp .feature_done
.no_sse2:
    mov rsi, sse2_no
    call print_string
.feature_done:
    mov al, 13
    call put_char
    ret
show_mem:
    mov rsi, mem_label
    call print_string

    ; CMOS 0x34: extended memory low byte
    mov al, 0x34
    out 0x70, al
    in al, 0x71
    movzx ebx, al

    ; CMOS 0x35: extended memory high byte
    mov al, 0x35
    out 0x70, al
    in al, 0x71
    movzx eax, al
    shl eax, 8
    or ebx, eax

    ; 64 KB bloklarini MB'ye cevir.
    ; CMOS degeri 16 MB uzerindeki bellegi belirtir.
    mov eax, ebx
    shr eax, 4
    add eax, 16
    mov r8d, eax

    ; Sayiyi onluk tabanda yazdir.
    xor r9d, r9d

mem_convert_loop:
    xor edx, edx
    mov eax, r8d
    mov ebx, 10
    div ebx
    mov r8d, eax
    push rdx
    inc r9d
    test r8d, r8d
    jnz mem_convert_loop

mem_print_loop:
    pop rax
    add al, '0'
    call put_char
    dec r9d
    jnz mem_print_loop

    mov al, ' '
    call put_char
    mov al, 'M'
    call put_char
    mov al, 'B'
    call put_char
    mov al, 13
    call put_char
    ret
clear_screen:
    mov rdi, 0xB8000
    mov ax, 0x0F20
    mov ecx, 2000
    rep stosw
    mov rdi, 0xB8000
    ret

print_string:
    lodsb
    test al, al
    jz print_done
    call put_char
    jmp print_string

print_done:
    ret

put_char:
    cmp al, 13
    je new_line

    mov ah, 0x0F
    mov word [rdi], ax
    add rdi, 2
    ret

new_line:
    push rdx
    mov rax, rdi
    sub rax, 0xB8000
    xor edx, edx
    mov ebx, 160
    div rbx
    inc rax
    imul rax, 160
    add rax, 0xB8000
    mov rdi, rax
    pop rdx
    ret

init_interrupts:
    ; Initialize queue
    mov byte [rel keyboard_head], 0
    mov byte [rel keyboard_tail], 0

    ; Fill all 256 IDT entries with default handler
    lea rax, [rel default_interrupt_handler]
    lea rdi, [rel idt]
    mov ecx, 256

.idt_fill:
    mov rbx, rax
    mov [rdi], bx
    mov word [rdi+2], 0x08
    mov byte [rdi+4], 0
    mov byte [rdi+5], 0x8E
    shr rbx, 16
    mov [rdi+6], bx
    shr rbx, 16
    mov [rdi+8], ebx
    mov dword [rdi+12], 0
    add rdi, 16
    loop .idt_fill

    ; Install CPU exception handlers for vectors 0-31
    lea rax, [rel cpu_exception_handler]
    lea rdi, [rel idt]
    mov ecx, 32
.exception_fill:
    mov rbx, rax
    mov [rdi], bx
    mov word [rdi+2], 0x08
    mov byte [rdi+4], 0
    mov byte [rdi+5], 0x8E
    shr rbx, 16
    mov [rdi+6], bx
    shr rbx, 16
    mov [rdi+8], ebx
    mov dword [rdi+12], 0
    add rdi, 16
    loop .exception_fill

    ; Install PIT IRQ0 at vector 0x20
    lea rax, [rel pit_irq0_context_handler]
    lea rdi, [rel idt + 0x20*16]
    mov rbx, rax
    mov [rdi], bx
    mov word [rdi+2], 0x08
    mov byte [rdi+4], 0
    mov byte [rdi+5], 0x8E
    shr rbx, 16
    mov [rdi+6], bx
    shr rbx, 16
    mov [rdi+8], ebx
    mov dword [rdi+12], 0
    ; Install keyboard IRQ1 at vector 0x21
    lea rax, [rel keyboard_irq_handler]
    lea rdi, [rel idt + 0x21*16]
    mov rbx, rax
    mov [rdi], bx
    mov word [rdi+2], 0x08
    mov byte [rdi+4], 0
    mov byte [rdi+5], 0x8E
    shr rbx, 16
    mov [rdi+6], bx
    shr rbx, 16
    mov [rdi+8], ebx
    mov dword [rdi+12], 0

    ; Load IDT
    lidt [rel idt_descriptor]

    ; Remap master and slave PIC
    mov al, 0x11
    out 0x20, al
    out 0xA0, al

    mov al, 0x20
    out 0x21, al
    mov al, 0x28
    out 0xA1, al

    mov al, 0x04
    out 0x21, al
    mov al, 0x02
    out 0xA1, al

    mov al, 0x01
    out 0x21, al
    out 0xA1, al

    ; Enable IRQ0 (PIT) and IRQ1 (keyboard)
    mov al, 0xFC
    out 0x21, al
    mov al, 0xFF
    out 0xA1, al

    ; Configure PIT channel 0 at approximately 100 Hz
    mov al, 0x36
    out 0x43, al

    mov ax, 11932
    out 0x40, al
    mov al, ah
    out 0x40, al

    sti
    ret

default_interrupt_handler:
    cli
.default_halt:
    hlt
    jmp .default_halt

cpu_exception_handler:
    cli
    cld
    mov rdi, 0xB8000
    lea rsi, [rel exception_message]

aegis_exception_print_loop:
    lodsb
    test al, al
    jz aegis_exception_halt_loop
    mov ah, 0x4F
    mov [rdi], ax
    add rdi, 2
    jmp aegis_exception_print_loop

aegis_exception_halt_loop:
    hlt
    jmp aegis_exception_halt_loop
; ==========================================
; AEGIS ROUND-ROBIN TASK SCHEDULER
; ==========================================


; ==========================================
; AEGIS TASK MANAGEMENT
; TCB: 32 bytes | Context: 160 bytes
; ==========================================

; Input: RDI = task entry address
; Output: AL = task index, FFh = failure
task_create:
    push r12
    push r13

    mov r12, rdi
    movzx r13d, byte [rel scheduler_task_count]

    cmp r13d, 4
    jae task_create_failed_v32

    ; Prepare a complete first interrupt frame.
    mov edi, r13d
    mov rsi, r12
    call task_frame_prepare

    test rax, rax
    jz task_create_failed_v32

    inc byte [rel scheduler_task_count]
    mov eax, r13d

    pop r13
    pop r12
    ret

task_create_failed_v32:
    mov eax, 0xFF
    pop r13
    pop r12
    ret

task_return_halt:
    call task_terminate_current
    sti
aegis_task_return_wait:
    hlt
    jmp aegis_task_return_wait

; Save general-purpose registers, stack, return RIP and flags.
task_context_save:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push rbp
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    pushfq

    movzx eax, byte [rel scheduler_active_task]
    imul eax, eax, 160
    lea rsi, [rel task_contexts]
    add rsi, rax

    mov rdx, [rsp+120]
    mov [rsi], rdx
    mov rdx, [rsp+112]
    mov [rsi+8], rdx
    mov rdx, [rsp+104]
    mov [rsi+16], rdx
    mov rdx, [rsp+96]
    mov [rsi+24], rdx
    mov rdx, [rsp+88]
    mov [rsi+32], rdx
    mov rdx, [rsp+80]
    mov [rsi+40], rdx
    mov rdx, [rsp+72]
    mov [rsi+48], rdx
    mov rdx, [rsp+64]
    mov [rsi+56], rdx
    mov rdx, [rsp+56]
    mov [rsi+64], rdx
    mov rdx, [rsp+48]
    mov [rsi+72], rdx
    mov rdx, [rsp+40]
    mov [rsi+80], rdx
    mov rdx, [rsp+32]
    mov [rsi+88], rdx
    mov rdx, [rsp+24]
    mov [rsi+96], rdx
    mov rdx, [rsp+16]
    mov [rsi+104], rdx
    mov rdx, [rsp+8]
    mov [rsi+112], rdx

    lea rdx, [rsp+136]
    mov [rsi+120], rdx
    mov rdx, [rsp+128]
    mov [rsi+128], rdx
    mov rdx, [rsp]
    mov [rsi+136], rdx

    popfq
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rbp
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret

; Restore selected task context through IRETQ.
task_context_restore:
    movzx eax, byte [rel scheduler_active_task]
    imul eax, eax, 160
    lea rdi, [rel task_contexts]
    add rdi, rax

    mov rsp, [rdi+120]
    sub rsp, 24

    mov rdx, [rdi+128]
    mov [rsp], rdx
    mov word [rsp+8], 0x08
    mov rdx, [rdi+136]
    mov [rsp+16], rdx

    mov rax, [rdi]
    mov rbx, [rdi+8]
    mov rcx, [rdi+16]
    mov rdx, [rdi+24]
    mov rsi, [rdi+32]
    mov rbp, [rdi+48]
    mov r8, [rdi+56]
    mov r9, [rdi+64]
    mov r10, [rdi+72]
    mov r11, [rdi+80]
    mov r12, [rdi+88]
    mov r13, [rdi+96]
    mov r14, [rdi+104]
    mov r15, [rdi+112]
    mov rdi, [rdi+40]
    iretq

; ==========================================
; AEGIS TASK STATE MANAGEMENT
; 0 = UNUSED
; 1 = READY
; 2 = RUNNING
; 3 = BLOCKED
; 4 = TERMINATED
; ==========================================

; Input: EDI = task index, ESI = new state
; Output: AL = 1 success, AL = 0 failure
task_set_state:
    cmp edi, 4
    jae aegis_task_state_invalid

    cmp esi, 1
    jb aegis_task_state_invalid
    cmp esi, 4
    ja aegis_task_state_invalid

    mov eax, edi
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax

    mov [rdx], rsi
    mov al, 1
    ret

aegis_task_state_invalid:
    xor eax, eax
    ret

; Block currently running task.
task_block_current:
    movzx eax, byte [rel scheduler_active_task]
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax

    mov qword [rdx], 3
    mov byte [rel scheduler_switch_pending], 1
    mov al, 1
    ret

; Input: EDI = task index
; Only BLOCKED tasks can become READY.
task_unblock:
    cmp edi, 4
    jae aegis_task_unblock_invalid

    mov eax, edi
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax

    cmp qword [rdx], 3
    jne aegis_task_unblock_invalid

    mov qword [rdx], 1
    mov al, 1
    ret

aegis_task_unblock_invalid:
    xor eax, eax
    ret

; Terminate currently active task.
; Scheduler will select another READY task.
task_terminate_current:
    movzx eax, byte [rel scheduler_active_task]
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax

    mov qword [rdx], 4
    mov byte [rel scheduler_switch_pending], 1
    mov al, 1
    ret

; ==========================================
; AEGIS TASK STACK AND SCHEDULER VALIDATION
; ==========================================

; Input: EDI = task index
; Output: EAX = 1 valid, 0 invalid
aegis_task_stack_check:
    cmp edi, 4
    jae aegis_stack_check_invalid

    mov eax, edi
    shl eax, 12
    lea rdx, [rel task_stacks]
    add rdx, rax

    lea rcx, [rdx + 4096]

    mov r8, rax
    mov r9, rcx

    shl edi, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rdi

    mov rax, [rdx + 8]

    cmp rax, r8
    jb aegis_stack_check_invalid
    cmp rax, r9
    jae aegis_stack_check_invalid

    mov eax, 1
    ret

aegis_stack_check_invalid:
    xor eax, eax
    ret

; Output: EAX = active task index
aegis_scheduler_get_active:
    movzx eax, byte [rel scheduler_active_task]
    cmp eax, 4
    jae aegis_scheduler_active_invalid
    ret

aegis_scheduler_active_invalid:
    xor eax, eax
    ret

; Output: EAX = total task count
aegis_scheduler_get_count:
    movzx eax, byte [rel scheduler_task_count]
    cmp eax, 4
    jbe aegis_scheduler_count_valid
    mov eax, 4

aegis_scheduler_count_valid:
    ret

; Input: EDI = task index
; Output: EAX = state, or 0xFFFFFFFF if invalid
aegis_task_get_state:
    cmp edi, 4
    jae aegis_task_state_query_invalid

    mov eax, edi
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax

    mov eax, [rdx]
    ret

aegis_task_state_query_invalid:
    mov eax, 0FFFFFFFFh
    ret

; ==========================================
; AEGIS TASK FRAME PREPARATION
; Frame: 15 GPR + RIP + CS + RFLAGS
; Input: RDI = task index, RSI = entry address
; Output: RAX = prepared RSP, or 0 on failure
; ==========================================

task_frame_prepare:
    cmp edi, 4
    jae task_frame_prepare_invalid

    mov r11d, edi
    mov r10, rsi

    lea r8, [rel task_stacks]
    mov eax, edi
    shl rax, 12
    add r8, rax
    add r8, 4096
    sub r8, 152
    mov r9, r8

    xor eax, eax
    mov rdi, r9
    mov ecx, 19
    rep stosq

    mov [r9 + 120], r10
    mov qword [r9 + 128], 08h
    mov qword [r9 + 136], 202h
    lea rax, [rel task_return_halt]
    mov [r9 + 144], rax

    mov eax, r11d
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax
    mov [rdx + 8], r9
    mov [rdx + 16], r10

    mov rax, r9
    ret

task_frame_prepare_invalid:
    xor eax, eax
    ret

; ==========================================
; SAVE CURRENT INTERRUPT FRAME
; Input: RSP points to 15 saved GPRs followed
; by hardware RIP, CS and RFLAGS.
; ==========================================

task_frame_save_current:
    movzx eax, byte [rel scheduler_active_task]
    cmp eax, 4
    jae task_frame_save_invalid

    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax

    mov [rdx + 8], rsp
    mov rax, [rsp + 120]
    mov [rdx + 16], rax

    mov eax, 1
    ret

task_frame_save_invalid:
    xor eax, eax
    ret

; ==========================================
; ROUND ROBIN READY TASK SEARCH
; Output: EAX = task index, FFFFFFFFh if none
; Does not change task states or active index.
; ==========================================

task_find_next_ready:
    movzx r8d, byte [rel scheduler_task_count]
    cmp r8d, 1
    jb task_find_ready_none
    cmp r8d, 4
    ja task_find_ready_none

    movzx r9d, byte [rel scheduler_active_task]
    cmp r9d, r8d
    jae task_find_ready_none

    lea eax, [r9d + 1]
    xor edx, edx
    div r8d
    mov r10d, edx
    xor r11d, r11d

task_find_ready_loop:
    mov ecx, r10d
    shl ecx, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rcx], 1
    jne task_find_ready_skip

    ; Validate READY task stack before selecting it.
    mov edi, r10d
    call task_validate_dispatch
    test eax, eax
    jnz task_find_ready_found

    ; Invalid task context: quarantine the TCB.
    mov ecx, r10d
    shl ecx, 5
    lea rdx, [rel scheduler_tasks]
    mov qword [rdx + rcx], 4

task_find_ready_skip:
    inc r10d
    cmp r10d, r8d
    jb task_find_ready_no_wrap
    xor r10d, r10d

task_find_ready_no_wrap:
    inc r11d
    cmp r11d, r8d
    jb task_find_ready_loop

task_find_ready_none:
    mov eax, 0FFFFFFFFh
    ret

task_find_ready_found:
    mov eax, r10d
    ret

; ==========================================
; AEGIS PREEMPTIVE CONTEXT SWITCH PROTOTYPE
; Experimental handler - not connected to IDT
; ==========================================

pit_irq0_context_handler:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push rbp
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15

    inc qword [rel system_ticks]
    call scheduler_tick

    ; Acknowledge master PIC
    mov al, 20h
    out 20h, al

    cmp byte [rel scheduler_switch_pending], 1
    jne pit_context_restore_current

    mov byte [rel scheduler_switch_pending], 0

    ; Save current interrupt stack
    movzx eax, byte [rel scheduler_active_task]
    cmp eax, 4
    jae pit_context_restore_current

    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax

    mov [rdx + 8], rsp
    mov rax, [rsp + 120]
    mov [rdx + 16], rax

    ; RUNNING -> READY
    cmp qword [rdx], 2
    jne pit_context_find_next
    mov qword [rdx], 1

pit_context_find_next:
    call task_find_next_ready
    cmp eax, 0FFFFFFFFh
    jne pit_context_select_next

    ; No alternative task: keep the current task RUNNING
    movzx eax, byte [rel scheduler_active_task]
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax
    cmp qword [rdx], 1
    jne pit_context_restore_current
    mov qword [rdx], 2
    jmp pit_context_restore_current

pit_context_select_next:
    ; Select next READY task
    mov [rel scheduler_active_task], al

    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax

    mov qword [rdx], 2
    mov rsp, [rdx + 8]

pit_context_restore_current:
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rbp
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    pop rbx
    pop rax
    iretq

; ==========================================
; AEGIS DISPATCH VALIDATION
; Input EDI = task index
; EAX = 1 valid, 0 invalid
; ==========================================

task_validate_dispatch:
    cmp edi, 4
    jae task_dispatch_invalid

    mov eax, edi
    mov ecx, 32
    mul ecx
    lea rdx, [rel scheduler_tasks]
    add rdx, rax

    ; Must be READY
    cmp qword [rdx], 1
    jne task_dispatch_invalid

    ; Stack lower boundary
    mov eax, edi
    shl rax, 12
    lea r8, [rel task_stacks]
    add r8, rax

    ; Saved RSP must fit a complete 144-byte frame
    mov r9, [rdx + 8]
    cmp r9, r8
    jb task_dispatch_invalid

    lea r8, [r8 + 4096 - 144]
    cmp r9, r8
    ja task_dispatch_invalid

    mov eax, 1
    ret

task_dispatch_invalid:
    xor eax, eax
    ret

; ==========================================
; COMMIT A VALID DISPATCH
; Input EDI = task index
; EAX = 1 success, 0 failure
; ==========================================

task_commit_dispatch:
    push rdi
    call task_validate_dispatch
    pop rdi

    test eax, eax
    jz task_commit_invalid

    mov eax, edi
    mov [rel scheduler_active_task], al

    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax

    mov qword [rdx], 2
    mov eax, 1
    ret

task_commit_invalid:
    xor eax, eax
    ret

; ==========================================
; COUNT VALID READY TASKS
; EAX = number of READY tasks with valid stacks
; ==========================================

task_count_valid_ready:
    xor r10d, r10d
    xor r11d, r11d

    movzx ecx, byte [rel scheduler_task_count]
    cmp ecx, 4
    ja task_count_ready_done

    test ecx, ecx
    jz task_count_ready_done

task_count_ready_loop:
    mov edi, r11d
    call task_validate_dispatch
    test eax, eax
    jz task_count_ready_next

    inc r10d

task_count_ready_next:
    inc r11d
    cmp r11d, ecx
    jb task_count_ready_loop

task_count_ready_done:
    mov eax, r10d
    ret

; ==========================================
; AEGIS SCHEDULER TABLE VALIDATION
; EAX = 1 valid, 0 invalid
; ==========================================

scheduler_validate_table:
    push rbx
    push r12
    push r13

    movzx r12d, byte [rel scheduler_task_count]
    cmp r12d, 1
    jb scheduler_table_invalid
    cmp r12d, 4
    ja scheduler_table_invalid

    movzx r13d, byte [rel scheduler_active_task]
    cmp r13d, r12d
    jae scheduler_table_invalid

    xor ebx, ebx

scheduler_table_loop:
    mov eax, ebx
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax

    mov rax, [rdx]
    cmp rax, 4
    ja scheduler_table_invalid

    inc ebx
    cmp ebx, r12d
    jb scheduler_table_loop

    mov eax, 1
    jmp scheduler_table_exit

scheduler_table_invalid:
    xor eax, eax

scheduler_table_exit:
    pop r13
    pop r12
    pop rbx
    ret

; ==========================================
; SAFE READY TASK COUNTER
; EAX = number of READY tasks with valid stacks
; ==========================================

task_count_valid_ready_safe:
    push r12
    push r13
    push r14

    movzx r12d, byte [rel scheduler_task_count]
    cmp r12d, 4
    ja task_ready_count_zero

    xor r13d, r13d
    xor r14d, r14d

task_ready_count_loop:
    cmp r13d, r12d
    jae task_ready_count_done

    mov edi, r13d
    call task_validate_dispatch
    test eax, eax
    jz task_ready_count_next

    inc r14d

task_ready_count_next:
    inc r13d
    jmp task_ready_count_loop

task_ready_count_done:
    mov eax, r14d
    jmp task_ready_count_exit

task_ready_count_zero:
    xor eax, eax

task_ready_count_exit:
    pop r14
    pop r13
    pop r12
    ret

; ==========================================
; CENTRALIZED SCHEDULER DISPATCH
; EAX = selected task index, FFFFFFFFh on failure
; ==========================================

scheduler_dispatch_next:
    push r12

    call scheduler_validate_table
    test eax, eax
    jz scheduler_dispatch_failed

    call task_find_next_ready
    cmp eax, 0FFFFFFFFh
    je scheduler_dispatch_failed

    mov r12d, eax
    mov edi, eax
    call task_commit_dispatch
    test eax, eax
    jz scheduler_dispatch_failed

    mov eax, r12d
    pop r12
    ret

scheduler_dispatch_failed:
    mov eax, 0FFFFFFFFh
    pop r12
    ret

; ==========================================
; AEGIS TWO-TASK TEST MODULE
; ==========================================

; Test task A: increments its own counter.
aegis_test_task_alpha:
    inc qword [rel aegis_test_counter_alpha]
    pause
    jmp aegis_test_task_alpha

; Test task B: increments its own counter.
aegis_test_task_beta:
    inc qword [rel aegis_test_counter_beta]
    pause
    jmp aegis_test_task_beta

; Create both tasks.
; Output: EAX=1 success, EAX=0 failure.
; This routine is not called automatically.
aegis_test_launch_pair:
    push rbx

    cmp byte [rel aegis_test_pair_created], 1
    je aegis_test_launch_already

    lea rdi, [rel aegis_test_task_alpha]
    call task_create
    cmp al, 0FFh
    je aegis_test_launch_failed

    mov bl, al

    lea rdi, [rel aegis_test_task_beta]
    call task_create
    cmp al, 0FFh
    je aegis_test_launch_failed

    mov byte [rel aegis_test_pair_created], 1
    mov eax, 1
    pop rbx
    ret

aegis_test_launch_already:
    mov eax, 1
    pop rbx
    ret

aegis_test_launch_failed:
    xor eax, eax
    pop rbx
    ret

; Output: RAX = task A counter
;         RDX = task B counter
aegis_test_read_counters:
    mov rax, [rel aegis_test_counter_alpha]
    mov rdx, [rel aegis_test_counter_beta]
    ret

align 8
aegis_test_counter_alpha: dq 0
aegis_test_counter_beta:  dq 0
aegis_test_pair_created:  db 0


; ============================================================
; AEGIS TASK PAIR VALIDATION AND RUNTIME STATUS
; ============================================================

task_pair_validate_ready:
    push rbx
    call scheduler_validate_table
    test eax, eax
    jz task_pair_validate_fail

    movzx ebx, byte [rel scheduler_task_count]
    cmp ebx, 3
    jb task_pair_validate_fail

    mov edi, 1
    call task_validate_dispatch
    test eax, eax
    jz task_pair_validate_fail

    mov edi, 2
    call task_validate_dispatch
    test eax, eax
    jz task_pair_validate_fail

    mov eax, 1
    pop rbx
    ret

task_pair_validate_fail:
    xor eax, eax
    pop rbx
    ret


; EAX = first UNUSED task slot, or FFFFFFFFh
task_slot_find_free:
    xor ecx, ecx
task_slot_find_free_loop:
    cmp ecx, 4
    jae task_slot_find_free_none

    mov edx, ecx
    shl edx, 5
    lea r8, [rel scheduler_tasks]
    cmp qword [r8 + rdx], 0
    je task_slot_find_free_found

    inc ecx
    jmp task_slot_find_free_loop

task_slot_find_free_found:
    mov eax, ecx
    ret

task_slot_find_free_none:
    mov eax, 0FFFFFFFFh
    ret


; Runtime snapshot:
; EAX = task count, EBX = active task, ECX = switch pending
task_runtime_snapshot:
    movzx eax, byte [rel scheduler_task_count]
    movzx ebx, byte [rel scheduler_active_task]
    movzx ecx, byte [rel scheduler_switch_pending]
    ret


; ============================================================
; AEGIS SCHEDULER QUERY HELPERS
; ============================================================

; Input: EDI = state (0..4)
; Output: EAX = number of tasks in that state
task_count_by_state:
    cmp edi, 4
    ja task_count_by_state_invalid

    xor r8d, r8d
    xor r9d, r9d
    lea r10, [rel scheduler_tasks]

task_count_by_state_loop:
    cmp r8d, 4
    jae task_count_by_state_done

    mov eax, r8d
    shl eax, 5
    cmp qword [r10 + rax], rdi
    jne task_count_by_state_next

    inc r9d

task_count_by_state_next:
    inc r8d
    jmp task_count_by_state_loop

task_count_by_state_done:
    mov eax, r9d
    ret

task_count_by_state_invalid:
    mov eax, 0FFFFFFFFh
    ret


; Input: EDI = task index
; Output: EAX = state, FFFFFFFFh if invalid
task_status_query:
    cmp edi, 4
    jae task_status_query_invalid

    mov eax, edi
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    mov eax, [rdx + rax]
    ret

task_status_query_invalid:
    mov eax, 0FFFFFFFFh
    ret


; Output: EAX = next READY task index,
;         FFFFFFFFh if no dispatch candidate exists.
; Does not change task states or active task.
scheduler_can_dispatch:
    call task_find_next_ready
    ret


; ============================================================
; AEGIS TASK PRIORITY SYSTEM
; Priority: 0 = lowest, 255 = highest
; ============================================================

task_priorities:
    db 1, 1, 1, 1


; Input: EDI = task index, ESI = priority (0..255)
; Output: EAX = 1 success, 0 failure
task_priority_set:
    cmp edi, 4
    jae task_priority_set_fail

    cmp esi, 255
    ja task_priority_set_fail

    mov eax, edi
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rax], 0
    je task_priority_set_fail

    lea rdx, [rel task_priorities]
    mov [rdx + rdi], sil

    mov eax, 1
    ret

task_priority_set_fail:
    xor eax, eax
    ret


; Input: EDI = task index
; Output: EAX = priority, FFFFFFFFh if invalid
task_priority_get:
    cmp edi, 4
    jae task_priority_get_fail

    mov eax, edi
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rax], 0
    je task_priority_get_fail

    lea rdx, [rel task_priorities]
    movzx eax, byte [rdx + rdi]
    ret

task_priority_get_fail:
    mov eax, 0FFFFFFFFh
    ret


; Output: EAX = highest-priority READY task index
;         FFFFFFFFh = no READY task
; Does not modify task states or active task.
scheduler_find_highest_priority_ready:
    movzx r8d, byte [rel scheduler_task_count]
    cmp r8d, 1
    jb scheduler_priority_none
    cmp r8d, 4
    ja scheduler_priority_none

    xor r9d, r9d
    mov r10d, 0FFFFFFFFh
    xor r11d, r11d

scheduler_priority_loop:
    cmp r9d, r8d
    jae scheduler_priority_done

    mov eax, r9d
    shl eax, 5
    lea rdx, [rel scheduler_tasks]

    cmp qword [rdx + rax], 1
    jne scheduler_priority_next

    lea rdx, [rel task_priorities]
    movzx ecx, byte [rdx + r9]

    cmp r10d, 0FFFFFFFFh
    je scheduler_priority_select

    cmp ecx, r11d
    jbe scheduler_priority_next

scheduler_priority_select:
    mov r10d, r9d
    mov r11d, ecx

scheduler_priority_next:
    inc r9d
    jmp scheduler_priority_loop

scheduler_priority_done:
    mov eax, r10d
    ret

scheduler_priority_none:
    mov eax, 0FFFFFFFFh
    ret


; ============================================================
; AEGIS TIME SLICE, FAIR PRIORITY AND SCHEDULER STATISTICS
; ============================================================

scheduler_task_timeslices:
    dq 10, 10, 10, 10

scheduler_task_runtime_ticks:
    dq 0, 0, 0, 0

scheduler_task_dispatch_counts:
    dq 0, 0, 0, 0


; Input: EDI = task index, ESI = time slice (1..1000)
; Output: EAX = 1 success, 0 failure
task_timeslice_set:
    cmp edi, 4
    jae task_timeslice_set_fail

    test esi, esi
    jz task_timeslice_set_fail

    cmp esi, 1000
    ja task_timeslice_set_fail

    mov eax, edi
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rax], 0
    je task_timeslice_set_fail

    lea rdx, [rel scheduler_task_timeslices]
    mov [rdx + rdi*8], rsi

    mov eax, 1
    ret

task_timeslice_set_fail:
    xor eax, eax
    ret


; Input: EDI = task index
; Output: EAX = time slice, FFFFFFFFh if invalid
task_timeslice_get:
    cmp edi, 4
    jae task_timeslice_get_fail

    mov eax, edi
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rax], 0
    je task_timeslice_get_fail

    lea rdx, [rel scheduler_task_timeslices]
    mov eax, [rdx + rdi*8]
    ret

task_timeslice_get_fail:
    mov eax, 0FFFFFFFFh
    ret


; Select highest-priority READY task.
; Equal priorities are resolved in round-robin order,
; starting after the currently active task.
; Output: EAX = task index, FFFFFFFFh = none.
scheduler_priority_fair_select:
    push r12

    movzx r8d, byte [rel scheduler_task_count]
    cmp r8d, 1
    jb scheduler_fair_none
    cmp r8d, 4
    ja scheduler_fair_none

    movzx eax, byte [rel scheduler_active_task]
    cmp eax, r8d
    jae scheduler_fair_none

    xor r9d, r9d
    mov r10d, 0FFFFFFFFh
    mov r12d, 0FFFFFFFFh

scheduler_fair_loop:
    inc r9d
    cmp r9d, r8d
    ja scheduler_fair_done

    movzx eax, byte [rel scheduler_active_task]
    add eax, r9d
    xor edx, edx
    div r8d

    mov ecx, edx
    shl ecx, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rcx], 1
    jne scheduler_fair_loop

    lea rdx, [rel task_priorities]
    movzx ecx, byte [rdx + rax*0]
    ; Candidate index is recalculated after the division.
    movzx eax, byte [rel scheduler_active_task]
    add eax, r9d
    xor edx, edx
    div r8d
    mov ecx, edx

    lea rdx, [rel task_priorities]
    movzx ecx, byte [rdx + rcx]

    cmp r12d, 0FFFFFFFFh
    je scheduler_fair_choose

    cmp ecx, r12d
    jbe scheduler_fair_loop

scheduler_fair_choose:
    mov r10d, edx
    mov r12d, ecx
    jmp scheduler_fair_loop

scheduler_fair_done:
    mov eax, r10d
    pop r12
    ret

scheduler_fair_none:
    mov eax, 0FFFFFFFFh
    pop r12
    ret


; Account one runtime tick for the active task.
; Output: EAX = 1 success, 0 invalid active task.
scheduler_account_tick:
    movzx eax, byte [rel scheduler_active_task]
    cmp eax, 4
    jae scheduler_account_tick_original_fail

    mov ecx, eax
    shl ecx, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rcx], 2
    jne scheduler_account_tick_original_fail

    lea rdx, [rel scheduler_task_runtime_ticks]
    inc qword [rdx + rax*8]

    mov eax, 1
    ret

scheduler_account_tick_original_fail:
    xor eax, eax
    ret


; Input: EDI = task index
; Increment dispatch count only if task is RUNNING.
; Output: EAX = 1 success, 0 failure.
task_dispatch_record:
    cmp edi, 4
    jae task_dispatch_record_fail

    mov eax, edi
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rax], 2
    jne task_dispatch_record_fail

    lea rdx, [rel scheduler_task_dispatch_counts]
    inc qword [rdx + rdi*8]

    mov eax, 1
    ret

task_dispatch_record_fail:
    xor eax, eax
    ret


; Corrected round-robin priority selector.
; Highest priority wins; equal priorities rotate after active task.
; EAX = selected task index, FFFFFFFFh = no READY task.
scheduler_priority_fair_select_fixed:
    movzx r8d, byte [rel scheduler_task_count]
    cmp r8d, 1
    jb scheduler_priority_fixed_none
    cmp r8d, 4
    ja scheduler_priority_fixed_none

    movzx eax, byte [rel scheduler_active_task]
    cmp eax, r8d
    jae scheduler_priority_fixed_none

    xor r9d, r9d
    mov r10d, 0FFFFFFFFh
    xor r11d, r11d

scheduler_priority_fixed_loop:
    cmp r9d, r8d
    jae scheduler_priority_fixed_done

    movzx eax, byte [rel scheduler_active_task]
    inc eax
    add eax, r9d
    xor edx, edx
    div r8d
    mov ecx, edx

    mov eax, ecx
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rax], 1
    jne scheduler_priority_fixed_next

    lea rdx, [rel task_priorities]
    movzx eax, byte [rdx + rcx]

    cmp r10d, 0FFFFFFFFh
    je scheduler_priority_fixed_choose

    cmp eax, r11d
    jbe scheduler_priority_fixed_next

scheduler_priority_fixed_choose:
    mov r10d, ecx
    mov r11d, eax

scheduler_priority_fixed_next:
    inc r9d
    jmp scheduler_priority_fixed_loop

scheduler_priority_fixed_done:
    mov eax, r10d
    ret

scheduler_priority_fixed_none:
    mov eax, 0FFFFFFFFh
    ret


; ============================================================
; AEGIS SCHEDULER VALIDATION SUITE
; ============================================================

; Output: EAX = 1 valid, 0 invalid
scheduler_validate_timeslices:
    lea r8, [rel scheduler_task_timeslices]
    xor r9d, r9d

scheduler_validate_timeslices_loop:
    cmp r9d, 4
    jae scheduler_validate_timeslices_ok

    mov eax, [r8 + r9*8]
    test eax, eax
    jz scheduler_validate_timeslices_fail

    cmp eax, 1000
    ja scheduler_validate_timeslices_fail

    inc r9d
    jmp scheduler_validate_timeslices_loop

scheduler_validate_timeslices_ok:
    mov eax, 1
    ret

scheduler_validate_timeslices_fail:
    xor eax, eax
    ret


; Validate task count, active index and all TCB states.
; Output: EAX = 1 valid, 0 invalid
scheduler_validate_task_records:
    movzx r8d, byte [rel scheduler_task_count]
    cmp r8d, 1
    jb scheduler_validate_records_fail
    cmp r8d, 4
    ja scheduler_validate_records_fail

    movzx r9d, byte [rel scheduler_active_task]
    cmp r9d, r8d
    jae scheduler_validate_records_fail

    lea rdx, [rel scheduler_tasks]
    xor ecx, ecx

scheduler_validate_records_loop:
    cmp ecx, 4
    jae scheduler_validate_records_ok

    mov eax, ecx
    shl eax, 5
    cmp qword [rdx + rax], 4
    ja scheduler_validate_records_fail

    inc ecx
    jmp scheduler_validate_records_loop

scheduler_validate_records_ok:
    mov eax, 1
    ret

scheduler_validate_records_fail:
    xor eax, eax
    ret


; Verify the priority selector's returned candidate.
; Output: EAX = 1 valid, 0 invalid
scheduler_priority_selector_sanity:
    call scheduler_priority_fair_select_fixed

    cmp eax, 0FFFFFFFFh
    je scheduler_priority_sanity_ok

    mov r8d, eax
    movzx r9d, byte [rel scheduler_task_count]
    cmp r8d, r9d
    jae scheduler_priority_sanity_fail

    mov ecx, r8d
    shl ecx, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rcx], 1
    jne scheduler_priority_sanity_fail

scheduler_priority_sanity_ok:
    mov eax, 1
    ret

scheduler_priority_sanity_fail:
    xor eax, eax
    ret


; ============================================================
; AEGIS TASK SLEEP / WAKE / TIMEOUT MANAGEMENT
; ============================================================

task_sleep_ticks:
    dq 0, 0, 0, 0


; Input: EDI = sleep duration in system ticks (1..1000000)
; Output: EAX = 1 success, 0 failure
; Current RUNNING task becomes BLOCKED.
task_sleep_current:
    test edi, edi
    jz task_sleep_current_fail

    cmp edi, 1000000
    ja task_sleep_current_fail

    movzx ecx, byte [rel scheduler_active_task]
    cmp ecx, 4
    jae task_sleep_current_fail

    mov eax, ecx
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rax], 2
    jne task_sleep_current_fail

    lea rdx, [rel task_sleep_ticks]
    mov [rdx + rcx*8], rdi

    mov eax, ecx
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    mov qword [rdx + rax], 3

    mov eax, 1
    ret

task_sleep_current_fail:
    xor eax, eax
    ret


; Input: EDI = task index
; Output: EAX = 1 success, 0 failure
; Only BLOCKED tasks can be explicitly awakened.
task_wake_task:
    cmp edi, 4
    jae task_wake_task_fail

    mov eax, edi
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rax], 3
    jne task_wake_task_fail

    mov qword [rdx + rax], 1

    lea rdx, [rel task_sleep_ticks]
    mov qword [rdx + rdi*8], 0

    mov eax, 1
    ret

task_wake_task_fail:
    xor eax, eax
    ret


; Called once per system tick by a future timer integration.
; Decrements sleep counters and wakes expired BLOCKED tasks.
; EAX = number of tasks awakened.
task_sleep_timeout_tick:
    xor r11d, r11d

    movzx r8d, byte [rel scheduler_task_count]
    cmp r8d, 4
    ja task_sleep_timeout_done

    xor r9d, r9d

task_sleep_timeout_loop:
    cmp r9d, r8d
    jae task_sleep_timeout_done

    mov eax, r9d
    shl eax, 5
    lea rdx, [rel scheduler_tasks]

    cmp qword [rdx + rax], 3
    jne task_sleep_timeout_next

    lea rdx, [rel task_sleep_ticks]
    mov rcx, [rdx + r9*8]

    test rcx, rcx
    jz task_sleep_timeout_next

    dec rcx
    mov [rdx + r9*8], rcx

    test rcx, rcx
    jnz task_sleep_timeout_next

    mov eax, r9d
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    mov qword [rdx + rax], 1
    inc r11d

task_sleep_timeout_next:
    inc r9d
    jmp task_sleep_timeout_loop

task_sleep_timeout_done:
    mov eax, r11d
    ret


; ============================================================
; AEGIS TASK WAIT QUEUE AND BLOCK REASON MANAGEMENT
; Wait reasons: 1=IO, 2=EVENT, 3=LOCK, 4=SLEEP
; ============================================================

task_wait_channels:
    dq 0, 0, 0, 0

task_wait_reasons:
    db 0, 0, 0, 0


; Input: RDI = wait channel, ESI = reason (1..4)
; Output: EAX = 1 success, 0 failure
; Marks current RUNNING task as BLOCKED.
task_wait_current:
    test rdi, rdi
    jz task_wait_current_fail

    cmp esi, 1
    jb task_wait_current_fail
    cmp esi, 4
    ja task_wait_current_fail

    movzx r8d, byte [rel scheduler_active_task]
    cmp r8d, 4
    jae task_wait_current_fail

    mov eax, r8d
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rax], 2
    jne task_wait_current_fail

    lea rdx, [rel task_wait_channels]
    mov [rdx + r8*8], rdi

    lea rdx, [rel task_wait_reasons]
    mov [rdx + r8], sil

    mov eax, r8d
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    mov qword [rdx + rax], 3

    mov eax, 1
    ret

task_wait_current_fail:
    xor eax, eax
    ret


; Input: RDI = wait channel
; Output: EAX = number of awakened tasks
; Wakes every BLOCKED task waiting on this channel.
task_wake_wait_channel:
    test rdi, rdi
    jz task_wake_channel_done

    mov r10, rdi
    xor r11d, r11d

    movzx r8d, byte [rel scheduler_task_count]
    cmp r8d, 4
    ja task_wake_channel_done

    xor r9d, r9d

task_wake_channel_loop:
    cmp r9d, r8d
    jae task_wake_channel_done

    mov eax, r9d
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rax], 3
    jne task_wake_channel_next

    lea rdx, [rel task_wait_channels]
    cmp qword [rdx + r9*8], r10
    jne task_wake_channel_next

    mov eax, r9d
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    mov qword [rdx + rax], 1

    lea rdx, [rel task_wait_channels]
    mov qword [rdx + r9*8], 0

    lea rdx, [rel task_wait_reasons]
    mov byte [rdx + r9], 0

    inc r11d

task_wake_channel_next:
    inc r9d
    jmp task_wake_channel_loop

task_wake_channel_done:
    mov eax, r11d
    ret


; Input: EDI = task index
; Output: EAX = wait reason (1..4), 0 if not waiting,
;         FFFFFFFFh if index is invalid.
task_wait_reason_query:
    cmp edi, 4
    jae task_wait_reason_invalid

    mov eax, edi
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rax], 3
    jne task_wait_reason_not_waiting

    lea rdx, [rel task_wait_reasons]
    movzx eax, byte [rdx + rdi]
    ret

task_wait_reason_not_waiting:
    xor eax, eax
    ret

task_wait_reason_invalid:
    mov eax, 0FFFFFFFFh
    ret


; Input: EDI = reason (0 = all blocked tasks, 1..4 = specific reason)
; Output: EAX = number of matching blocked tasks
;         FFFFFFFFh if reason is invalid.
task_wait_queue_count:
    cmp edi, 4
    ja task_wait_queue_count_invalid

    xor r8d, r8d
    xor r9d, r9d

    movzx r10d, byte [rel scheduler_task_count]
    cmp r10d, 4
    ja task_wait_queue_count_invalid

task_wait_queue_count_loop:
    cmp r8d, r10d
    jae task_wait_queue_count_done

    mov eax, r8d
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rax], 3
    jne task_wait_queue_count_next

    test edi, edi
    jz task_wait_queue_count_match

    lea rdx, [rel task_wait_reasons]
    movzx ecx, byte [rdx + r8]
    cmp ecx, edi
    jne task_wait_queue_count_next

task_wait_queue_count_match:
    inc r9d

task_wait_queue_count_next:
    inc r8d
    jmp task_wait_queue_count_loop

task_wait_queue_count_done:
    mov eax, r9d
    ret

task_wait_queue_count_invalid:
    mov eax, 0FFFFFFFFh
    ret


; ============================================================
; AEGIS SYNCHRONIZATION PRIMITIVES
; Semaphore / Mutex / Critical Section
; ============================================================

aegis_semaphores:
    dq 1, 0, 0, 0

aegis_semaphore_waiters:
    times 4 dd 0
aegis_mutex_owner:
    dq 0

aegis_critical_entries:
    dq 0


; Input: EDI = semaphore index (0..3)
; Output: EAX = 1 acquired, 0 unavailable/invalid
; Atomic non-blocking semaphore wait.
aegis_semaphore_try_wait:
    cmp edi, 4
    jae aegis_sem_wait_fail

    lea r8, [rel aegis_semaphores]
    mov eax, edi
    lea r8, [r8 + rax*8]

aegis_sem_wait_retry:
    mov rax, [r8]
    test rax, rax
    jz aegis_sem_wait_fail

    lea rdx, [rax - 1]
    lock cmpxchg qword [r8], rdx
    jne aegis_sem_wait_retry

    mov eax, 1
    ret

aegis_sem_wait_fail:
    xor eax, eax
    ret


; Input: EDI = semaphore index (0..3)
; Output: EAX = 1 released, 0 invalid/overflow
aegis_semaphore_signal:
    cmp edi, 4
    jae aegis_sem_signal_fail

    lea r8, [rel aegis_semaphores]
    mov eax, edi
    lea r8, [r8 + rax*8]

aegis_sem_signal_retry:
    mov rax, [r8]
    cmp rax, 7FFFFFFFh
    jae aegis_sem_signal_fail

    lea rdx, [rax + 1]
    lock cmpxchg qword [r8], rdx
    jne aegis_sem_signal_retry

    mov eax, 1
    ret

aegis_sem_signal_fail:
    xor eax, eax
    ret


; Output: EAX = 1 acquired, 0 already locked/invalid
; Non-blocking mutex acquisition by current task.
aegis_mutex_try_lock:
    movzx ecx, byte [rel scheduler_active_task]
    cmp ecx, 4
    jae aegis_mutex_lock_fail

    inc ecx
    mov rdx, rcx
    xor eax, eax

    lock cmpxchg qword [rel aegis_mutex_owner], rdx
    jne aegis_mutex_lock_fail

    mov eax, 1
    ret

aegis_mutex_lock_fail:
    xor eax, eax
    ret


; Output: EAX = 1 unlocked, 0 wrong owner/invalid
aegis_mutex_unlock:
    movzx ecx, byte [rel scheduler_active_task]
    cmp ecx, 4
    jae aegis_mutex_unlock_fail

    inc ecx
    mov rax, rcx
    xor edx, edx

    lock cmpxchg qword [rel aegis_mutex_owner], rdx
    jne aegis_mutex_unlock_fail

    mov eax, 1
    ret

aegis_mutex_unlock_fail:
    xor eax, eax
    ret


; Critical section entry.
; Output: EAX = 1 entered, 0 busy.
aegis_critical_enter:
    call aegis_mutex_try_lock
    test eax, eax
    jz aegis_critical_enter_done

    inc qword [rel aegis_critical_entries]
    mov eax, 1

aegis_critical_enter_done:
    ret


; Critical section exit.
; Output: EAX = 1 exited, 0 invalid owner.
aegis_critical_exit:
    jmp aegis_mutex_unlock


; ============================================================
; AEGIS SYNCHRONIZATION QUERY AND VALIDATION
; ============================================================

; Input: EDI = semaphore index (0..3)
; Output: RAX = semaphore value
;         FFFFFFFFFFFFFFFFh = invalid index
aegis_semaphore_query:
    cmp edi, 4
    jae aegis_semaphore_query_fail

    lea rdx, [rel aegis_semaphores]
    mov rax, [rdx + rdi*8]
    ret

aegis_semaphore_query_fail:
    mov rax, 0FFFFFFFFFFFFFFFFh
    ret


; Output: RAX = encoded owner
; 0 = unlocked, 1..4 = task index + 1
aegis_mutex_owner_query:
    mov rax, [rel aegis_mutex_owner]
    ret


; Output: EAX = 1 valid, 0 invalid
aegis_sync_validate:
    xor r8d, r8d
    lea r9, [rel aegis_semaphores]

aegis_sync_validate_sem_loop:
    cmp r8d, 4
    jae aegis_sync_validate_mutex

    mov rax, [r9 + r8*8]
    cmp rax, 7FFFFFFFh
    ja aegis_sync_validate_fail

    inc r8d
    jmp aegis_sync_validate_sem_loop

aegis_sync_validate_mutex:
    mov rax, [rel aegis_mutex_owner]
    cmp rax, 4
    ja aegis_sync_validate_fail

    mov rax, [rel aegis_critical_entries]
    ; Counter is informational; any 64-bit value is valid.

    mov eax, 1
    ret

aegis_sync_validate_fail:
    xor eax, eax
    ret


; Output:
; EAX = number of available semaphore units in semaphore 0
; EBX = encoded mutex owner
; ECX = critical section entry count (low 32 bits)
aegis_sync_status_snapshot:
    mov eax, [rel aegis_semaphores]
    mov ebx, [rel aegis_mutex_owner]
    mov ecx, [rel aegis_critical_entries]
    ret


; ============================================================
; AEGIS SYNCHRONIZATION SELF TEST
; EAX = 1 PASS, 0 FAIL
; ============================================================

aegis_sync_self_test:
    ; First validate all synchronization records.
    call aegis_sync_validate
    test eax, eax
    jz .failed

    ; Test semaphore 0 without changing its final value.
    xor edi, edi
    call aegis_semaphore_try_wait
    test eax, eax
    jz .failed

    xor edi, edi
    call aegis_semaphore_signal
    test eax, eax
    jz .failed

    ; Test mutex acquisition and release.
    call aegis_mutex_try_lock
    test eax, eax
    jz .failed

    call aegis_mutex_unlock
    test eax, eax
    jz .failed

    ; Validate records again after the operations.
    call aegis_sync_validate
    test eax, eax
    jz .failed

    mov eax, 1
    ret

.failed:
    xor eax, eax
    ret


; ============================================================
; AEGIS SEMAPHORE WAIT QUEUE
; Four semaphores, four task slots per semaphore.
; Waiter bit = task index.
; ============================================================

; EDI = semaphore index
; EAX = 1 newly registered, 0 already registered, FFFFFFFF invalid
aegis_semaphore_waiter_register:
    cmp edi, 3
    ja .invalid

    movzx ecx, byte [rel scheduler_active_task]
    cmp ecx, 3
    ja .invalid

    lea rdx, [rel aegis_semaphore_waiters]
    lock bts dword [rdx + rdi*4], ecx
    setnc al
    movzx eax, al
    ret

.invalid:
    mov eax, 0FFFFFFFFh
    ret

; EDI = semaphore index
; EAX = number of registered waiters
aegis_semaphore_waiter_count:
    cmp edi, 3
    ja .invalid

    lea rdx, [rel aegis_semaphore_waiters]
    mov ecx, [rdx + rdi*4]
    xor eax, eax

.count_loop:
    test ecx, ecx
    jz .done

    mov edx, ecx
    and edx, 1
    add eax, edx
    shr ecx, 1
    jmp .count_loop

.done:
    ret

.invalid:
    mov eax, 0FFFFFFFFh
    ret

; EDI = semaphore index
; EAX = selected task index, FFFFFFFF if queue empty/invalid
; Removes the lowest-index waiter atomically.
aegis_semaphore_waiter_take:
    cmp edi, 3
    ja .invalid

    lea rdx, [rel aegis_semaphore_waiters]

.retry:
    mov eax, [rdx + rdi*4]
    test eax, eax
    jz .invalid

    bsf ecx, eax
    lock btr dword [rdx + rdi*4], ecx
    jnc .retry

    mov eax, ecx
    ret

.invalid:
    mov eax, 0FFFFFFFFh
    ret

; EDI = semaphore index
; EAX = 1 if acquired, 0 if registered as waiter,
;       FFFFFFFF if invalid or registration failed.
; This is non-blocking: it does not change task state.
aegis_semaphore_wait_prepare:
    cmp edi, 3
    ja .invalid

    push rbx
    mov ebx, edi

    call aegis_semaphore_try_wait
    test eax, eax
    jnz .acquired

    mov edi, ebx
    call aegis_semaphore_waiter_register
    cmp eax, 0FFFFFFFFh
    je .invalid_pop

    xor eax, eax
    pop rbx
    ret

.acquired:
    mov eax, 1
    pop rbx
    ret

.invalid_pop:
    mov eax, 0FFFFFFFFh
    pop rbx
    ret

.invalid:
    mov eax, 0FFFFFFFFh
    ret

; EDI = semaphore index
; Signals semaphore and selects one registered waiter.
; EAX = selected task index, FFFFFFFF if none or signal failed.
; Selection is notification only; no context switch occurs.
aegis_semaphore_signal_and_pick:
    cmp edi, 3
    ja .invalid

    push rbx
    mov ebx, edi

    call aegis_semaphore_signal
    test eax, eax
    jz .failed

    mov edi, ebx
    call aegis_semaphore_waiter_take
    pop rbx
    ret

.failed:
    mov eax, 0FFFFFFFFh
    pop rbx
    ret

.invalid:
    mov eax, 0FFFFFFFFh
    ret


; ============================================================
; AEGIS WAIT QUEUE MANAGEMENT
; ============================================================

; EDI = task index (0..3)
; EAX = semaphore membership bitmask
; Bit 0..3 correspond to semaphore 0..3.
aegis_semaphore_waiter_query:
    cmp edi, 3
    ja .invalid

    push rbx
    push rcx
    push rdx

    xor ebx, ebx
    xor ecx, ecx
    lea rdx, [rel aegis_semaphore_waiters]

.scan:
    cmp ebx, 4
    jae .done

    bt dword [rdx + rbx*4], edi
    jnc .next

    bts ecx, ebx

.next:
    inc ebx
    jmp .scan

.done:
    mov eax, ecx
    pop rdx
    pop rcx
    pop rbx
    ret

.invalid:
    mov eax, 0FFFFFFFFh
    ret

; EDI = task index (0..3)
; EAX = number of queue registrations removed
aegis_semaphore_waiter_remove_task:
    cmp edi, 3
    ja .invalid

    push rbx
    push rcx
    push rdx

    mov ebx, edi
    xor r8d, r8d
    xor ecx, ecx
    lea rdx, [rel aegis_semaphore_waiters]

.remove_loop:
    cmp ecx, 4
    jae .remove_done

    lock btr dword [rdx + rcx*4], ebx
    setc al
    movzx eax, al
    add r8d, eax

    inc ecx
    jmp .remove_loop

.remove_done:
    mov eax, r8d
    pop rdx
    pop rcx
    pop rbx
    ret

.invalid:
    mov eax, 0FFFFFFFFh
    ret

; EAX = 1 valid, 0 invalid
; Ensures no waiter references a task outside task_count.
aegis_semaphore_wait_queue_validate:
    push rbx
    push rcx
    push rdx

    movzx ecx, byte [rel scheduler_task_count]
    cmp ecx, 1
    jb .invalid
    cmp ecx, 4
    ja .invalid

    mov ebx, 1
    shl ebx, cl
    dec ebx

    xor ecx, ecx
    lea rdx, [rel aegis_semaphore_waiters]

.validate_loop:
    cmp ecx, 4
    jae .valid

    mov eax, [rdx + rcx*4]
    test eax, eax
    jz .next_queue

    not ebx
    test eax, ebx
    not ebx
    jnz .invalid

.next_queue:
    inc ecx
    jmp .validate_loop

.valid:
    mov eax, 1
    jmp .finish

.invalid:
    xor eax, eax

.finish:
    pop rdx
    pop rcx
    pop rbx
    ret


; ============================================================
; AEGIS ATOMIC WAITER REGISTRATION MANAGEMENT
; ============================================================

; EDI = semaphore index (0..3)
; ESI = task index (0..3)
; EAX = 1 removed, 0 was not registered, FFFFFFFF invalid
aegis_semaphore_waiter_unregister:
    cmp edi, 3
    ja .invalid
    cmp esi, 3
    ja .invalid

    lea rdx, [rel aegis_semaphore_waiters]
    mov ecx, esi
    lock btr dword [rdx + rdi*4], ecx
    setc al
    movzx eax, al
    ret

.invalid:
    mov eax, 0FFFFFFFFh
    ret

; EDI = semaphore index
; EAX = 1 acquired, 0 registered as waiter,
;       FFFFFFFF invalid/error
;
; Register first, then retry acquisition.
; This closes the check/register race.
; It does NOT block or switch the current task.
aegis_semaphore_wait_prepare_safe:
    cmp edi, 3
    ja .invalid

    push rbx
    mov ebx, edi

    ; Register current task before retrying acquisition.
    call aegis_semaphore_waiter_register
    cmp eax, 0FFFFFFFFh
    je .error

    ; Retry semaphore acquisition after registration.
    mov edi, ebx
    call aegis_semaphore_try_wait
    test eax, eax
    jz .waiting

    ; Resource acquired: remove this task from this queue.
    mov edi, ebx
    movzx esi, byte [rel scheduler_active_task]
    call aegis_semaphore_waiter_unregister

    mov eax, 1
    pop rbx
    ret

.waiting:
    xor eax, eax
    pop rbx
    ret

.error:
    mov eax, 0FFFFFFFFh
    pop rbx
    ret

.invalid:
    mov eax, 0FFFFFFFFh
    ret


; ============================================================
; AEGIS SEMAPHORE WAITER COUNT ALL
; EAX = total waiter registrations
; ============================================================

aegis_semaphore_waiter_count_all:
    push rbx
    push r12

    lea rbx, [rel aegis_semaphore_waiters]
    xor r12d, r12d
    xor ecx, ecx

aegis_wait_count_sem_loop:
    cmp ecx, 4
    jae near aegis_wait_count_done

    mov edx, [rbx + rcx*4]

aegis_wait_count_bit_loop:
    test edx, edx
    jz near aegis_wait_count_next_sem

    mov eax, edx
    and eax, 1
    add r12d, eax
    shr edx, 1
    jmp near aegis_wait_count_bit_loop

aegis_wait_count_next_sem:
    inc ecx
    jmp near aegis_wait_count_sem_loop

aegis_wait_count_done:
    mov eax, r12d
    pop r12
    pop rbx
    ret

; ============================================================
; AEGIS TASK WAITER QUEUE COUNT
; EDI = task index 0..3
; EAX = number of queues containing this task
; EAX = FFFFFFFFh if invalid
; ============================================================

aegis_task_waiter_queue_count:
    cmp edi, 3
    ja near aegis_task_queue_count_invalid

    push rbx
    push r12

    mov ecx, edi
    mov ebx, 1
    shl ebx, cl

    lea rdx, [rel aegis_semaphore_waiters]
    xor r12d, r12d
    xor ecx, ecx

aegis_task_queue_count_loop:
    cmp ecx, 4
    jae near aegis_task_queue_count_done

    test dword [rdx + rcx*4], ebx
    jz near aegis_task_queue_count_next

    inc r12d

aegis_task_queue_count_next:
    inc ecx
    jmp near aegis_task_queue_count_loop

aegis_task_queue_count_done:
    mov eax, r12d
    pop r12
    pop rbx
    ret

aegis_task_queue_count_invalid:
    mov eax, 0FFFFFFFFh
    ret

; ============================================================
; AEGIS SEMAPHORE WAITER QUEUE SELF TEST
; Read-only validation. Does not alter waiter registrations.
; EAX = 1 success, 0 failure
; ============================================================

aegis_semaphore_wait_queue_self_test:
    call aegis_semaphore_wait_queue_validate
    test eax, eax
    jz near aegis_wait_self_test_fail

    call aegis_semaphore_waiter_count_all
    cmp eax, 16
    ja near aegis_wait_self_test_fail

    xor edi, edi
    call aegis_task_waiter_queue_count
    cmp eax, 4
    ja near aegis_wait_self_test_fail

    mov edi, 1
    call aegis_task_waiter_queue_count
    cmp eax, 4
    ja near aegis_wait_self_test_fail

    mov edi, 2
    call aegis_task_waiter_queue_count
    cmp eax, 4
    ja near aegis_wait_self_test_fail

    mov edi, 3
    call aegis_task_waiter_queue_count
    cmp eax, 4
    ja near aegis_wait_self_test_fail

    mov eax, 1
    ret

aegis_wait_self_test_fail:
    xor eax, eax
    ret

; ============================================================
; AEGIS FULL SYNCHRONIZATION SELF TEST
; EAX = 1 success, 0 failure
; ============================================================

aegis_sync_full_self_test:
    call aegis_sync_self_test
    test eax, eax
    jz near aegis_full_sync_test_fail

    call aegis_semaphore_wait_queue_self_test
    ret

aegis_full_sync_test_fail:
    xor eax, eax
    ret


; ============================================================
; AEGIS SEMAPHORE -> TASK WAKEUP BRIDGE
; ============================================================

; Input: EDI = semaphore index (0..3)
; Output: EAX = awakened task index, FFFFFFFFh if none
; Only BLOCKED tasks are removed from the queue and awakened.
aegis_semaphore_wake_blocked_one:
    cmp edi, 3
    ja aegis_sem_wake_none

    push rbx
    push r12
    push r13

    mov r12d, edi
    lea rbx, [rel aegis_semaphore_waiters]
    xor r13d, r13d

aegis_sem_wake_scan:
    bt dword [rbx+r12*4], r13d
    jnc aegis_sem_wake_next

    mov edi, r13d
    call task_status_query
    cmp eax, 3
    jne aegis_sem_wake_next

    ; Atomically remove this task from the semaphore queue.
    lock btr dword [rbx+r12*4], r13d
    jnc aegis_sem_wake_next

    mov edi, r13d
    call task_wake_task

    mov eax, r13d
    jmp aegis_sem_wake_done

aegis_sem_wake_next:
    inc r13d
    cmp r13d, 4
    jb aegis_sem_wake_scan

aegis_sem_wake_none:
    mov eax, 0FFFFFFFFh
    ret

aegis_sem_wake_done:
    pop r13
    pop r12
    pop rbx
    ret


; Input: EDI = semaphore index
; Output: EAX = awakened task index, or FFFFFFFFh if no blocked waiter.
; The semaphore signal is still issued if no blocked waiter exists.
aegis_semaphore_signal_wake_one:
    cmp edi, 3
    ja aegis_sem_signal_wake_invalid

    push r12
    mov r12d, edi

    call aegis_semaphore_signal
    test eax, eax
    jz aegis_sem_signal_wake_failed

    mov edi, r12d
    call aegis_semaphore_wake_blocked_one

    pop r12
    ret

aegis_sem_signal_wake_failed:
    mov eax, 0FFFFFFFFh
    pop r12
    ret

aegis_sem_signal_wake_invalid:
    mov eax, 0FFFFFFFFh
    ret


; Diagnostic: verify semaphore waiter masks contain valid task IDs.
; Output: EAX = 1 valid, 0 invalid.
aegis_semaphore_wake_validate:
    jmp aegis_semaphore_wait_queue_validate


; ============================================================
; AEGIS TASK / SEMAPHORE CONSISTENCY
; ============================================================

; EDI = task index
; EAX = removed waiter registrations
aegis_task_waiter_cleanup:
    cmp edi, 3
    ja aegis_task_waiter_cleanup_invalid

    push r12
    push r13

    mov r12d, edi
    call aegis_semaphore_waiter_remove_task
    mov r13d, eax

    lea rdx, [rel task_wait_channels]
    mov qword [rdx+r12*8], 0

    lea rdx, [rel task_wait_reasons]
    mov byte [rdx+r12], 0

    mov eax, r13d
    pop r13
    pop r12
    ret

aegis_task_waiter_cleanup_invalid:
    mov eax, 0FFFFFFFFh
    ret


; EAX = highest-priority READY task or FFFFFFFFh
aegis_scheduler_wakeup_candidate:
    jmp scheduler_find_highest_priority_ready


; EAX = 1 valid, 0 invalid
aegis_task_semaphore_state_validate:
    push rbx

    call aegis_semaphore_wait_queue_validate
    test eax, eax
    jz aegis_task_sem_validate_fail

    call aegis_semaphore_waiter_count_all
    cmp eax, 16
    ja aegis_task_sem_validate_fail

    xor ebx, ebx

aegis_task_sem_validate_loop:
    mov edi, ebx
    call task_status_query
    cmp eax, 4
    ja aegis_task_sem_validate_fail

    inc ebx
    cmp ebx, 4
    jb aegis_task_sem_validate_loop

    mov eax, 1
    pop rbx
    ret

aegis_task_sem_validate_fail:
    xor eax, eax
    pop rbx
    ret


; ============================================================
; AEGIS SCHEDULER INTEGRITY GUARDS
; ============================================================

; Validate task state values and active task record.
; EAX = 1 valid, 0 invalid.
scheduler_state_transition_validate:
    push rbx

    call scheduler_validate_task_records
    test eax, eax
    jz scheduler_state_validate_fail

    movzx ebx, byte [rel scheduler_active_task]
    cmp ebx, 3
    ja scheduler_state_validate_fail

    imul rbx, 32
    lea rdx, [rel scheduler_tasks]
    add rdx, rbx

    cmp qword [rdx], 2
    jne scheduler_state_validate_fail

    mov eax, 1
    pop rbx
    ret

scheduler_state_validate_fail:
    xor eax, eax
    pop rbx
    ret


; Validate scheduler structures before dispatch.
; EAX = candidate task index or FFFFFFFFh.
scheduler_dispatch_guard:
    call scheduler_validate_table
    test eax, eax
    jz scheduler_dispatch_guard_fail

    call scheduler_validate_timeslices
    test eax, eax
    jz scheduler_dispatch_guard_fail

    call scheduler_priority_selector_sanity
    test eax, eax
    jz scheduler_dispatch_guard_fail

    call scheduler_dispatch_next
    ret

scheduler_dispatch_guard_fail:
    mov eax, 0FFFFFFFFh
    ret


; Complete read-only scheduler integrity check.
; EAX = 1 PASS, 0 FAIL.
scheduler_full_integrity_check:
    call scheduler_validate_table
    test eax, eax
    jz scheduler_full_integrity_fail

    call scheduler_validate_task_records
    test eax, eax
    jz scheduler_full_integrity_fail

    call scheduler_validate_timeslices
    test eax, eax
    jz scheduler_full_integrity_fail

    call scheduler_priority_selector_sanity
    test eax, eax
    jz scheduler_full_integrity_fail

    mov eax, 1
    ret

scheduler_full_integrity_fail:
    xor eax, eax
    ret


; ============================================================
; AEGIS RUNTIME STATE REPORT
; ============================================================

; Output:
; EAX = task count
; EBX = active task
; ECX = switch pending
; EDX = READY count
; R8D = BLOCKED count
; R9D = TERMINATED count

scheduler_runtime_state_report:
    push rbx
    push r12
    push r13
    push r14
    push r15

    movzx r12d, byte [rel scheduler_task_count]
    movzx r13d, byte [rel scheduler_active_task]
    movzx r14d, byte [rel scheduler_switch_pending]

    xor r15d, r15d
    xor edx, edx
    xor r8d, r8d
    xor r9d, r9d

scheduler_runtime_report_loop:
    cmp r15d, r12d
    jae scheduler_runtime_report_done

    mov eax, r15d
    imul rax, 32
    lea rbx, [rel scheduler_tasks]
    add rbx, rax

    mov eax, [rbx]

    cmp eax, 1
    jne scheduler_runtime_report_blocked

    inc edx
    jmp scheduler_runtime_report_next

scheduler_runtime_report_blocked:
    cmp eax, 3
    jne scheduler_runtime_report_terminated

    inc r8d
    jmp scheduler_runtime_report_next

scheduler_runtime_report_terminated:
    cmp eax, 4
    jne scheduler_runtime_report_next

    inc r9d

scheduler_runtime_report_next:
    inc r15d
    jmp scheduler_runtime_report_loop

scheduler_runtime_report_done:
    mov eax, r12d
    mov ebx, r13d
    mov ecx, r14d

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret


; Validate task count, active index and RUNNING state.
; EAX = 1 valid, 0 invalid.

scheduler_runtime_state_validate:
    movzx eax, byte [rel scheduler_task_count]
    cmp eax, 1
    jb scheduler_runtime_state_invalid
    cmp eax, 4
    ja scheduler_runtime_state_invalid

    movzx ecx, byte [rel scheduler_active_task]
    cmp ecx, eax
    jae scheduler_runtime_state_invalid

    imul rcx, 32
    lea rdx, [rel scheduler_tasks]
    add rdx, rcx

    cmp qword [rdx], 2
    jne scheduler_runtime_state_invalid

    mov eax, 1
    ret

scheduler_runtime_state_invalid:
    xor eax, eax
    ret


; Combined task and semaphore queue integrity check.
; EAX = 1 PASS, 0 FAIL.

scheduler_system_integrity_report:
    call scheduler_runtime_state_validate
    test eax, eax
    jz scheduler_system_integrity_fail

    call aegis_semaphore_wait_queue_validate
    test eax, eax
    jz scheduler_system_integrity_fail

    mov eax, 1
    ret

scheduler_system_integrity_fail:
    xor eax, eax
    ret


; Return active task metrics:
; EAX = task index, RBX = runtime ticks, RCX = dispatch count.
scheduler_metrics_snapshot:
    movzx eax, byte [rel scheduler_active_task]
    cmp eax, 4
    jae .snapshot_fail

    mov edx, eax
    lea r8, [rel scheduler_task_runtime_ticks]
    mov rbx, [r8 + rdx*8]

    lea r8, [rel scheduler_task_dispatch_counts]
    mov rcx, [r8 + rdx*8]
    ret

.snapshot_fail:
    mov eax, 0FFFFFFFFh
    xor ebx, ebx
    xor ecx, ecx
    ret

; Reset runtime and dispatch counters for all four task slots.
scheduler_metrics_reset:
    xor eax, eax
    xor ecx, ecx
    lea rdx, [rel scheduler_task_runtime_ticks]
    lea r8, [rel scheduler_task_dispatch_counts]

.reset_loop:
    mov qword [rdx + rcx*8], 0
    mov qword [r8 + rcx*8], 0
    inc ecx
    cmp ecx, 4
    jb .reset_loop

    mov eax, 1
    ret

; Validate task count, active task, and counter overflow state.
; EAX = 1 valid, 0 invalid.
scheduler_metrics_validate:
    movzx eax, byte [rel scheduler_task_count]
    test eax, eax
    jz .validate_fail
    cmp eax, 4
    ja .validate_fail

    movzx eax, byte [rel scheduler_active_task]
    cmp eax, 4
    jae .validate_fail

    movzx ecx, byte [rel scheduler_task_count]
    cmp eax, ecx
    jae .validate_fail

    lea rdx, [rel scheduler_task_runtime_ticks]
    lea r8, [rel scheduler_task_dispatch_counts]
    xor ecx, ecx

.validate_loop:
    bt qword [rdx + rcx*8], 63
    jc .validate_fail

    bt qword [r8 + rcx*8], 63
    jc .validate_fail

    inc ecx
    cmp ecx, 4
    jb .validate_loop

    mov eax, 1
    ret

.validate_fail:
    xor eax, eax
    ret

; Input EDI = task index.
; Output EAX = runtime percentage (0-100).
scheduler_metrics_cpu_share:
    push r12
    push r13

    mov r12d, edi
    cmp r12d, 4
    jae .cpu_share_fail

    movzx eax, byte [rel scheduler_task_count]
    cmp r12d, eax
    jae .cpu_share_fail

    call scheduler_metrics_validate
    test eax, eax
    jz .cpu_share_fail

    lea rdx, [rel scheduler_task_runtime_ticks]
    xor r13d, r13d
    xor ecx, ecx

.cpu_share_sum:
    add r13, [rdx + rcx*8]
    jc .cpu_share_fail
    inc ecx
    cmp ecx, 4
    jb .cpu_share_sum

    test r13, r13
    jz .cpu_share_zero

    mov rax, [rdx + r12*8]
    mov ecx, 100
    mul rcx
    div r13
    jmp .cpu_share_done

.cpu_share_zero:
    xor eax, eax

.cpu_share_done:
    pop r13
    pop r12
    ret

.cpu_share_fail:
    mov eax, 0FFFFFFFFh
    pop r13
    pop r12
    ret

; Output RAX = total runtime, RDX = total dispatches.
; CF=0 success, CF=1 failure.
scheduler_metrics_totals:
    push r12
    push r13
    push r14

    call scheduler_metrics_validate
    test eax, eax
    jz .totals_fail

    xor r12d, r12d
    xor r13d, r13d
    xor r14d, r14d

    lea r8, [rel scheduler_task_runtime_ticks]
    lea r9, [rel scheduler_task_dispatch_counts]

.totals_loop:
    add r12, [r8 + r14*8]
    jc .totals_fail

    add r13, [r9 + r14*8]
    jc .totals_fail

    inc r14d
    cmp r14d, 4
    jb .totals_loop

    mov rax, r12
    mov rdx, r13
    clc
    jmp .totals_done

.totals_fail:
    mov rax, 0FFFFFFFFFFFFFFFFh
    mov rdx, 0FFFFFFFFFFFFFFFFh
    stc

.totals_done:
    pop r14
    pop r13
    pop r12
    ret

; EAX task count, EBX active task,
; ECX READY count, EDX BLOCKED count,
; R8 total runtime, R9 total dispatches.
scheduler_metrics_performance_report:
    push r12
    push r13
    push r14
    push r15

    call scheduler_metrics_totals
    jc .report_fail

    mov r12, rax
    mov r13, rdx

    movzx eax, byte [rel scheduler_task_count]
    movzx ebx, byte [rel scheduler_active_task]

    xor ecx, ecx
    xor edx, edx
    xor r15d, r15d

    lea rdi, [rel scheduler_tasks]

.report_scan:
    mov rsi, r15
    shl rsi, 5
    cmp qword [rdi + rsi], 1
    jne .report_check_blocked
    inc ecx
    jmp .report_next

.report_check_blocked:
    cmp qword [rdi + rsi], 3
    jne .report_next
    inc edx

.report_next:
    inc r15d
    cmp r15d, eax
    jb .report_scan

    mov r8, r12
    mov r9, r13
    jmp .report_done

.report_fail:
    mov eax, 0FFFFFFFFh
    mov ebx, eax
    mov ecx, eax
    mov edx, eax
    mov r8, 0FFFFFFFFFFFFFFFFh
    mov r9, 0FFFFFFFFFFFFFFFFh

.report_done:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; Input EDI = task index.
; Output RAX = runtime ticks, FFFFFFFFFFFFFFFFh on failure.
scheduler_task_runtime_query:
    mov eax, edi
    cmp eax, 4
    jae .runtime_query_fail

    movzx ecx, byte [rel scheduler_task_count]
    cmp eax, ecx
    jae .runtime_query_fail

    lea rdx, [rel scheduler_task_runtime_ticks]
    mov rax, [rdx + rax*8]
    ret

.runtime_query_fail:
    mov rax, 0FFFFFFFFFFFFFFFFh
    ret

; Input EDI = task index.
; Output RAX = dispatch count, FFFFFFFFFFFFFFFFh on failure.
scheduler_task_dispatch_query:
    mov eax, edi
    cmp eax, 4
    jae .dispatch_query_fail

    movzx ecx, byte [rel scheduler_task_count]
    cmp eax, ecx
    jae .dispatch_query_fail

    lea rdx, [rel scheduler_task_dispatch_counts]
    mov rax, [rdx + rax*8]
    ret

.dispatch_query_fail:
    mov rax, 0FFFFFFFFFFFFFFFFh
    ret

; Input EDI = task state (0..4).
; Output EAX = number of tasks in that state.
; Returns FFFFFFFFh for invalid state or task table.
scheduler_task_state_count:
    cmp edi, 4
    ja .state_count_fail

    movzx ecx, byte [rel scheduler_task_count]
    test ecx, ecx
    jz .state_count_fail
    cmp ecx, 4
    ja .state_count_fail

    mov r8d, edi
    xor eax, eax
    xor edx, edx
    lea rsi, [rel scheduler_tasks]

.state_count_loop:
    mov r9, rdx
    shl r9, 5
    cmp qword [rsi + r9], r8
    jne .state_count_next
    inc eax

.state_count_next:
    inc edx
    cmp edx, ecx
    jb .state_count_loop
    ret

.state_count_fail:
    mov eax, 0FFFFFFFFh
    ret

; Output EAX = task index with highest runtime.
; EDX = runtime ticks. FFFFFFFFh if no task.
scheduler_find_max_runtime_task:
    movzx ecx, byte [rel scheduler_task_count]
    test ecx, ecx
    jz .max_runtime_fail
    cmp ecx, 4
    ja .max_runtime_fail

    lea rdx, [rel scheduler_task_runtime_ticks]
    xor eax, eax
    xor r8d, r8d
    xor r9d, r9d

.max_runtime_loop:
    mov r10, [rdx + r8*8]
    cmp r10, r9
    jbe .max_runtime_next
    mov r9, r10
    mov eax, r8d

.max_runtime_next:
    inc r8d
    cmp r8d, ecx
    jb .max_runtime_loop

    mov edx, r9d
    ret

.max_runtime_fail:
    mov eax, 0FFFFFFFFh
    xor edx, edx
    ret

; Output EAX = task index with highest dispatch count.
; EDX = low 32 bits of dispatch count.
scheduler_find_max_dispatch_task:
    movzx ecx, byte [rel scheduler_task_count]
    test ecx, ecx
    jz .max_dispatch_fail
    cmp ecx, 4
    ja .max_dispatch_fail

    lea rdx, [rel scheduler_task_dispatch_counts]
    xor eax, eax
    xor r8d, r8d
    xor r9d, r9d

.max_dispatch_loop:
    mov r10, [rdx + r8*8]
    cmp r10, r9
    jbe .max_dispatch_next
    mov r9, r10
    mov eax, r8d

.max_dispatch_next:
    inc r8d
    cmp r8d, ecx
    jb .max_dispatch_loop

    mov edx, r9d
    ret

.max_dispatch_fail:
    mov eax, 0FFFFFFFFh
    xor edx, edx
    ret

; EAX = 1 healthy, 0 invalid.
; Validates task table, active RUNNING task, and metrics.
scheduler_health_check:
    call scheduler_validate_task_records
    test eax, eax
    jz .health_fail

    call scheduler_metrics_validate
    test eax, eax
    jz .health_fail

    movzx eax, byte [rel scheduler_active_task]
    mov ecx, eax
    shl ecx, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rcx], 2
    jne .health_fail

    mov eax, 1
    ret

.health_fail:
    xor eax, eax
    ret

; Output RAX = average runtime ticks across existing task slots.
; FFFFFFFFFFFFFFFFh indicates invalid count or overflow.
scheduler_runtime_average:
    movzx ecx, byte [rel scheduler_task_count]
    test ecx, ecx
    jz .average_fail
    cmp ecx, 4
    ja .average_fail

    lea r8, [rel scheduler_task_runtime_ticks]
    xor eax, eax
    xor r9d, r9d

.average_loop:
    add rax, [r8 + r9*8]
    jc .average_fail
    inc r9d
    cmp r9d, ecx
    jb .average_loop

    movzx ecx, byte [rel scheduler_task_count]
    xor edx, edx
    div rcx
    ret

.average_fail:
    mov rax, 0FFFFFFFFFFFFFFFFh
    ret

; Output EAX = task index with minimum runtime.
; Output RDX = minimum runtime ticks.
scheduler_find_min_runtime_task:
    movzx ecx, byte [rel scheduler_task_count]
    test ecx, ecx
    jz .min_runtime_fail
    cmp ecx, 4
    ja .min_runtime_fail

    lea r8, [rel scheduler_task_runtime_ticks]
    mov r11, [r8]
    xor r9d, r9d
    xor r10d, r10d

.min_runtime_loop:
    cmp r9d, ecx
    jae .min_runtime_done

    mov rax, [r8 + r9*8]
    cmp rax, r11
    jae .min_runtime_next

    mov r11, rax
    mov r10d, r9d

.min_runtime_next:
    inc r9d
    jmp .min_runtime_loop

.min_runtime_done:
    mov eax, r10d
    mov rdx, r11
    ret

.min_runtime_fail:
    mov eax, 0FFFFFFFFh
    mov rdx, 0FFFFFFFFFFFFFFFFh
    ret

; Output RAX = maximum dispatch count minus minimum dispatch count.
; FFFFFFFFFFFFFFFFh indicates invalid task count or overflow is not applicable.
scheduler_dispatch_spread:
    movzx ecx, byte [rel scheduler_task_count]
    test ecx, ecx
    jz .spread_fail
    cmp ecx, 4
    ja .spread_fail

    lea r8, [rel scheduler_task_dispatch_counts]
    mov r10, [r8]
    mov r11, r10
    mov r9d, 1

.spread_loop:
    cmp r9d, ecx
    jae .spread_done

    mov rax, [r8 + r9*8]

    cmp rax, r10
    jbe .spread_check_min
    mov r10, rax

.spread_check_min:
    cmp rax, r11
    jae .spread_next
    mov r11, rax

.spread_next:
    inc r9d
    jmp .spread_loop

.spread_done:
    mov rax, r10
    sub rax, r11
    ret

.spread_fail:
    mov rax, 0FFFFFFFFFFFFFFFFh
    ret

; Input EDI = task index.
; Output RAX = runtime ticks.
; RBX = dispatch count.
; ECX = task state.
; EDX = priority.
; Carry set if index is invalid.
scheduler_task_metrics_query:
    movzx eax, byte [rel scheduler_task_count]
    cmp edi, eax
    jae .metrics_query_invalid
    cmp edi, 4
    jae .metrics_query_invalid

    mov ecx, edi
    shl ecx, 5
    lea rdx, [rel scheduler_tasks]
    mov r8, [rdx + rcx]

    lea rdx, [rel scheduler_task_runtime_ticks]
    mov rax, [rdx + rdi*8]

    lea rdx, [rel scheduler_task_dispatch_counts]
    mov rbx, [rdx + rdi*8]

    mov ecx, r8d
    lea rdx, [rel task_priorities]
    movzx edx, byte [rdx + rdi]

    clc
    ret

.metrics_query_invalid:
    mov rax, 0FFFFFFFFFFFFFFFFh
    mov rbx, rax
    mov ecx, 0FFFFFFFFh
    mov edx, 0FFFFFFFFh
    stc
    ret

; Output EAX = task with minimum dispatch count.
; EDX = low 32 bits of dispatch count.
scheduler_find_min_dispatch_task:
    movzx ecx, byte [rel scheduler_task_count]
    test ecx, ecx
    jz .min_dispatch_fail
    cmp ecx, 4
    ja .min_dispatch_fail

    lea rdx, [rel scheduler_task_dispatch_counts]
    mov r9, 0FFFFFFFFFFFFFFFFh
    xor r8d, r8d
    xor eax, eax

.min_dispatch_loop:
    mov r10, [rdx + r8*8]
    cmp r10, r9
    jae .min_dispatch_next
    mov r9, r10
    mov eax, r8d

.min_dispatch_next:
    inc r8d
    cmp r8d, ecx
    jb .min_dispatch_loop

    mov edx, r9d
    ret

.min_dispatch_fail:
    mov eax, 0FFFFFFFFh
    xor edx, edx
    ret

; Output EAX = READY task with lowest runtime.
; FFFFFFFFh if none.
scheduler_select_lowest_runtime_ready:
    movzx ecx, byte [rel scheduler_task_count]
    test ecx, ecx
    jz .lowest_runtime_none
    cmp ecx, 4
    ja .lowest_runtime_none

    lea rdx, [rel scheduler_task_runtime_ticks]
    lea rsi, [rel scheduler_tasks]
    mov r9, 0FFFFFFFFFFFFFFFFh
    mov r8d, 0FFFFFFFFh
    xor edi, edi

.lowest_runtime_loop:
    mov eax, edi
    shl eax, 5
    cmp qword [rsi + rax], 1
    jne .lowest_runtime_next

    mov eax, [rdx + rdi*8]
    cmp rax, r9
    jae .lowest_runtime_next

    mov r9, rax
    mov r8d, edi

.lowest_runtime_next:
    inc edi
    cmp edi, ecx
    jb .lowest_runtime_loop

    mov eax, r8d
    ret

.lowest_runtime_none:
    mov eax, 0FFFFFFFFh
    ret

; Output EAX = READY task with lowest dispatch count.
scheduler_select_lowest_dispatch_ready:
    movzx ecx, byte [rel scheduler_task_count]
    test ecx, ecx
    jz .lowest_dispatch_none
    cmp ecx, 4
    ja .lowest_dispatch_none

    lea rdx, [rel scheduler_task_dispatch_counts]
    lea rsi, [rel scheduler_tasks]
    mov r9, 0FFFFFFFFFFFFFFFFh
    mov r8d, 0FFFFFFFFh
    xor edi, edi

.lowest_dispatch_loop:
    mov eax, edi
    shl eax, 5
    cmp qword [rsi + rax], 1
    jne .lowest_dispatch_next

    mov rax, [rdx + rdi*8]
    cmp rax, r9
    jae .lowest_dispatch_next

    mov r9, rax
    mov r8d, edi

.lowest_dispatch_next:
    inc edi
    cmp edi, ecx
    jb .lowest_dispatch_loop

    mov eax, r8d
    ret

.lowest_dispatch_none:
    mov eax, 0FFFFFFFFh
    ret

; Input EDI = task index.
; EAX = 1 valid READY task, 0 invalid.
scheduler_balance_validate:
    movzx ecx, byte [rel scheduler_task_count]
    cmp edi, ecx
    jae .balance_invalid
    cmp edi, 4
    jae .balance_invalid

    mov eax, edi
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    cmp qword [rdx + rax], 1
    jne .balance_invalid

    lea rdx, [rel task_priorities]
    cmp byte [rdx + rdi], 255
    ja .balance_invalid

    mov eax, 1
    ret

.balance_invalid:
    xor eax, eax
    ret

; Increase runtime counter for active task.
; EAX = 1 success, 0 invalid/overflow.
scheduler_account_runtime_current:
    movzx ecx, byte [rel scheduler_task_count]
    movzx eax, byte [rel scheduler_active_task]
    cmp eax, ecx
    jae .runtime_account_fail
    cmp eax, 4
    jae .runtime_account_fail

    lea rdx, [rel scheduler_task_runtime_ticks]
    lock inc qword [rdx + rax*8]
    jz .runtime_account_fail

    mov eax, 1
    ret

.runtime_account_fail:
    xor eax, eax
    ret

; Increase dispatch counter for active task.
; EAX = 1 success, 0 invalid/overflow.
scheduler_account_dispatch_current:
    movzx ecx, byte [rel scheduler_task_count]
    movzx eax, byte [rel scheduler_active_task]
    cmp eax, ecx
    jae .dispatch_account_fail
    cmp eax, 4
    jae .dispatch_account_fail

    lea rdx, [rel scheduler_task_dispatch_counts]
    lock inc qword [rdx + rax*8]
    jz .dispatch_account_fail

    mov eax, 1
    ret

.dispatch_account_fail:
    xor eax, eax
    ret

; EAX = 1 valid, 0 invalid.
; Checks all four 64-bit accounting counters for signed overflow.
scheduler_accounting_validate:
    movzx ecx, byte [rel scheduler_task_count]
    test ecx, ecx
    jz .accounting_validate_fail
    cmp ecx, 4
    ja .accounting_validate_fail

    lea rdx, [rel scheduler_task_runtime_ticks]
    lea r8, [rel scheduler_task_dispatch_counts]
    xor edi, edi

.accounting_validate_loop:
    mov rax, [rdx + rdi*8]
    bt rax, 63
    jc .accounting_validate_fail

    mov rax, [r8 + rdi*8]
    bt rax, 63
    jc .accounting_validate_fail

    inc edi
    cmp edi, ecx
    jb .accounting_validate_loop

    mov eax, 1
    ret

.accounting_validate_fail:
    xor eax, eax
    ret

; Input EDI = task index.
; EAX = 1 success, 0 invalid.
scheduler_task_runtime_reset:
    movzx ecx, byte [rel scheduler_task_count]
    cmp edi, ecx
    jae .runtime_reset_fail
    cmp edi, 4
    jae .runtime_reset_fail

    lea rdx, [rel scheduler_task_runtime_ticks]
    mov qword [rdx + rdi*8], 0
    mov eax, 1
    ret

.runtime_reset_fail:
    xor eax, eax
    ret

; Input EDI = task index.
; EAX = 1 success, 0 invalid.
scheduler_task_dispatch_reset:
    movzx ecx, byte [rel scheduler_task_count]
    cmp edi, ecx
    jae .dispatch_reset_fail
    cmp edi, 4
    jae .dispatch_reset_fail

    lea rdx, [rel scheduler_task_dispatch_counts]
    mov qword [rdx + rdi*8], 0
    mov eax, 1
    ret

.dispatch_reset_fail:
    xor eax, eax
    ret

; Reset runtime and dispatch counters for all four slots.
; EAX = 1 success, 0 invalid task count.
scheduler_metrics_reset_all_tasks:
    movzx ecx, byte [rel scheduler_task_count]
    test ecx, ecx
    jz .reset_all_fail
    cmp ecx, 4
    ja .reset_all_fail

    lea rdx, [rel scheduler_task_runtime_ticks]
    lea r8, [rel scheduler_task_dispatch_counts]
    xor edi, edi

.reset_all_loop:
    mov qword [rdx + rdi*8], 0
    mov qword [r8 + rdi*8], 0
    inc edi
    cmp edi, 4
    jb .reset_all_loop

    mov eax, 1
    ret

.reset_all_fail:
    xor eax, eax
    ret
scheduler_init:
    mov qword [rel scheduler_quantum_ticks], 0
    ; AEGIS_PACKAGE3_FINAL_19_20_V1
    mov dword [rel scheduler_quantum_limit], 10
    lea rdi, [rel scheduler_task_priorities]
    xor eax, eax
    mov ecx, 4
    rep stosd
    mov byte [rel scheduler_active_task], 0
    mov byte [rel scheduler_task_count], 1
    mov byte [rel scheduler_switch_pending], 0

    ; Initialize four Task Control Blocks.
    lea rdi, [rel scheduler_tasks]
    mov ecx, 4
.scheduler_clear:
    mov qword [rdi], 0
    mov qword [rdi+8], 0
    mov qword [rdi+16], 0
    mov qword [rdi+24], 0
    add rdi, 32
    loop .scheduler_clear

    ; Task 0 = RUNNING
    mov qword [rel scheduler_tasks], 2
    mov dword [rel aegis_task_ipc_wait_flags_v50], 0
    mov qword [rel aegis_task_ipc_timeout_v53], 0
    mov qword [rel aegis_task_ipc_timeout_v53+8], 0
    mov qword [rel aegis_task_ipc_timeout_v53+16], 0
    mov qword [rel aegis_task_ipc_timeout_v53+24], 0
    mov dword [rel aegis_task_ipc_wake_reason_v53], 0
    ret

; Called from PIT IRQ0.
; Uses memory operations only; does not clobber general registers.
; AEGIS_PACKAGE3_QUANTUM_TICK_BIND_V1
scheduler_tick:
    inc qword [rel scheduler_quantum_ticks]
    mov eax, [rel scheduler_quantum_limit]
    cmp qword [rel scheduler_quantum_ticks], rax
    jb .scheduler_tick_done

    mov qword [rel scheduler_quantum_ticks], 0

    cmp byte [rel scheduler_task_count], 1
    jbe .scheduler_tick_done

    mov byte [rel scheduler_switch_pending], 1

.scheduler_tick_done:
    call aegis_task_ipc_timeout_tick_v53
    ret

; Select the next READY task using round-robin order.
; Returns selected task index in AL.
; AEGIS_PACKAGE3_ADDRESS_SPACE_BIND_V1
; Input: EDI = task index, RSI = aligned nonzero CR3 physical address.
; Output: EAX = 1 success, 0 invalid input.
task_address_space_bind:
    cmp edi, 4
    jae .task_as_bind_invalid
    test rsi, rsi
    jz .task_as_bind_invalid
    test rsi, 0FFFh
    jnz .task_as_bind_invalid

    lea r8, [rel scheduler_task_cr3]
    mov [r8+rdi*8], rsi
    mov eax, 1
    ret

.task_as_bind_invalid:
    xor eax, eax
    ret

; AEGIS_PACKAGE3_ADDRESS_SPACE_QUERY_V1
; Input: EDI = task index.
; Output: RAX = stored CR3, zero if invalid/unbound.
task_address_space_query:
    cmp edi, 4
    jae .task_as_query_invalid

    lea r8, [rel scheduler_task_cr3]
    mov rax, [r8+rdi*8]
    ret

.task_as_query_invalid:
    xor eax, eax
    ret

; AEGIS_PACKAGE3_ADDRESS_SPACE_CLEAR_V1
; Input: EDI = task index.
; Output: EAX = 1 success, 0 invalid index.
task_address_space_clear:
    cmp edi, 4
    jae .task_as_clear_invalid

    lea r8, [rel scheduler_task_cr3]
    mov qword [r8+rdi*8], 0
    mov eax, 1
    ret

.task_as_clear_invalid:
    xor eax, eax
    ret
scheduler_select_next:
    movzx eax, byte [rel scheduler_active_task]
    movzx ecx, byte [rel scheduler_task_count]
    test ecx, ecx
    jz scheduler_select_no_task

    mov edx, eax
    inc edx
    xor ebx, ebx

scheduler_select_search:
    cmp ebx, ecx
    jae scheduler_select_no_task

    cmp edx, 4
    jb scheduler_select_index_valid
    xor edx, edx

scheduler_select_index_valid:
    mov eax, edx
    shl eax, 5
    lea rsi, [rel scheduler_tasks]
    cmp qword [rsi+rax], 1
    je scheduler_select_found

    inc edx
    inc ebx
    jmp scheduler_select_search

scheduler_select_found:
    mov [rel scheduler_active_task], dl
    mov byte [rel scheduler_switch_pending], 0
    mov eax, edx
    ret

scheduler_select_no_task:
    movzx eax, byte [rel scheduler_active_task]
    ret
; AEGIS_PACKAGE3_SCHEDULER_PRESERVE_V1
; Safe wrapper for kernel callers.
; Returns selected task index in EAX.
; Preserves RBX and RSI.

; AEGIS_PACKAGE3_TASK_STATUS_QUERY_V1
; Input: EDI = task index (0..3)
; Output: EAX = 1 valid, 0 invalid; EDX = task state.

; AEGIS_PACKAGE3_TASK_STATUS_SET_V1
; Input: EDI = task index (0..3), ESI = state (0..4)
; Output: EAX = 1 success, 0 invalid.
; State values: 0 UNUSED, 1 READY, 2 RUNNING,
;               3 BLOCKED, 4 TERMINATED.

; AEGIS_PACKAGE3_TASK_COUNT_API_V1
; scheduler_task_count_set:
; Input: EDI = task count (1..4)
; Output: EAX = 1 success, 0 invalid.
;
; scheduler_task_count_query:
; Output: EAX = valid task count, zero if corrupted.

scheduler_task_count_set:
    cmp edi, 1
    jb .task_count_set_invalid
    cmp edi, 4
    ja .task_count_set_invalid

    mov [rel scheduler_task_count], dil
    mov eax, 1
    ret

.task_count_set_invalid:
    xor eax, eax
    ret

scheduler_task_count_query:
    movzx eax, byte [rel scheduler_task_count]
    cmp eax, 1
    jb .task_count_query_invalid
    cmp eax, 4
    ja .task_count_query_invalid
    ret

.task_count_query_invalid:
    xor eax, eax
    ret
scheduler_task_status_set:
    cmp edi, 4
    jae .task_status_set_invalid
    cmp esi, 4
    ja .task_status_set_invalid

    ; Task zero remains the active boot task.
    test edi, edi
    jz .task_status_set_boot_task

    mov eax, edi
    shl eax, 5
    lea r8, [rel scheduler_tasks]
    mov [r8+rax], rsi
    mov eax, 1
    ret

.task_status_set_boot_task:
    cmp esi, 2
    jne .task_status_set_invalid
    lea r8, [rel scheduler_tasks]
    mov qword [r8], 2
    mov eax, 1
    ret

.task_status_set_invalid:
    xor eax, eax
    ret
scheduler_task_status_query:
    cmp edi, 4
    jae .task_status_query_invalid

    mov eax, edi
    shl eax, 5
    lea r8, [rel scheduler_tasks]
    mov edx, [r8+rax]

    mov eax, 1
    ret

.task_status_query_invalid:
    xor eax, eax
    xor edx, edx
    ret
scheduler_select_next_preserve:
    push rbx
    push rsi
    call scheduler_select_next
    pop rsi
    pop rbx
    ret

; AEGIS_PACKAGE3_TASK_CREATE_V1
; Inputs:
;   RDI = entry address
;   RSI = stack base
;   RDX = stack top
; Returns EAX=1 success, EAX=0 failure.
; TCB layout: state, entry, stack top, stack base.

scheduler_task_create:
    test rdi, rdi
    jz .task_create_invalid

    test rsi, rsi
    jz .task_create_invalid

    cmp rsi, rdx
    jae .task_create_invalid

    test rsi, 0Fh
    jnz .task_create_invalid

    test rdx, 0Fh
    jnz .task_create_invalid

    mov rax, rdx
    sub rax, rsi
    cmp rax, 4096
    jb .task_create_invalid

    movzx ecx, byte [rel scheduler_task_count]
    cmp ecx, 1
    jb .task_create_invalid
    cmp ecx, 4
    jae .task_create_invalid

    mov eax, ecx
    shl eax, 5
    lea r8, [rel scheduler_tasks]

    cmp qword [r8+rax], 0
    jne .task_create_invalid

    mov qword [r8+rax+8], rdi
    mov qword [r8+rax+16], rdx
    mov qword [r8+rax+24], rsi
    mov qword [r8+rax], 1

    inc byte [rel scheduler_task_count]

    mov eax, 1
    ret

.task_create_invalid:
    xor eax, eax
    ret


; AEGIS_PACKAGE3_TASK_QUERY_V1
; Input: EDI = task index.
; Output:
;   EAX = 1 success / 0 failure
;   RBX = entry address
;   RDX = stack base
;   RCX = stack top
;   R9D = task ID (index + 1)

scheduler_task_query:
    cmp edi, 1
    jb .task_query_invalid
    cmp edi, 4
    jae .task_query_invalid

    movzx eax, byte [rel scheduler_task_count]
    cmp edi, eax
    jae .task_query_invalid

    mov eax, edi
    shl eax, 5
    lea r8, [rel scheduler_tasks]

    cmp qword [r8+rax], 1
    jne .task_query_invalid

    mov rbx, [r8+rax+8]
    mov rcx, [r8+rax+16]
    mov rdx, [r8+rax+24]

    lea r9d, [rdi+1]
    mov eax, 1
    ret

.task_query_invalid:
    xor eax, eax
    xor ebx, ebx
    xor ecx, ecx
    xor edx, edx
    xor r9d, r9d
    ret


; AEGIS_PACKAGE3_TASK_STACK_VALIDATE_V1
; Input: EDI = task index.
; Output: EAX = 1 valid, 0 invalid.

scheduler_task_stack_validate:
    cmp edi, 1
    jb .task_stack_invalid
    cmp edi, 4
    jae .task_stack_invalid

    movzx ecx, byte [rel scheduler_task_count]
    cmp edi, ecx
    jae .task_stack_invalid

    mov eax, edi
    shl eax, 5
    lea r8, [rel scheduler_tasks]

    cmp qword [r8+rax], 1
    jne .task_stack_invalid

    mov r9, [r8+rax+24]
    mov r10, [r8+rax+16]

    test r9, r9
    jz .task_stack_invalid

    cmp r9, r10
    jae .task_stack_invalid

    test r9, 0Fh
    jnz .task_stack_invalid

    test r10, 0Fh
    jnz .task_stack_invalid

    sub r10, r9
    cmp r10, 4096
    jb .task_stack_invalid

    mov eax, 1
    ret

.task_stack_invalid:
    xor eax, eax
    ret

; AEGIS_PACKAGE3_TASK_TERMINATE_V1
; Input EDI = task index. Task 0 cannot be terminated.
; Output EAX = 1 success, 0 failure.

scheduler_task_terminate:
    cmp edi, 1
    jb .task_terminate_invalid
    cmp edi, 4
    jae .task_terminate_invalid

    movzx ecx, byte [rel scheduler_task_count]
    cmp edi, ecx
    jae .task_terminate_invalid

    mov eax, edi
    shl eax, 5
    lea r8, [rel scheduler_tasks]

    cmp qword [r8+rax], 0
    je .task_terminate_invalid
    cmp qword [r8+rax], 4
    je .task_terminate_invalid

    mov qword [r8+rax], 4
    mov qword [r8+rax+8], 0
    mov qword [r8+rax+16], 0
    mov qword [r8+rax+24], 0

    mov eax, 1
    ret

.task_terminate_invalid:
    xor eax, eax
    ret


; AEGIS_PACKAGE3_TASK_BLOCK_V1
; Input EDI = task index. Only READY/RUNNING can be blocked.
; Output EAX = 1 success, 0 failure.

scheduler_task_block:
    cmp edi, 1
    jb .task_block_invalid
    cmp edi, 4
    jae .task_block_invalid

    movzx ecx, byte [rel scheduler_task_count]
    cmp edi, ecx
    jae .task_block_invalid

    mov eax, edi
    shl eax, 5
    lea r8, [rel scheduler_tasks]

    cmp qword [r8+rax], 1
    je .task_block_apply
    cmp qword [r8+rax], 2
    jne .task_block_invalid

.task_block_apply:
    mov qword [r8+rax], 3
    mov eax, 1
    ret

.task_block_invalid:
    xor eax, eax
    ret


; AEGIS_PACKAGE3_TASK_UNBLOCK_V1
; Input EDI = task index. Only BLOCKED can be unblocked.
; Output EAX = 1 success, 0 failure.

scheduler_task_unblock:
    cmp edi, 1
    jb .task_unblock_invalid
    cmp edi, 4
    jae .task_unblock_invalid

    movzx ecx, byte [rel scheduler_task_count]
    cmp edi, ecx
    jae .task_unblock_invalid

    mov eax, edi
    shl eax, 5
    lea r8, [rel scheduler_tasks]

    cmp qword [r8+rax], 3
    jne .task_unblock_invalid

    mov qword [r8+rax], 1
    mov eax, 1
    ret

.task_unblock_invalid:
    xor eax, eax
    ret

; AEGIS_PACKAGE3_TASK_PRIORITY_V1
; Input: EDI = task index, ESI = priority (0..15).
; Lower value = higher priority. Task 0 priority is fixed at 0.
; Output: EAX = 1 success, 0 invalid.

scheduler_task_priority_set:
    cmp edi, 4
    jae .task_priority_invalid
    cmp esi, 15
    ja .task_priority_invalid
    test edi, edi
    jz .task_priority_invalid

    mov eax, edi
    shl eax, 5
    lea r8, [rel scheduler_tasks]
    mov eax, edi
    shl eax, 2
    lea r8, [rel scheduler_task_priorities]
    mov [r8+rax], esi
    mov eax, 1
    ret

.task_priority_invalid:
    xor eax, eax
    ret


; AEGIS_PACKAGE3_SCHEDULER_QUANTUM_V1
; Input: EDI = quantum ticks (1..100).
; Output: EAX = 1 success, 0 invalid.

scheduler_quantum_set:
    cmp edi, 1
    jb .scheduler_quantum_invalid
    cmp edi, 100
    ja .scheduler_quantum_invalid

    mov [rel scheduler_quantum_limit], edi
    mov qword [rel scheduler_quantum_ticks], 0
    mov eax, 1
    ret

.scheduler_quantum_invalid:
    xor eax, eax
    ret


; AEGIS_PACKAGE3_PRIORITY_SELECT_V1
; Returns highest-priority READY task index in EAX.
; Lower priority number wins. Equal priority uses first index.
; Returns current active task if no READY task exists.

scheduler_select_priority:
    push r12

    movzx ecx, byte [rel scheduler_task_count]
    cmp ecx, 1
    jb .priority_select_none
    cmp ecx, 4
    ja .priority_select_none

    ; Begin after the currently active task.
    movzx r9d, byte [rel scheduler_active_task]
    inc r9d
    cmp r9d, ecx
    jb .priority_select_start_ok
    xor r9d, r9d

.priority_select_start_ok:
    mov r10d, 0FFFFFFFFh
    mov r11d, 0FFFFFFFFh
    xor r12d, r12d

.priority_select_loop:
    cmp r12d, ecx
    jae .priority_select_done

    ; Check READY state.
    mov eax, r9d
    shl eax, 5
    lea r8, [rel scheduler_tasks]

    cmp qword [r8+rax], 1
    jne .priority_select_next

    ; Read priority using a normal indexed base register.
    mov eax, r9d
    shl eax, 2
    lea r8, [rel scheduler_task_priorities]
    mov edx, [r8+rax]

    ; First equal-priority task wins: scan order is round-robin.
    cmp edx, r10d
    jae .priority_select_next

    mov r10d, edx
    mov r11d, r9d

.priority_select_next:
    inc r9d
    cmp r9d, ecx
    jb .priority_select_no_wrap
    xor r9d, r9d

.priority_select_no_wrap:
    inc r12d
    jmp .priority_select_loop

.priority_select_done:
    cmp r11d, 0FFFFFFFFh
    je .priority_select_none

    mov [rel scheduler_active_task], r11b
    mov byte [rel scheduler_switch_pending], 0
    mov eax, r11d
    pop r12
    ret

.priority_select_none:
    movzx eax, byte [rel scheduler_active_task]
    pop r12
    ret
; AEGIS_PACKAGE3_PRIORITY_STORAGE_FIX_V1
scheduler_task_priorities: times 4 dd 0


; AEGIS_PACKAGE3_STACK_POINTER_VALIDATE_V1
; Input: EDI = task index, RSI = candidate stack pointer.
; Output: EAX = 1 valid, 0 invalid.

scheduler_task_stack_pointer_validate:
    cmp edi, 1
    jb .task_sp_invalid
    cmp edi, 4
    jae .task_sp_invalid
    test rsi, rsi
    jz .task_sp_invalid

    mov eax, edi
    shl eax, 5
    lea r8, [rel scheduler_tasks]

    cmp qword [r8+rax], 1
    jne .task_sp_invalid

    mov r9, [r8+rax+24]
    mov r10, [r8+rax+16]

    cmp rsi, r9
    jbe .task_sp_invalid
    cmp rsi, r10
    ja .task_sp_invalid

    mov eax, 1
    ret

.task_sp_invalid:
    xor eax, eax
    ret

; AEGIS_PACKAGE4_TASKS_01_03_V1
; Driver registry: 8 entries, 16 bytes per entry.
; Register input: EDI=driver ID, ESI=status (1..3), RDX=capabilities.
; Query input: EDI=driver ID.
; Query output: EAX=1 found, EDX=status, RCX=capabilities.

aegis_driver_registry_register:
    test edi, edi
    jz .driver_register_fail
    cmp esi, 1
    jb .driver_register_fail
    cmp esi, 3
    ja .driver_register_fail

    mov r9d, [rel aegis_driver_registry_count]
    cmp r9d, 8
    jae .driver_register_fail

    xor r10d, r10d
    lea r8, [rel aegis_driver_registry]

.driver_register_scan:
    cmp r10d, r9d
    jae .driver_register_insert

    mov eax, r10d
    shl eax, 4
    cmp [r8+rax], edi
    je .driver_register_fail

    inc r10d
    jmp .driver_register_scan

.driver_register_insert:
    mov eax, r9d
    shl eax, 4
    mov [r8+rax], edi
    mov [r8+rax+4], esi
    mov [r8+rax+8], rdx

    inc r9d
    mov [rel aegis_driver_registry_count], r9d

    mov eax, 1
    ret

.driver_register_fail:
    xor eax, eax
    ret


aegis_driver_registry_query:
    test edi, edi
    jz .driver_query_fail

    mov r9d, [rel aegis_driver_registry_count]
    xor r10d, r10d
    lea r8, [rel aegis_driver_registry]

.driver_query_scan:
    cmp r10d, r9d
    jae .driver_query_fail

    mov eax, r10d
    shl eax, 4
    cmp [r8+rax], edi
    je .driver_query_found

    inc r10d
    jmp .driver_query_scan

.driver_query_found:
    mov edx, [r8+rax+4]
    mov rcx, [r8+rax+8]
    mov eax, 1
    ret

.driver_query_fail:
    xor eax, eax
    xor edx, edx
    xor ecx, ecx
    ret


; IRQ routing table: 16 entries, one QWORD handler address each.
; Register input: EDI=IRQ index, RSI=handler address.
; Query input: EDI=IRQ index.
; Query output: RAX=handler address, EDX=1 if registered.

aegis_irq_route_register:
    cmp edi, 15
    ja .irq_register_fail
    test rsi, rsi
    jz .irq_register_fail

    mov eax, edi
    shl eax, 3
    lea r8, [rel aegis_irq_route_table]
    mov [r8+rax], rsi

    mov eax, 1
    ret

.irq_register_fail:
    xor eax, eax
    ret


aegis_irq_route_query:
    cmp edi, 15
    ja .irq_query_fail

    mov eax, edi
    shl eax, 3
    lea r8, [rel aegis_irq_route_table]
    mov rax, [r8+rax]

    test rax, rax
    jz .irq_query_fail

    mov edx, 1
    ret

.irq_query_fail:
    xor eax, eax
    xor edx, edx
    ret


; Block I/O request validation.
; Input: RDI=LBA, ESI=sector count, EDX=operation (0 read, 1 write),
;        RCX=buffer address.
; Output: EAX=1 valid, EAX=0 invalid.
; This validates requests; it does not perform physical disk I/O.

aegis_block_io_validate:
    test esi, esi
    jz .block_io_invalid
    cmp esi, 128
    ja .block_io_invalid

    cmp edx, 1
    ja .block_io_invalid

    test rcx, rcx
    jz .block_io_invalid

    test rcx, 511
    jnz .block_io_invalid

    mov r8, rdi
    mov eax, esi
    add r8, rax
    jc .block_io_invalid

    mov eax, 1
    ret

.block_io_invalid:
    xor eax, eax
    ret


align 8
aegis_driver_registry_count: dd 0
aegis_driver_registry: times 8*16 db 0

align 8
aegis_irq_route_table: times 16 dq 0

; AEGIS_PACKAGE4_TASKS_04_08_V2

; TASK 4: Mask legacy PIC IRQ.
; Input EDI=IRQ 0..15. Output EAX=1/0.

aegis_pic_irq_mask:
    cmp edi, 15
    ja .pic_mask_fail

    cmp edi, 8
    jae .pic_mask_slave

    mov ecx, edi
    mov dx, 021h
    in al, dx
    mov ah, 1
    shl ah, cl
    or al, ah
    out dx, al
    mov eax, 1
    ret

.pic_mask_slave:
    sub edi, 8
    mov ecx, edi
    mov dx, 0A1h
    in al, dx
    mov ah, 1
    shl ah, cl
    or al, ah
    out dx, al
    mov eax, 1
    ret

.pic_mask_fail:
    xor eax, eax
    ret


; TASK 5: Unmask legacy PIC IRQ.
; Input EDI=IRQ 0..15. Output EAX=1/0.

aegis_pic_irq_unmask:
    cmp edi, 15
    ja .pic_unmask_fail

    cmp edi, 8
    jae .pic_unmask_slave

    mov ecx, edi
    mov dx, 021h
    in al, dx
    mov ah, 1
    shl ah, cl
    not ah
    and al, ah
    out dx, al
    mov eax, 1
    ret

.pic_unmask_slave:
    sub edi, 8
    mov ecx, edi

    ; Enable cascade IRQ2 on master PIC.
    mov dx, 021h
    in al, dx
    and al, 0FBh
    out dx, al

    mov dx, 0A1h
    in al, dx
    mov ah, 1
    shl ah, cl
    not ah
    and al, ah
    out dx, al

    mov eax, 1
    ret

.pic_unmask_fail:
    xor eax, eax
    ret


; TASK 6: Send PIC EOI.
; Input EDI=IRQ 0..15. Output EAX=1/0.

aegis_pic_send_eoi:
    cmp edi, 15
    ja .pic_eoi_fail

    cmp edi, 8
    jb .pic_eoi_master

    mov dx, 0A0h
    mov al, 020h
    out dx, al

.pic_eoi_master:
    mov dx, 020h
    mov al, 020h
    out dx, al
    mov eax, 1
    ret

.pic_eoi_fail:
    xor eax, eax
    ret


; TASK 7: Remove driver registry entry.
; Input EDI=driver ID. Output EAX=1/0.

aegis_driver_registry_unregister:
    test edi, edi
    jz .driver_unregister_fail

    mov r9d, [rel aegis_driver_registry_count]
    xor r10d, r10d
    lea r8, [rel aegis_driver_registry]

.driver_unregister_find:
    cmp r10d, r9d
    jae .driver_unregister_fail

    mov eax, r10d
    shl eax, 4
    cmp [r8+rax], edi
    je .driver_unregister_compact

    inc r10d
    jmp .driver_unregister_find

.driver_unregister_compact:
    mov r11d, r10d
    inc r11d

.driver_unregister_shift:
    cmp r11d, r9d
    jae .driver_unregister_clear_last

    mov eax, r11d
    shl eax, 4

    ; Copy ID and status together.
    mov edx, [r8+rax]
    mov [r8+rax-16], edx

    ; Copy capability field.
    mov rdx, [r8+rax+8]
    mov [r8+rax-8], rdx

    inc r11d
    jmp .driver_unregister_shift

.driver_unregister_clear_last:
    dec r9d
    mov eax, r9d
    shl eax, 4
    mov qword [r8+rax], 0
    mov qword [r8+rax+8], 0
    mov [rel aegis_driver_registry_count], r9d

    mov eax, 1
    ret

.driver_unregister_fail:
    xor eax, eax
    ret


; TASK 8: Validate 32-byte block I/O descriptor.
; RDI=descriptor, ESI=available bytes.
; +0 LBA QWORD, +8 count DWORD, +12 operation DWORD,
; +16 buffer QWORD, +24 reserved QWORD.
; EAX=1 valid, 0 invalid.

aegis_block_io_descriptor_validate:
    test rdi, rdi
    jz .block_desc_invalid

    cmp esi, 32
    jb .block_desc_invalid

    mov r8, [rdi]
    mov r9d, [rdi+8]
    mov r10d, [rdi+12]
    mov r11, [rdi+16]

    test r9d, r9d
    jz .block_desc_invalid

    cmp r9d, 128
    ja .block_desc_invalid

    cmp r10d, 1
    ja .block_desc_invalid

    test r11, r11
    jz .block_desc_invalid

    test r11, 511
    jnz .block_desc_invalid

    cmp qword [rdi+24], 0
    jne .block_desc_invalid

    mov eax, r9d
    add r8, rax
    jc .block_desc_invalid

    mov eax, 1
    ret

.block_desc_invalid:
    xor eax, eax
    ret

; AEGIS_PACKAGE4_TASKS_09_13_V1

; TASK 9:
; Input EDI=driver ID, ESI=new status (1..3).
; Output EAX=1 updated, 0 failed.

aegis_driver_registry_status_set:
    test edi, edi
    jz .driver_status_set_fail

    cmp esi, 1
    jb .driver_status_set_fail
    cmp esi, 3
    ja .driver_status_set_fail

    mov r9d, [rel aegis_driver_registry_count]
    xor r10d, r10d
    lea r8, [rel aegis_driver_registry]

.driver_status_set_loop:
    cmp r10d, r9d
    jae .driver_status_set_fail

    mov eax, r10d
    shl eax, 4

    cmp [r8+rax], edi
    je .driver_status_set_found

    inc r10d
    jmp .driver_status_set_loop

.driver_status_set_found:
    mov [r8+rax+4], esi
    mov eax, 1
    ret

.driver_status_set_fail:
    xor eax, eax
    ret


; TASK 10:
; Input EDI=registry index.
; Output EAX=1 found, EDX=driver ID, ECX=status,
; R8=capabilities.

aegis_driver_registry_query_index:
    mov r9d, [rel aegis_driver_registry_count]
    cmp edi, r9d
    jae .driver_index_query_fail

    mov eax, edi
    shl eax, 4
    lea r9, [rel aegis_driver_registry]

    mov edx, [r9+rax]
    mov ecx, [r9+rax+4]
    mov r8, [r9+rax+8]

    mov eax, 1
    ret

.driver_index_query_fail:
    xor eax, eax
    xor edx, edx
    xor ecx, ecx
    xor r8d, r8d
    ret


; TASK 11:
; Clear every driver registry entry.
; Output EAX=1.

aegis_driver_registry_clear:
    lea rdi, [rel aegis_driver_registry]
    xor eax, eax
    mov ecx, 16
    rep stosq

    mov dword [rel aegis_driver_registry_count], 0

    mov eax, 1
    ret


; TASK 12:
; Input EDI=IRQ index 0..15.
; Output EAX=1 cleared, 0 invalid.

aegis_irq_route_unregister:
    cmp edi, 15
    ja .irq_unregister_fail

    mov eax, edi
    shl eax, 3
    lea r8, [rel aegis_irq_route_table]

    cmp qword [r8+rax], 0
    je .irq_unregister_fail

    mov qword [r8+rax], 0

    mov eax, 1
    ret

.irq_unregister_fail:
    xor eax, eax
    ret


; TASK 13:
; Validate LBA range against device capacity.
; Input RDI=start LBA, RSI=sector count, RDX=device capacity.
; Output EAX=1 valid, 0 invalid.
; Range is [LBA, LBA+count).

aegis_block_io_lba_range_validate:
    test rsi, rsi
    jz .lba_range_invalid

    cmp rsi, 128
    ja .lba_range_invalid

    test rdx, rdx
    jz .lba_range_invalid

    cmp rdi, rdx
    jae .lba_range_invalid

    mov r8, rdx
    sub r8, rdi
    cmp rsi, r8
    ja .lba_range_invalid

    mov eax, 1
    ret

.lba_range_invalid:
    xor eax, eax
    ret

; AEGIS_PACKAGE4_TASKS_14_18_V1
; Fixed-size ring queue: 16 entries, 32 bytes each.
; Caller must not invoke queue operations concurrently from
; multiple CPUs. Interrupt exclusion protects single-CPU access.

; TASK 14: Initialize block I/O request queue.
; Output EAX=1.

aegis_block_io_queue_init:
    mov dword [rel aegis_block_io_queue_head], 0
    mov dword [rel aegis_block_io_queue_tail], 0
    mov dword [rel aegis_block_io_queue_count], 0

    lea rdi, [rel aegis_block_io_queue]
    xor eax, eax
    mov ecx, 64
    rep stosq

    mov eax, 1
    ret


; TASK 15: Submit a validated 32-byte descriptor.
; Input RDI=descriptor pointer, ESI=available bytes.
; Output EAX=1 queued, 0 rejected.

aegis_block_io_queue_submit:
    push r12
    push r13

    mov r12, rdi
    mov r13d, esi

    call aegis_block_io_descriptor_validate
    test eax, eax
    jz .io_submit_fail

    pushfq
    cli

    cmp dword [rel aegis_block_io_queue_count], 16
    jae .io_submit_full

    mov eax, [rel aegis_block_io_queue_tail]
    and eax, 15
    shl eax, 5

    lea rdi, [rel aegis_block_io_queue]
    add rdi, rax
    mov rsi, r12
    mov ecx, 4
    rep movsq

    mov eax, [rel aegis_block_io_queue_tail]
    inc eax
    and eax, 15
    mov [rel aegis_block_io_queue_tail], eax

    inc dword [rel aegis_block_io_queue_count]

    popfq
    mov eax, 1
    pop r13
    pop r12
    ret

.io_submit_full:
    popfq

.io_submit_fail:
    xor eax, eax
    pop r13
    pop r12
    ret


; TASK 16: Remove oldest descriptor from queue.
; Input RDI=output buffer, ESI=capacity (minimum 32).
; Output EAX=1 dequeued, 0 empty/invalid.

aegis_block_io_queue_receive:
    test rdi, rdi
    jz .io_receive_fail

    cmp esi, 32
    jb .io_receive_fail

    push r12
    mov r12, rdi

    pushfq
    cli

    cmp dword [rel aegis_block_io_queue_count], 0
    je .io_receive_empty

    mov eax, [rel aegis_block_io_queue_head]
    and eax, 15
    shl eax, 5

    lea rsi, [rel aegis_block_io_queue]
    add rsi, rax
    mov rdi, r12
    mov ecx, 4
    rep movsq

    mov eax, [rel aegis_block_io_queue_head]
    inc eax
    and eax, 15
    mov [rel aegis_block_io_queue_head], eax

    dec dword [rel aegis_block_io_queue_count]

    popfq
    mov eax, 1
    pop r12
    ret

.io_receive_empty:
    popfq
    pop r12

.io_receive_fail:
    xor eax, eax
    ret


; TASK 17: Query queue state.
; Output EAX=count, EDX=head, ECX=tail.

aegis_block_io_queue_query:
    pushfq
    cli

    mov eax, [rel aegis_block_io_queue_count]
    mov edx, [rel aegis_block_io_queue_head]
    mov ecx, [rel aegis_block_io_queue_tail]

    popfq
    ret


; TASK 18: Check driver capabilities.
; Input EDI=driver ID, RSI=required capability mask.
; Output EAX=1 if all requested bits exist, otherwise 0.

aegis_driver_capability_check:
    test edi, edi
    jz .driver_capability_fail

    mov r9d, [rel aegis_driver_registry_count]
    xor r10d, r10d
    lea r8, [rel aegis_driver_registry]

.driver_capability_scan:
    cmp r10d, r9d
    jae .driver_capability_fail

    mov eax, r10d
    shl eax, 4

    cmp [r8+rax], edi
    je .driver_capability_found

    inc r10d
    jmp .driver_capability_scan

.driver_capability_found:
    mov rdx, [r8+rax+8]
    and rdx, rsi
    cmp rdx, rsi
    jne .driver_capability_fail

    mov eax, 1
    ret

.driver_capability_fail:
    xor eax, eax
    ret


align 8
aegis_block_io_queue_head: dd 0
aegis_block_io_queue_tail: dd 0
aegis_block_io_queue_count: dd 0
aegis_block_io_queue_reserved: dd 0
aegis_block_io_queue: times 16*4 dq 0

; AEGIS_PACKAGE4_TASKS_19_20_V1

; TASK 19: VFS path validator.
; Input: RDI=path pointer, RSI=path length.
; Output: EAX=1 valid, EAX=0 invalid.
; Maximum path length: 255 bytes.
; Rejects traversal components and unsafe characters.

aegis_vfs_path_validate:
    test rdi, rdi
    jz .vfs_path_invalid

    test rsi, rsi
    jz .vfs_path_invalid

    cmp rsi, 255
    ja .vfs_path_invalid

    mov r8, rdi
    mov r9d, esi
    xor r10d, r10d
    xor r11d, r11d
    xor edx, edx

.vfs_path_loop:
    cmp r10d, r9d
    jae .vfs_path_end

    mov al, [r8+r10]

    cmp al, '/'
    je .vfs_path_separator

    cmp al, 0x21
    jb .vfs_path_invalid

    cmp al, 0x7E
    ja .vfs_path_invalid

    cmp al, 0x3A
    je .vfs_path_invalid
    cmp al, 0x5C
    je .vfs_path_invalid
    cmp al, 0x2A
    je .vfs_path_invalid
    cmp al, 0x3F
    je .vfs_path_invalid
    cmp al, 0x22
    je .vfs_path_invalid
    cmp al, 0x3C
    je .vfs_path_invalid
    cmp al, 0x3E
    je .vfs_path_invalid
    cmp al, 0x7C
    je .vfs_path_invalid

    test r11d, r11d
    jnz .vfs_path_char_continue

    movzx edx, al

.vfs_path_char_continue:
    inc r11d
    inc r10d
    jmp .vfs_path_loop

.vfs_path_separator:
    test r10d, r10d
    jz .vfs_path_leading_separator

    test r11d, r11d
    jz .vfs_path_invalid

    cmp r11d, 1
    jne .vfs_path_check_double_dot

    cmp edx, 0x2E
    je .vfs_path_invalid

    jmp .vfs_path_reset_segment

.vfs_path_check_double_dot:
    cmp r11d, 2
    jne .vfs_path_reset_segment

    cmp edx, 0x2E
    jne .vfs_path_reset_segment

    cmp byte [r8+r10-1], 0x2E
    je .vfs_path_invalid

.vfs_path_reset_segment:
    xor r11d, r11d
    xor edx, edx
    inc r10d
    jmp .vfs_path_loop

.vfs_path_leading_separator:
    inc r10d
    jmp .vfs_path_loop

.vfs_path_end:
    test r11d, r11d
    jnz .vfs_path_final_segment

    ; Permit the root path "/" only.
    cmp r9d, 1
    jne .vfs_path_invalid

    cmp byte [r8], '/'
    jne .vfs_path_invalid

    jmp .vfs_path_valid

.vfs_path_final_segment:
    cmp r11d, 1
    jne .vfs_path_final_double_dot

    cmp edx, 0x2E
    je .vfs_path_invalid

    jmp .vfs_path_valid

.vfs_path_final_double_dot:
    cmp r11d, 2
    jne .vfs_path_valid

    cmp edx, 0x2E
    jne .vfs_path_valid

    cmp byte [r8+r10-1], 0x2E
    je .vfs_path_invalid

.vfs_path_valid:
    mov eax, 1
    ret

.vfs_path_invalid:
    xor eax, eax
    ret


; TASK 20: Generation-tagged VFS handle table.
; 32 slots, 16 bytes per slot:
; +0 DWORD active state
; +4 DWORD generation
; +8 QWORD object pointer
;
; Handle format:
; upper 16 bits = generation
; lower 16 bits = slot index + 1


; Allocate handle.
; Input RDI=nonzero object pointer.
; Output EAX=encoded handle, zero on failure.

aegis_vfs_handle_allocate:
    test rdi, rdi
    jz .vfs_handle_alloc_fail

    mov r10, rdi
    xor r9d, r9d
    lea r8, [rel aegis_vfs_handle_table]

.vfs_handle_alloc_scan:
    cmp r9d, 32
    jae .vfs_handle_alloc_fail

    mov eax, r9d
    shl eax, 4
    lea r11, [r8+rax]

    cmp dword [r11], 0
    je .vfs_handle_alloc_found

    inc r9d
    jmp .vfs_handle_alloc_scan

.vfs_handle_alloc_found:
    inc dword [r11+4]
    jnz .vfs_handle_alloc_generation_ready

    inc dword [r11+4]

.vfs_handle_alloc_generation_ready:
    mov dword [r11], 1
    mov [r11+8], r10

    mov eax, [r11+4]
    shl eax, 16

    mov ecx, r9d
    inc ecx
    or eax, ecx
    ret

.vfs_handle_alloc_fail:
    xor eax, eax
    ret


; Release handle.
; Input EDI=encoded handle.
; Output EAX=1 success, 0 invalid/stale handle.

aegis_vfs_handle_release:
    mov r9d, edi
    mov ecx, edi
    and ecx, 0xFFFF

    test ecx, ecx
    jz .vfs_handle_release_fail

    cmp ecx, 32
    ja .vfs_handle_release_fail

    dec ecx
    shr r9d, 16

    mov eax, ecx
    shl eax, 4

    lea r8, [rel aegis_vfs_handle_table]
    add r8, rax

    cmp dword [r8], 1
    jne .vfs_handle_release_fail

    cmp [r8+4], r9d
    jne .vfs_handle_release_fail

    mov dword [r8], 0
    mov qword [r8+8], 0

    mov eax, 1
    ret

.vfs_handle_release_fail:
    xor eax, eax
    ret


; Resolve handle.
; Input EDI=encoded handle.
; Output RAX=object pointer, EDX=1 success.
; Failure: RAX=0, EDX=0.

aegis_vfs_handle_resolve:
    mov r9d, edi
    mov ecx, edi
    and ecx, 0xFFFF

    test ecx, ecx
    jz .vfs_handle_resolve_fail

    cmp ecx, 32
    ja .vfs_handle_resolve_fail

    dec ecx
    shr r9d, 16

    mov eax, ecx
    shl eax, 4

    lea r8, [rel aegis_vfs_handle_table]
    add r8, rax

    cmp dword [r8], 1
    jne .vfs_handle_resolve_fail

    cmp [r8+4], r9d
    jne .vfs_handle_resolve_fail

    mov rax, [r8+8]
    mov edx, 1
    ret

.vfs_handle_resolve_fail:
    xor eax, eax
    xor edx, edx
    ret


align 16
aegis_vfs_handle_table:
    times 32*2 dq 0

; AEGIS_PACKAGE5_TASKS_01_05_V1

; TASK 1: Initialize kernel AI security policy runtime.
; Output EAX=1.

aegis_ai_policy_runtime_init:
    pushfq
    cli

    mov dword [rel aegis_ai_policy_initialized], 0
    mov dword [rel aegis_ai_policy_last_score], 0
    mov dword [rel aegis_ai_policy_last_decision], 0

    mov dword [rel aegis_ai_event_head], 0
    mov dword [rel aegis_ai_event_tail], 0
    mov dword [rel aegis_ai_event_count], 0

    lea rdi, [rel aegis_ai_event_queue]
    xor eax, eax
    mov ecx, 32
    rep stosq

    mov dword [rel aegis_ai_policy_initialized], 1

    popfq
    mov eax, 1
    ret


; TASK 2: Calculate deterministic feature-weight score.
; Input EDI=8-bit feature mask.
; Output EAX=score 0..100.
; This is a policy score, NOT a calibrated probability.

aegis_ai_policy_score_features:
    cmp edi, 255
    ja .ai_score_invalid

    push r12
    push r13

    mov r12d, edi
    xor r13d, r13d
    xor r10d, r10d

    lea r8, [rel aegis_ai_feature_weights]

.ai_score_loop:
    cmp r10d, 8
    jae .ai_score_done

    bt r12d, r10d
    jnc .ai_score_next

    movzx eax, byte [r8+r10]
    add r13d, eax

.ai_score_next:
    inc r10d
    jmp .ai_score_loop

.ai_score_done:
    cmp r13d, 100
    jbe .ai_score_store
    mov r13d, 100

.ai_score_store:
    mov [rel aegis_ai_policy_last_score], r13d
    mov eax, r13d

    pop r13
    pop r12
    ret

.ai_score_invalid:
    xor eax, eax
    ret


; TASK 3: Convert policy score into security decision.
; Input EDI=score 0..100.
; Output EAX:
; 0=CLEAR, 1=MONITOR, 2=WARNING, 3=CRITICAL.

aegis_ai_policy_decide:
    cmp edi, 100
    ja .ai_decision_invalid

    xor eax, eax

    cmp edi, 25
    jb .ai_decision_store

    mov eax, 1
    cmp edi, 50
    jb .ai_decision_store

    mov eax, 2
    cmp edi, 75
    jb .ai_decision_store

    mov eax, 3

.ai_decision_store:
    mov [rel aegis_ai_policy_last_decision], eax
    ret

.ai_decision_invalid:
    xor eax, eax
    ret


; TASK 4: Submit a security event to the 16-entry ring buffer.
; Input:
; EDI=source ID (nonzero)
; ESI=severity (0..3)
; EDX=policy score (0..100)
; ECX=feature mask (0..255)
; Output EAX=1 success, 0 rejected/full.

aegis_ai_event_submit:
    test edi, edi
    jz .ai_event_submit_fail

    cmp esi, 3
    ja .ai_event_submit_fail

    cmp edx, 100
    ja .ai_event_submit_fail

    cmp ecx, 255
    ja .ai_event_submit_fail

    cmp dword [rel aegis_ai_policy_initialized], 1
    jne .ai_event_submit_fail

    mov r10d, edi
    mov r11d, esi
    mov r12d, edx
    mov r13d, ecx

    pushfq
    cli

    cmp dword [rel aegis_ai_event_count], 16
    jae .ai_event_submit_full

    mov eax, [rel aegis_ai_event_tail]
    and eax, 15
    shl eax, 4

    lea r8, [rel aegis_ai_event_queue]
    add r8, rax

    mov [r8], r10d
    mov [r8+4], r11d
    mov [r8+8], r12d
    mov [r8+12], r13d

    mov eax, [rel aegis_ai_event_tail]
    inc eax
    and eax, 15
    mov [rel aegis_ai_event_tail], eax

    inc dword [rel aegis_ai_event_count]
    inc qword [rel aegis_ai_event_total_submitted]

    popfq
    mov eax, 1
    ret

.ai_event_submit_full:
    popfq

.ai_event_submit_fail:
    xor eax, eax
    ret


; TASK 5: Query AI policy and event queue state.
; Output:
; EAX=initialized
; EDX=last policy score
; ECX=last decision
; R8D=event count
; R9D=event queue capacity

aegis_ai_security_status_query:
    pushfq
    cli

    mov eax, [rel aegis_ai_policy_initialized]
    mov edx, [rel aegis_ai_policy_last_score]
    mov ecx, [rel aegis_ai_policy_last_decision]
    mov r8d, [rel aegis_ai_event_count]
    mov r9d, 16

    popfq
    ret


align 8
aegis_ai_policy_initialized: dd 0
aegis_ai_policy_last_score: dd 0
aegis_ai_policy_last_decision: dd 0

; Feature weights total 100.
aegis_ai_feature_weights:
    db 8, 12, 14, 16, 10, 12, 14, 14

align 16
aegis_ai_event_head: dd 0
aegis_ai_event_tail: dd 0
aegis_ai_event_count: dd 0
aegis_ai_event_reserved: dd 0

; 16 events x 16 bytes:
; source, severity, score, feature mask.
aegis_ai_event_queue:
    times 16*2 dq 0

; AEGIS_PACKAGE5_TASKS_06_10_V1

; TASK 6: Read oldest security event.
; Input RDI=output buffer, ESI=capacity >=16.
; Output EAX=1 success, 0 empty/invalid.
; Record: source, severity, score, feature mask.

aegis_ai_event_receive:
    test rdi, rdi
    jz .ai_receive_fail

    cmp esi, 16
    jb .ai_receive_fail

    push r12
    mov r12, rdi

    pushfq
    cli

    cmp dword [rel aegis_ai_event_count], 0
    je .ai_receive_empty

    mov eax, [rel aegis_ai_event_head]
    and eax, 15
    shl eax, 4

    lea rsi, [rel aegis_ai_event_queue]
    add rsi, rax

    mov rdi, r12
    mov ecx, 2
    rep movsq

    mov eax, [rel aegis_ai_event_head]
    inc eax
    and eax, 15
    mov [rel aegis_ai_event_head], eax

    dec dword [rel aegis_ai_event_count]

    popfq
    mov eax, 1
    pop r12
    ret

.ai_receive_empty:
    popfq
    pop r12

.ai_receive_fail:
    xor eax, eax
    ret


; TASK 7: Clear security event queue.
; Output EAX=1.

aegis_ai_event_queue_clear:
    pushfq
    cli

    mov dword [rel aegis_ai_event_head], 0
    mov dword [rel aegis_ai_event_tail], 0
    mov dword [rel aegis_ai_event_count], 0

    lea rdi, [rel aegis_ai_event_queue]
    xor eax, eax
    mov ecx, 32
    rep stosq

    popfq
    mov eax, 1
    ret


; TASK 8: Record a policy decision and enqueue its event.
; Input:
; EDI=source ID
; ESI=severity 0..3
; EDX=score 0..100
; ECX=feature mask 0..255
; Output EAX=1 success, 0 failure.
; Last decision is updated only if enqueue succeeds.

aegis_ai_security_decision_record:
    cmp edx, 100
    ja .ai_record_fail

    push r12
    push r13
    push r14

    mov r12d, edx
    mov r13d, ecx

    call aegis_ai_event_submit
    test eax, eax
    jz .ai_record_fail_restore

    mov edi, r12d
    call aegis_ai_policy_decide

    mov eax, 1

    pop r14
    pop r13
    pop r12
    ret

.ai_record_fail_restore:
    xor eax, eax
    pop r14
    pop r13
    pop r12
    ret

.ai_record_fail:
    xor eax, eax
    ret


; TASK 9: Query kernel threat adapter feature state.
; Input RDI=output buffer, ESI=capacity >=40.
; Calls existing kernel adapter query.
; Output EAX=adapter result.

aegis_ai_threat_state_query:
    test rdi, rdi
    jz .ai_threat_query_fail

    cmp esi, 40
    jb .ai_threat_query_fail

    call aegis_threat_kernel_query
    ret

.ai_threat_query_fail:
    xor eax, eax
    ret


; TASK 10: Validate AI runtime readiness.
; Output:
; EAX=1 ready, 0 not ready.
; EDX=event count.
; ECX=policy initialized state.

aegis_ai_runtime_ready:
    pushfq
    cli

    mov ecx, [rel aegis_ai_policy_initialized]
    mov edx, [rel aegis_ai_event_count]

    cmp ecx, 1
    jne .ai_runtime_not_ready

    cmp edx, 16
    ja .ai_runtime_not_ready

    mov eax, 1
    popfq
    ret

.ai_runtime_not_ready:
    xor eax, eax
    popfq
    ret

; AEGIS_PACKAGE5_TASKS_11_15_V1

; TASK 11: Peek oldest event without removing it.
; Input RDI=output buffer, ESI=capacity >=16.
; Output EAX=1 success, 0 empty/invalid.

aegis_ai_event_peek:
    test rdi, rdi
    jz .ai_peek_fail

    cmp esi, 16
    jb .ai_peek_fail

    push r12
    mov r12, rdi

    pushfq
    cli

    cmp dword [rel aegis_ai_event_count], 0
    je .ai_peek_empty

    mov eax, [rel aegis_ai_event_head]
    and eax, 15
    shl eax, 4

    lea rsi, [rel aegis_ai_event_queue]
    add rsi, rax
    mov rdi, r12
    mov ecx, 2
    rep movsq

    popfq
    mov eax, 1
    pop r12
    ret

.ai_peek_empty:
    popfq
    pop r12

.ai_peek_fail:
    xor eax, eax
    ret


; TASK 12: Update one feature weight.
; Input EDI=feature index 0..7, ESI=weight 0..100.
; Output EAX=1 success, 0 invalid.

aegis_ai_feature_weight_set:
    cmp edi, 7
    ja .ai_weight_set_fail

    cmp esi, 100
    ja .ai_weight_set_fail

    lea r8, [rel aegis_ai_feature_weights]
    mov [r8+rdi], sil

    mov eax, 1
    ret

.ai_weight_set_fail:
    xor eax, eax
    ret


; TASK 13: Read one feature weight.
; Input EDI=feature index 0..7.
; Output EAX=weight, or -1 if invalid.

aegis_ai_feature_weight_get:
    cmp edi, 7
    ja .ai_weight_get_fail

    lea r8, [rel aegis_ai_feature_weights]
    movzx eax, byte [r8+rdi]
    ret

.ai_weight_get_fail:
    mov eax, -1
    ret


; TASK 14: Export a consistent AI policy snapshot.
; Input RDI=output buffer, ESI=capacity >=32.
; Output EAX=1 success, 0 invalid.
; Snapshot: 8 DWORDs:
; initialized, last score, last decision,
; event count, event head, event tail,
; feature count, maximum score.

aegis_ai_policy_snapshot:
    test rdi, rdi
    jz .ai_snapshot_fail

    cmp esi, 32
    jb .ai_snapshot_fail

    push r12
    mov r12, rdi

    pushfq
    cli

    mov eax, [rel aegis_ai_policy_initialized]
    mov [r12], eax

    mov eax, [rel aegis_ai_policy_last_score]
    mov [r12+4], eax

    mov eax, [rel aegis_ai_policy_last_decision]
    mov [r12+8], eax

    mov eax, [rel aegis_ai_event_count]
    mov [r12+12], eax

    mov eax, [rel aegis_ai_event_head]
    mov [r12+16], eax

    mov eax, [rel aegis_ai_event_tail]
    mov [r12+20], eax

    mov dword [r12+24], 8
    mov dword [r12+28], 100

    popfq
    mov eax, 1
    pop r12
    ret

.ai_snapshot_fail:
    xor eax, eax
    ret


; TASK 15: Combined feature scoring and policy decision.
; Input EDI=feature mask 0..255.
; Output:
; EAX=policy score 0..100
; EDX=decision 0..3
; Invalid mask returns EAX=0, EDX=0.

aegis_ai_evaluate_features:
    cmp edi, 255
    ja .ai_evaluate_fail

    push r12
    push r13

    mov r12d, edi

    call aegis_ai_policy_score_features
    mov r13d, eax

    mov edi, r13d
    call aegis_ai_policy_decide

    mov edx, eax
    mov eax, r13d

    pop r13
    pop r12
    ret

.ai_evaluate_fail:
    xor eax, eax
    xor edx, edx
    ret

; AEGIS_PACKAGE5_TASKS_16_20_V1

; TASK 16: Stop AI policy runtime.
; Clears queued events and marks runtime inactive.
; Output EAX=1.

aegis_ai_policy_runtime_shutdown:
    pushfq
    cli

    mov dword [rel aegis_ai_event_head], 0
    mov dword [rel aegis_ai_event_tail], 0
    mov dword [rel aegis_ai_event_count], 0
    mov dword [rel aegis_ai_policy_initialized], 0

    lea rdi, [rel aegis_ai_event_queue]
    xor eax, eax
    mov ecx, 32
    rep stosq

    popfq
    mov eax, 1
    ret


; TASK 17: Validate all policy weights.
; Input: none.
; Output EAX=1 valid, 0 invalid.
; Sum must be exactly 100.

aegis_ai_policy_weights_validate:
    xor r10d, r10d
    xor r11d, r11d
    lea r8, [rel aegis_ai_feature_weights]

.ai_weights_validate_loop:
    cmp r10d, 8
    jae .ai_weights_validate_done

    movzx eax, byte [r8+r10]
    cmp eax, 100
    ja .ai_weights_validate_fail

    add r11d, eax
    inc r10d
    jmp .ai_weights_validate_loop

.ai_weights_validate_done:
    cmp r11d, 100
    jne .ai_weights_validate_fail

    mov eax, 1
    ret

.ai_weights_validate_fail:
    xor eax, eax
    ret


; TASK 18: Query event queue statistics.
; Output:
; EAX=current count
; EDX=capacity
; ECX=available slots
; R8D=total submitted counter.

aegis_ai_event_statistics:
    pushfq
    cli

    mov eax, [rel aegis_ai_event_count]
    mov edx, 16
    mov ecx, edx
    sub ecx, eax
    mov r8d, [rel aegis_ai_event_total_submitted]

    popfq
    ret


; TASK 19: Unified AI service initialization.
; Initializes policy runtime and validates weights.
; Output EAX=1 success, 0 failure.

aegis_ai_security_service_init:
    call aegis_ai_policy_runtime_init
    test eax, eax
    jz .ai_service_init_fail

    call aegis_ai_policy_weights_validate
    test eax, eax
    jz .ai_service_init_fail

    mov dword [rel aegis_ai_service_state], 1

    mov eax, 1
    ret

.ai_service_init_fail:
    mov dword [rel aegis_ai_service_state], 0
    xor eax, eax
    ret


; TASK 20: Unified AI service status and threat adapter query.
; Input RDI=40-byte threat state output buffer, ESI=capacity.
; Output:
; EAX=1 success, 0 failure
; EDX=AI service state
; ECX=event count
;
; This exposes the existing threat adapter state.
; It does not invoke the statistical classifier.

aegis_ai_security_service_status:
    test rdi, rdi
    jz .ai_service_status_fail

    cmp esi, 40
    jb .ai_service_status_fail

    cmp dword [rel aegis_ai_service_state], 1
    jne .ai_service_status_fail

    push r12
    push r13

    mov r12, rdi
    mov r13d, esi

    call aegis_threat_kernel_query
    test eax, eax
    jz .ai_service_status_restore_fail

    mov edx, [rel aegis_ai_service_state]
    mov ecx, [rel aegis_ai_event_count]

    pop r13
    pop r12
    mov eax, 1
    ret

.ai_service_status_restore_fail:
    pop r13
    pop r12

.ai_service_status_fail:
    xor eax, eax
    xor edx, edx
    xor ecx, ecx
    ret


align 8
aegis_ai_service_state: dd 0
aegis_ai_event_total_submitted: dq 0

; AEGIS_PACKAGE6_TASKS_01_05_V1

; TASK 1-4: Unified V100 service initialization.
; Initializes block queue and AI security service.
; VFS handle table is statically allocated and zero-initialized.

aegis_v100_service_integrate:
    push rbx
    push r12

    mov dword [rel aegis_v100_integration_status], 0
    mov dword [rel aegis_v100_integration_errors], 0

    call aegis_block_io_queue_init
    test eax, eax
    jz .v100_block_queue_error

    mov dword [rel aegis_v100_block_queue_ready], 1

    call aegis_ai_security_service_init
    test eax, eax
    jz .v100_ai_service_error

    mov dword [rel aegis_v100_ai_service_ready], 1

    ; Confirm all VFS handle slots begin inactive.
    lea rsi, [rel aegis_vfs_handle_table]
    mov ecx, 32

.v100_vfs_check:
    cmp dword [rsi], 0
    jne .v100_vfs_error
    add rsi, 16
    loop .v100_vfs_check

    mov dword [rel aegis_v100_vfs_ready], 1
    mov dword [rel aegis_v100_integration_status], 1

    xor eax, eax
    jmp .v100_integrate_done

.v100_block_queue_error:
    mov dword [rel aegis_v100_integration_errors], 1
    mov eax, 1
    jmp .v100_integrate_fail

.v100_ai_service_error:
    mov dword [rel aegis_v100_integration_errors], 2
    mov eax, 2
    jmp .v100_integrate_fail

.v100_vfs_error:
    mov dword [rel aegis_v100_integration_errors], 3
    mov eax, 3

.v100_integrate_fail:
    mov dword [rel aegis_v100_integration_status], 0

.v100_integrate_done:
    pop r12
    pop rbx
    ret


; TASK 5: Query V100 integration state.
; Output:
; EAX=overall status
; EDX=error code
; ECX=AI service ready
; R8D=block queue ready
; R9D=VFS ready

aegis_v100_integration_query:
    mov eax, [rel aegis_v100_integration_status]
    mov edx, [rel aegis_v100_integration_errors]
    mov ecx, [rel aegis_v100_ai_service_ready]
    mov r8d, [rel aegis_v100_block_queue_ready]
    mov r9d, [rel aegis_v100_vfs_ready]
    ret


align 8
aegis_v100_integration_status: dd 0
aegis_v100_integration_errors: dd 0
aegis_v100_ai_service_ready: dd 0
aegis_v100_block_queue_ready: dd 0
aegis_v100_vfs_ready: dd 0

; AEGIS_PACKAGE6_TASKS_06_10_V1

; TASK 6: Validate integrated V100 service dependencies.
; Output EAX=1 valid, EAX=0 invalid.
; EDX=first failing dependency:
; 1=integration, 2=AI, 3=block queue, 4=VFS, 5=weights.

aegis_v100_dependency_validate:
    cmp dword [rel aegis_v100_integration_status], 1
    jne .v100_dep_integration_fail

    cmp dword [rel aegis_v100_ai_service_ready], 1
    jne .v100_dep_ai_fail

    cmp dword [rel aegis_v100_block_queue_ready], 1
    jne .v100_dep_block_fail

    cmp dword [rel aegis_v100_vfs_ready], 1
    jne .v100_dep_vfs_fail

    call aegis_ai_policy_weights_validate
    test eax, eax
    jz .v100_dep_weights_fail

    xor edx, edx
    mov eax, 1
    ret

.v100_dep_integration_fail:
    mov edx, 1
    jmp .v100_dep_fail

.v100_dep_ai_fail:
    mov edx, 2
    jmp .v100_dep_fail

.v100_dep_block_fail:
    mov edx, 3
    jmp .v100_dep_fail

.v100_dep_vfs_fail:
    mov edx, 4
    jmp .v100_dep_fail

.v100_dep_weights_fail:
    mov edx, 5

.v100_dep_fail:
    xor eax, eax
    ret


; TASK 7: Record startup audit result.
; Output EAX=1 passed, 0 failed.
; EDX=error code.

aegis_v100_startup_audit:
    call aegis_v100_dependency_validate

    mov [rel aegis_v100_audit_error], edx
    mov [rel aegis_v100_audit_result], eax

    test eax, eax
    jz .v100_audit_failed

    mov dword [rel aegis_v100_boot_phase], 2
    ret

.v100_audit_failed:
    call aegis_v100_startup_recover
    ret


; TASK 8: Query V100 subsystem capability bitmap.
; Output EAX:
; bit 0 = AI service ready
; bit 1 = block I/O queue ready
; bit 2 = VFS ready
; bit 3 = startup audit passed

aegis_v100_capability_bitmap:
    xor eax, eax

    cmp dword [rel aegis_v100_ai_service_ready], 1
    jne .v100_bitmap_block

    or eax, 1

.v100_bitmap_block:
    cmp dword [rel aegis_v100_block_queue_ready], 1
    jne .v100_bitmap_vfs

    or eax, 2

.v100_bitmap_vfs:
    cmp dword [rel aegis_v100_vfs_ready], 1
    jne .v100_bitmap_audit

    or eax, 4

.v100_bitmap_audit:
    cmp dword [rel aegis_v100_audit_result], 1
    jne .v100_bitmap_done

    or eax, 8

.v100_bitmap_done:
    ret


; TASK 9: Export final startup diagnostic snapshot.
; Input RDI=buffer, ESI=capacity >=24.
; Six DWORD fields:
; integration, AI, block queue, VFS, audit result, audit error.
; Output EAX=1 success, 0 invalid buffer.

aegis_v100_startup_snapshot:
    test rdi, rdi
    jz .v100_snapshot_fail

    cmp esi, 24
    jb .v100_snapshot_fail

    push r12
    mov r12, rdi

    pushfq
    cli

    mov eax, [rel aegis_v100_integration_status]
    mov [r12], eax

    mov eax, [rel aegis_v100_ai_service_ready]
    mov [r12+4], eax

    mov eax, [rel aegis_v100_block_queue_ready]
    mov [r12+8], eax

    mov eax, [rel aegis_v100_vfs_ready]
    mov [r12+12], eax

    mov eax, [rel aegis_v100_audit_result]
    mov [r12+16], eax

    mov eax, [rel aegis_v100_audit_error]
    mov [r12+20], eax

    popfq
    pop r12

    mov eax, 1
    ret

.v100_snapshot_fail:
    xor eax, eax
    ret


; TASK 10: Query final V100 boot phase.
; Output EAX=phase:
; 0=not audited or audit failed
; 2=service dependency audit passed.

aegis_v100_boot_phase_query:
    mov eax, [rel aegis_v100_boot_phase]
    ret


align 8
aegis_v100_audit_result: dd 0
aegis_v100_audit_error: dd 0
aegis_v100_boot_phase: dd 0

; AEGIS_PACKAGE6_TASKS_11_15_V1

; TASK 11: Startup failure recovery.
; Disable partially initialized V100 services.

aegis_v100_startup_recover:
    push rbx
    mov ebx, edx

    call aegis_ai_policy_runtime_shutdown

    mov dword [rel aegis_v100_ai_service_ready], 0
    mov dword [rel aegis_v100_block_queue_ready], 0
    mov dword [rel aegis_v100_vfs_ready], 0
    mov dword [rel aegis_v100_integration_status], 0
    mov dword [rel aegis_v100_audit_result], 0
    mov dword [rel aegis_v100_boot_phase], 0

    mov [rel aegis_v100_audit_error], ebx

    pop rbx
    xor eax, eax
    ret


; TASK 12: Explicit integration status reset.
; Does not erase the diagnostic error code.

aegis_v100_integration_reset:
    push rbx

    mov dword [rel aegis_v100_integration_status], 0
    mov dword [rel aegis_v100_ai_service_ready], 0
    mov dword [rel aegis_v100_block_queue_ready], 0
    mov dword [rel aegis_v100_vfs_ready], 0
    mov dword [rel aegis_v100_audit_result], 0
    mov dword [rel aegis_v100_boot_phase], 0

    pop rbx
    mov eax, 1
    ret


; TASK 13: Diagnostic error query.
; Output EAX=last startup error code.

aegis_v100_startup_error_query:
    mov eax, [rel aegis_v100_audit_error]
    ret


; TASK 14: Combined readiness query.
; Output EAX=1 only if integration and audit both passed.

aegis_v100_readiness_query:
    cmp dword [rel aegis_v100_integration_status], 1
    jne .v100_readiness_no

    cmp dword [rel aegis_v100_audit_result], 1
    jne .v100_readiness_no

    cmp dword [rel aegis_v100_boot_phase], 2
    jne .v100_readiness_no

    mov eax, 1
    ret

.v100_readiness_no:
    xor eax, eax
    ret


; TASK 15: Final V100 status word.
; Bit 0 integration
; Bit 1 AI
; Bit 2 block queue
; Bit 3 VFS
; Bit 4 audit passed
; Bit 5 fully ready

aegis_v100_status_word:
    xor eax, eax

    cmp dword [rel aegis_v100_integration_status], 1
    jne .v100_status_ai
    or eax, 1

.v100_status_ai:
    cmp dword [rel aegis_v100_ai_service_ready], 1
    jne .v100_status_block
    or eax, 2

.v100_status_block:
    cmp dword [rel aegis_v100_block_queue_ready], 1
    jne .v100_status_vfs
    or eax, 4

.v100_status_vfs:
    cmp dword [rel aegis_v100_vfs_ready], 1
    jne .v100_status_audit
    or eax, 8

.v100_status_audit:
    cmp dword [rel aegis_v100_audit_result], 1
    jne .v100_status_ready
    or eax, 16

.v100_status_ready:
    call aegis_v100_readiness_query
    test eax, eax
    jz .v100_status_done

    ; Preserve the accumulated status bits.
    ; All five lower readiness bits are now set.
    mov eax, 63

.v100_status_done:
    ret
pit_irq0_handler:
    push rax
    push rdx

    inc qword [rel system_ticks]
    call scheduler_tick

    ; Send EOI to master PIC
    mov al, 0x20
    out 0x20, al

    pop rdx
    pop rax
    iretq
keyboard_irq_handler:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push rbp
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15

    ; Read scan code from PS/2 data port
    in al, 0x60

    ; Calculate next queue position
    mov bl, [rel keyboard_head]
    mov cl, bl
    inc cl
    and cl, 63

    ; Drop input if queue is full
    cmp cl, [rel keyboard_tail]
    je .keyboard_irq_done

    movzx ebx, bl
    lea rsi, [rel keyboard_buffer]
    mov [rsi+rbx], al
    mov [rel keyboard_head], cl

.keyboard_irq_done:
    ; End of interrupt
    mov al, 0x20
    out 0x20, al

    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rbp
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    pop rbx
    pop rax
    iretq

kernel_message:
    db 'AEGIS AI OS - 64 BIT KERNEL STARTED', 13, 0

welcome_message:
    db 'KEYBOARD DRIVER: POLLING MODE', 13, 0

prompt:
    db 'AEGIS> ', 0

help_message:
    db 'COMMANDS: help | info | clear | version | cpu | mem', 13, 0

info_message:
    db 'AEGIS 64-BIT ASSEMBLY KERNEL', 13, 0

version_message:
    db 'AEGIS AI OS VERSION 0.1', 13, 0



cpu_label:
    db 'CPU VENDOR: ', 0

cpu_vendor:
    times 13 db 0
cpu_max_leaf:
    dd 0
cpu_feature_label:
    db 'SSE2: ', 0

sse2_yes:
    db 'SUPPORTED', 13, 0

sse2_no:
    db 'NOT SUPPORTED', 13, 0

mem_label:
    db 'MEMORY: ', 0

mem_message:
    db 'MEMORY: FIRST 1 GiB IDENTITY-MAPPED', 13, 0

unknown_message:
    db 'UNKNOWN COMMAND. TYPE help.', 13, 0

cmd_help:
    db 'help', 0

cmd_info:
    db 'info', 0

cmd_clear:
    db 'clear', 0

cmd_version:
    db 'version', 0

cmd_cpu:
    db 'cpu', 0

cmd_mem:
    db 'mem', 0

; Scheduler state
scheduler_quantum_ticks:
scheduler_quantum_limit: dd 10
    dq 0
scheduler_active_task:
    db 0
scheduler_task_count:
    db 1
scheduler_switch_pending:
    db 0
align 16

; TCB layout: state, saved_rsp, saved_rip, quantum
; Four entries, 32 bytes each.
; AEGIS_PACKAGE3_ADDRESS_SPACE_V1
; Separate CR3 storage: four task address spaces.
; TCB layout remains unchanged (32 bytes per task).
scheduler_task_cr3:
    times 4 dq 0
scheduler_tasks:
    times 4*32 db 0
align 16
task_stacks:
    times 4*4096 db 0

align 16
task_contexts:
    times 4*160 db 0
system_ticks:
    dq 0

keyboard_buffer:
    times 64 db 0
keyboard_head:
    db 0
keyboard_tail:
    db 0

align 16
idt:
    times 256 dq 0, 0
idt_end:

idt_descriptor:
    dw idt_end - idt - 1
    dq idt

exception_message: db 'AEGIS CPU EXCEPTION - SYSTEM HALTED', 0
command_buffer:
    times 64 db 0

scancode_table:
    db 0,0,'1','2','3','4','5','6','7','8','9','0','-','=',8,0
    db 'q','w','e','r','t','y','u',0,'o','p','[',']',13,0,'a','s'
    db 'd','f','g','h','j','k','l',0,'i',96,0,92,'z','x','c','v'
    db 'b','n','m',',','.','/',0,'*',0,' ',0,0,0,0,0,0
    times 64 db 0


; ============================================================
; AEGIS ASSEMBLY AI ENGINE - Q16.16 NUMERIC CORE
; ============================================================

aegis_ai_q16_add:
    mov rax, rdi
    add rax, rsi
    ret

aegis_ai_q16_sub:
    mov rax, rdi
    sub rax, rsi
    ret

aegis_ai_q16_mul:
    mov rax, rdi
    imul rsi
    shrd rax, rdx, 16
    ret

aegis_ai_q16_div:
    test rsi, rsi
    jz .division_zero
    mov rax, rdi
    cqo
    shld rdx, rax, 16
    shl rax, 16
    idiv rsi
    ret
.division_zero:
    xor eax, eax
    ret

aegis_ai_relu_q16:
    test rdi, rdi
    js .relu_zero
    mov rax, rdi
    ret
.relu_zero:
    xor eax, eax
    ret

aegis_ai_leaky_relu_q16:
    mov rax, rdi
    test rax, rax
    jns .leaky_done
    sar rax, 3
.leaky_done:
    ret

aegis_ai_hard_tanh_q16:
    mov rax, 65536
    cmp rdi, rax
    jg .tanh_positive
    neg rax
    cmp rdi, rax
    jl .tanh_negative
    mov rax, rdi
    ret
.tanh_positive:
    mov rax, 65536
    ret
.tanh_negative:
    mov rax, -65536
    ret

aegis_ai_sigmoid_linear_q16:
    mov rax, 262144
    cmp rdi, rax
    jg .sigmoid_positive
    neg rax
    cmp rdi, rax
    jl .sigmoid_negative
    mov rax, rdi
    sar rax, 3
    add rax, 32768
    ret
.sigmoid_positive:
    mov rax, 65536
    ret
.sigmoid_negative:
    xor eax, eax
    ret

; RDI=array A, RSI=array B, RDX=count
aegis_ai_vector_dot_q16:
    xor r9d, r9d
    mov r11, rdx
    test r11, r11
    jz .dot_done
.dot_loop:
    mov rax, [rdi]
    mov r10, [rsi]
    imul r10
    shrd rax, rdx, 16
    add r9, rax
    add rdi, 8
    add rsi, 8
    dec r11
    jnz .dot_loop
.dot_done:
    mov rax, r9
    ret

; ============================================================
; END AEGIS ASSEMBLY AI NUMERIC CORE
; ============================================================

; ============================================================
; AEGIS AI - MODEL MEMORY AND DENSE NEURAL LAYER
; ============================================================

; Model descriptor:
; +0  qword magic
; +8  dword input_count
; +12 dword neuron_count
; +16 qword weights pointer
; +24 qword biases pointer

aegis_ai_model_validate:
    test rdi, rdi
    jz .model_invalid

    mov rax, 0x4145474953414931
    cmp [rdi], rax
    jne .model_invalid

    mov eax, [rdi+8]
    test eax, eax
    jz .model_invalid
    cmp eax, 256
    ja .model_invalid

    mov eax, [rdi+12]
    test eax, eax
    jz .model_invalid
    cmp eax, 256
    ja .model_invalid

    cmp qword [rdi+16], 0
    je .model_invalid
    cmp qword [rdi+24], 0
    je .model_invalid

    mov eax, 1
    ret

.model_invalid:
    xor eax, eax
    ret

; Dense ReLU layer
; RDI = input vector pointer
; RSI = row-major weights pointer
; RDX = bias vector pointer
; RCX = output vector pointer
; R8  = neuron count
; R9  = input count
; All elements are signed Q16.16 qwords.
;
; Returns EAX=1 on completion, EAX=0 for invalid sizes.

aegis_ai_dense_relu_q16:
    test r8, r8
    jz .dense_invalid
    test r9, r9
    jz .dense_invalid

    cmp r8, 256
    ja .dense_invalid
    cmp r9, 256
    ja .dense_invalid

    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    mov rbx, r8
    mov r10, r9

.dense_neuron_loop:
    xor r9d, r9d
    mov r8, r10
    mov rdi, r12

.dense_input_loop:
    mov rax, [rdi]
    imul qword [r13]
    shrd rax, rdx, 16
    add r9, rax

    add rdi, 8
    add r13, 8
    dec r8
    jnz .dense_input_loop

    add r9, [r14]
    test r9, r9
    js .dense_relu_zero

    mov [r15], r9
    jmp .dense_neuron_done

.dense_relu_zero:
    mov qword [r15], 0

.dense_neuron_done:
    add r14, 8
    add r15, 8
    dec rbx
    jnz .dense_neuron_loop

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx

    mov eax, 1
    ret

.dense_invalid:
    xor eax, eax
    ret

; Forward propagation entry point.
; Uses the Dense ReLU layer calling convention.
aegis_ai_forward_q16:
    jmp aegis_ai_dense_relu_q16

; ============================================================
; DEMONSTRATION MODEL STORAGE
; Q16.16 values: 1.0 = 65536, 0.5 = 32768
; ============================================================

align 8

aegis_ai_model_descriptor:
    dq 0x4145474953414931
    dd 4
    dd 4
    dq aegis_ai_demo_weights
    dq aegis_ai_demo_biases

aegis_ai_demo_weights:
    dq 65536, 0,     0,     0
    dq 0,     65536, 0,     0
    dq 0,     0,     65536, 0
    dq 0,     0,     0,     65536

aegis_ai_demo_biases:
    dq 0, 0, 0, 0

; ============================================================
; END AEGIS AI DENSE LAYER
; ============================================================

; ============================================================
; AEGIS AI ENGINE RUNTIME CONTROL
; ============================================================

; EAX = 1 success, 0 failure
aegis_ai_engine_init:
    mov byte [rel aegis_ai_engine_state], 0
    mov rdi, aegis_ai_model_descriptor
    call aegis_ai_model_validate
    test eax, eax
    jz .ai_init_failed

    mov byte [rel aegis_ai_engine_state], 1
    mov eax, 1
    ret

.ai_init_failed:
    mov byte [rel aegis_ai_engine_state], 0xFF
    xor eax, eax
    ret

; Runs identity-model inference using the demo 4x4 weights.
; Expected output equals input exactly.
; EAX = 1 success, 0 failure
aegis_ai_engine_self_test:
    push rbx

    call aegis_ai_engine_init
    test eax, eax
    jz .ai_test_failed

    mov rdi, aegis_ai_test_input
    mov rsi, aegis_ai_demo_weights
    mov rdx, aegis_ai_demo_biases
    mov rcx, aegis_ai_test_output
    mov r8d, 4
    mov r9d, 4
    call aegis_ai_forward_q16

    test eax, eax
    jz .ai_test_failed

    xor ebx, ebx

.ai_test_compare:
    mov rax, [aegis_ai_test_input + rbx*8]
    cmp rax, [aegis_ai_test_output + rbx*8]
    jne .ai_test_failed

    inc ebx
    cmp ebx, 4
    jb .ai_test_compare

    mov byte [rel aegis_ai_engine_state], 2
    mov eax, 1
    pop rbx
    ret

.ai_test_failed:
    mov byte [rel aegis_ai_engine_state], 0xFF
    xor eax, eax
    pop rbx
    ret

; EAX = current engine state
; 0=not initialized, 1=initialized, 2=self-test passed, FF=failure
aegis_ai_engine_status:
    movzx eax, byte [rel aegis_ai_engine_state]
    ret

align 8
aegis_ai_engine_state:
    db 0

align 8
aegis_ai_test_input:
    dq 65536, 131072, 196608, 262144

aegis_ai_test_output:
    times 4 dq 0

; ============================================================
; END AEGIS AI RUNTIME CONTROL
; ============================================================

; ============================================================
; AEGIS AI LEARNING PRIMITIVES - Q16.16
; ============================================================

; Mean Squared Error
; RDI = expected qword array
; RSI = predicted qword array
; RDX = element count
; RAX = average squared error in Q16.16
; RAX = 0 for count zero
aegis_ai_mse_q16:
    test rdx, rdx
    jz .mse_zero

    mov r8, rdx
    xor r9d, r9d

.mse_loop:
    mov rax, [rdi]
    sub rax, [rsi]
    imul rax
    shrd rax, rdx, 16
    add r9, rax

    add rdi, 8
    add rsi, 8
    dec r8
    jnz .mse_loop

    mov rax, r9
    xor edx, edx
    div qword [rel aegis_ai_mse_divisor]
    ret

.mse_zero:
    xor eax, eax
    ret

; SGD weight update
; RDI = weights pointer
; RSI = gradients pointer
; RDX = number of weights
; RCX = learning rate Q16.16
; weights[i] -= gradients[i] * learning_rate
; Returns EAX=1, or 0 if count is zero.
aegis_ai_sgd_update_q16:
    test rdx, rdx
    jz .sgd_invalid

    cmp rdx, 4096
    ja .sgd_invalid

    mov r8, rdx
    mov r9, rcx

.sgd_loop:
    mov rax, [rsi]
    imul r9
    shrd rax, rdx, 16
    sub qword [rdi], rax

    add rdi, 8
    add rsi, 8
    dec r8
    jnz .sgd_loop

    mov eax, 1
    ret

.sgd_invalid:
    xor eax, eax
    ret

; Clamp model weights
; RDI = weights pointer
; RSI = element count
; RDX = minimum signed Q16.16
; RCX = maximum signed Q16.16
; Returns EAX=1 on success, 0 for invalid input.
aegis_ai_weights_clamp_q16:
    test rsi, rsi
    jz .clamp_invalid

    cmp rsi, 4096
    ja .clamp_invalid

    cmp rdx, rcx
    jg .clamp_invalid

    mov r8, rsi
    mov r9, rdx
    mov r10, rcx

.clamp_loop:
    mov rax, [rdi]

    cmp rax, r9
    jge .clamp_check_max
    mov rax, r9
    jmp .clamp_store

.clamp_check_max:
    cmp rax, r10
    jle .clamp_store
    mov rax, r10

.clamp_store:
    mov [rdi], rax
    add rdi, 8
    dec r8
    jnz .clamp_loop

    mov eax, 1
    ret

.clamp_invalid:
    xor eax, eax
    ret

align 8
aegis_ai_mse_divisor:
    dq 1

; ============================================================
; END AEGIS AI LEARNING PRIMITIVES
; ============================================================

; ============================================================
; AEGIS AI TRAINING CORE - CORRECTED Q16.16
; ============================================================

; Average Mean Squared Error
; RDI = expected qword array
; RSI = predicted qword array
; RDX = element count (1..4096)
; RAX = average squared error Q16.16
; Returns zero for invalid count.
aegis_ai_mse_q16_average:
    test rdx, rdx
    jz .mse_avg_invalid
    cmp rdx, 4096
    ja .mse_avg_invalid

    mov r8, rdx
    mov r10, rdx
    xor r9d, r9d

.mse_avg_loop:
    mov rax, [rdi]
    sub rax, [rsi]
    imul rax
    shrd rax, rdx, 16
    add r9, rax

    add rdi, 8
    add rsi, 8
    dec r8
    jnz .mse_avg_loop

    mov rax, r9
    xor edx, edx
    div r10
    ret

.mse_avg_invalid:
    xor eax, eax
    ret

; Clip gradient array in place
; RDI = gradient pointer
; RSI = element count
; RDX = minimum Q16.16
; RCX = maximum Q16.16
; EAX = 1 success, 0 invalid input
aegis_ai_gradient_clip_q16:
    test rsi, rsi
    jz .gradient_clip_invalid
    cmp rsi, 4096
    ja .gradient_clip_invalid
    cmp rdx, rcx
    jg .gradient_clip_invalid

    mov r8, rsi
    mov r9, rdx
    mov r10, rcx

.gradient_clip_loop:
    mov rax, [rdi]
    cmp rax, r9
    jge .gradient_check_max
    mov rax, r9
    jmp .gradient_store

.gradient_check_max:
    cmp rax, r10
    jle .gradient_store
    mov rax, r10

.gradient_store:
    mov [rdi], rax
    add rdi, 8
    dec r8
    jnz .gradient_clip_loop

    mov eax, 1
    ret

.gradient_clip_invalid:
    xor eax, eax
    ret

; Combined training step
; RDI = weights pointer
; RSI = gradients pointer
; RDX = element count
; RCX = learning rate Q16.16
; R8  = minimum weight Q16.16
; R9  = maximum weight Q16.16
; Performs: weights -= gradients * learning_rate
; Then clamps weights to [minimum, maximum].
; EAX = 1 success, 0 failure.
aegis_ai_training_step_q16:
    test rdx, rdx
    jz .training_invalid
    cmp rdx, 4096
    ja .training_invalid
    cmp r8, r9
    jg .training_invalid

    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    mov rbx, r8
    mov r11, r9

    call aegis_ai_sgd_update_q16
    test eax, eax
    jz .training_failed

    mov rdi, r12
    mov rsi, r14
    mov rdx, rbx
    mov rcx, r11
    call aegis_ai_weights_clamp_q16
    test eax, eax
    jz .training_failed

    mov eax, 1
    jmp .training_exit

.training_failed:
    xor eax, eax

.training_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.training_invalid:
    xor eax, eax
    ret

; ============================================================
; END AEGIS AI TRAINING CORE
; ============================================================

; ============================================================
; AEGIS AI DATASET AND EVALUATION CORE
; ============================================================

; Dataset descriptor:
; +0  qword magic
; +8  dword sample_count
; +12 dword input_count
; +16 dword target_count
; +20 dword reserved
; +24 qword inputs pointer
; +32 qword targets pointer
;
; Inputs and targets are contiguous signed Q16.16 qwords.
; RDI = descriptor pointer
; EAX = 1 valid, 0 invalid

aegis_ai_dataset_validate:
    test rdi, rdi
    jz .dataset_invalid

    mov rax, 0x4145474953445331
    cmp [rdi], rax
    jne .dataset_invalid

    mov eax, [rdi+8]
    test eax, eax
    jz .dataset_invalid
    cmp eax, 1000000
    ja .dataset_invalid

    mov eax, [rdi+12]
    test eax, eax
    jz .dataset_invalid
    cmp eax, 256
    ja .dataset_invalid

    mov eax, [rdi+16]
    test eax, eax
    jz .dataset_invalid
    cmp eax, 256
    ja .dataset_invalid

    cmp qword [rdi+24], 0
    je .dataset_invalid
    cmp qword [rdi+32], 0
    je .dataset_invalid

    mov eax, 1
    ret

.dataset_invalid:
    xor eax, eax
    ret

; Select the index of the highest signed Q16.16 score.
; RDI = score array pointer
; RSI = number of scores (1..256)
; EAX = index of maximum score
; EDX = 1 success, 0 invalid
aegis_ai_argmax_q16:
    test rdi, rdi
    jz .argmax_invalid
    test rsi, rsi
    jz .argmax_invalid
    cmp rsi, 256
    ja .argmax_invalid

    mov r8, rdi
    mov r9, rsi
    mov r10, [r8]
    xor ecx, ecx
    xor ebx, ebx

.argmax_loop:
    cmp [r8], r10
    jle .argmax_next
    mov r10, [r8]
    mov ebx, ecx

.argmax_next:
    add r8, 8
    inc ecx
    dec r9
    jnz .argmax_loop

    mov eax, ebx
    mov edx, 1
    ret

.argmax_invalid:
    xor eax, eax
    xor edx, edx
    ret

; Classification accuracy in percent, integer 0..100.
; RDI = predicted class byte array
; RSI = expected class byte array
; RDX = number of samples (1..1,000,000)
; EAX = accuracy percentage
; EDX = 1 success, 0 invalid
aegis_ai_accuracy_percent:
    test rdi, rdi
    jz .accuracy_invalid
    test rsi, rsi
    jz .accuracy_invalid
    test rdx, rdx
    jz .accuracy_invalid
    cmp rdx, 1000000
    ja .accuracy_invalid

    mov r8, rdx
    mov r9, rdx
    xor r10d, r10d

.accuracy_loop:
    mov al, [rdi]
    cmp al, [rsi]
    jne .accuracy_next
    inc r10

.accuracy_next:
    inc rdi
    inc rsi
    dec r8
    jnz .accuracy_loop

    mov rax, r10
    imul rax, 100
    xor edx, edx
    div r9
    mov edx, 1
    ret

.accuracy_invalid:
    xor eax, eax
    xor edx, edx
    ret

; ============================================================
; DEMONSTRATION DATASET
; ============================================================

align 8

aegis_ai_dataset_descriptor:
    dq 0x4145474953445331
    dd 4
    dd 4
    dd 4
    dd 0
    dq aegis_ai_dataset_inputs
    dq aegis_ai_dataset_targets

aegis_ai_dataset_inputs:
    dq 65536, 0, 0, 0
    dq 0, 65536, 0, 0
    dq 0, 0, 65536, 0
    dq 0, 0, 0, 65536

aegis_ai_dataset_targets:
    dq 65536, 0, 0, 0
    dq 0, 65536, 0, 0
    dq 0, 0, 65536, 0
    dq 0, 0, 0, 65536

; ============================================================
; END AEGIS AI DATASET AND EVALUATION CORE
; ============================================================

; ============================================================
; AEGIS AI NUMERIC SAFETY EXTENSIONS
; ============================================================

; ABI-safe wrapper for argmax.
; RDI = scores pointer, RSI = count
; Returns EAX = index, EDX = status.
; Preserves RBX even if the underlying routine modifies it.

aegis_ai_argmax_q16_safe:
    push rbx
    call aegis_ai_argmax_q16
    pop rbx
    ret

; Saturating signed Q16.16 addition.
; RDI = first operand, RSI = second operand
; RAX = saturated result

aegis_ai_q16_add_sat:
    mov rax, rdi
    add rax, rsi
    jno .add_sat_done

    test rdi, rdi
    js .add_sat_min

    mov rax, 0x7FFFFFFFFFFFFFFF
    ret

.add_sat_min:
    mov rax, 0x8000000000000000

.add_sat_done:
    ret

; Saturating signed Q16.16 subtraction.
; RDI = first operand, RSI = second operand
; RAX = saturated result

aegis_ai_q16_sub_sat:
    mov rax, rdi
    sub rax, rsi
    jno .sub_sat_done

    test rdi, rdi
    js .sub_sat_min

    mov rax, 0x7FFFFFFFFFFFFFFF
    ret

.sub_sat_min:
    mov rax, 0x8000000000000000

.sub_sat_done:
    ret

; ============================================================
; END NUMERIC SAFETY EXTENSIONS
; ============================================================

; ============================================================
; AEGIS AI TRAINING GUARD ROUTINES
; ============================================================

; Absolute difference for signed Q16.16 values.
; RDI = first value, RSI = second value
; RAX = absolute difference, saturated to INT64_MAX.

aegis_ai_q16_abs_diff:
    mov rax, rdi
    sub rax, rsi
    jo .abs_diff_saturate
    test rax, rax
    jns .abs_diff_done
    neg rax
    jo .abs_diff_saturate
    ret

.abs_diff_saturate:
    mov rax, 0x7FFFFFFFFFFFFFFF

.abs_diff_done:
    ret

; Learning-rate validation.
; RDI = signed Q16.16 learning rate
; Accepts values in (0, 1.0].
; EAX = 1 valid, 0 invalid.

aegis_ai_learning_rate_validate:
    test rdi, rdi
    jle .lr_invalid
    cmp rdi, 65536
    ja .lr_invalid
    mov eax, 1
    ret

.lr_invalid:
    xor eax, eax
    ret

; Maximum absolute gradient component (infinity norm).
; RDI = pointer to signed Q16.16 gradient array
; RSI = element count, range 1..4096
; RAX = maximum absolute component
; EDX = 1 success, 0 invalid
;
; This is the infinity norm, not the L2 Euclidean norm.

aegis_ai_gradient_max_abs_q16:
    test rdi, rdi
    jz .grad_max_invalid
    test rsi, rsi
    jz .grad_max_invalid
    cmp rsi, 4096
    ja .grad_max_invalid

    mov r8, rsi
    xor r9d, r9d

.grad_max_loop:
    mov r10, [rdi]
    test r10, r10
    jns .grad_max_compare

    neg r10
    jno .grad_max_compare
    mov r10, 0x7FFFFFFFFFFFFFFF

.grad_max_compare:
    cmp r10, r9
    jbe .grad_max_next
    mov r9, r10

.grad_max_next:
    add rdi, 8
    dec r8
    jnz .grad_max_loop

    mov rax, r9
    mov edx, 1
    ret

.grad_max_invalid:
    xor eax, eax
    xor edx, edx
    ret

; ============================================================
; END AEGIS AI TRAINING GUARDS
; ============================================================

; ============================================================
; AEGIS AI MODEL PARAMETER MANAGEMENT
; ============================================================

; Zero Q16.16 model parameters.
; RDI = destination pointer
; RSI = element count, range 1..65536
; EAX = 1 success, 0 invalid

aegis_ai_weights_zero_q16:
    test rdi, rdi
    jz .zero_invalid
    test rsi, rsi
    jz .zero_invalid
    cmp rsi, 65536
    ja .zero_invalid

    xor eax, eax
    mov rcx, rsi
    rep stosq
    mov eax, 1
    ret

.zero_invalid:
    xor eax, eax
    ret

; Copy Q16.16 model parameters.
; RDI = destination
; RSI = source
; RDX = element count, range 1..65536
; EAX = 1 success, 0 invalid
;
; Supports overlapping ranges through backward copy when needed.

aegis_ai_weights_copy_q16:
    test rdi, rdi
    jz .copy_invalid
    test rsi, rsi
    jz .copy_invalid
    test rdx, rdx
    jz .copy_invalid
    cmp rdx, 65536
    ja .copy_invalid

    cmp rdi, rsi
    je .copy_success

    mov rcx, rdx
    shl rcx, 3
    jc .copy_invalid

    lea r8, [rsi+rcx]
    cmp rdi, rsi
    jbe .copy_forward

    cmp rdi, r8
    jae .copy_forward

    lea rdi, [rdi+rcx-8]
    lea rsi, [rsi+rcx-8]
    mov rcx, rdx
    std
    rep movsq
    cld
    jmp .copy_success

.copy_forward:
    mov rcx, rdx
    cld
    rep movsq

.copy_success:
    mov eax, 1
    ret

.copy_invalid:
    cld
    xor eax, eax
    ret

; Calculate total parameter count.
; RDI = weight count
; RSI = bias count
; Returns RAX = total, RDX = 1 success / 0 overflow

aegis_ai_model_parameter_count:
    mov rax, rdi
    add rax, rsi
    jc .param_count_invalid

    mov edx, 1
    ret

.param_count_invalid:
    xor eax, eax
    xor edx, edx
    ret

; ============================================================
; END MODEL PARAMETER MANAGEMENT
; ============================================================

; ============================================================
; AEGIS AI DETERMINISTIC MODEL INITIALIZATION
; ============================================================

; Xorshift64* pseudo-random generator.
; RDI = pointer to 64-bit state
; RAX = generated 64-bit value
; A zero state is replaced with a nonzero fallback seed.

aegis_ai_xorshift64:
    mov rax, [rdi]
    test rax, rax
    jnz .rng_state_ready

    mov rax, 0x9E3779B97F4A7C15

.rng_state_ready:
    mov rcx, rax
    shr rcx, 12
    xor rax, rcx

    mov rcx, rax
    shl rcx, 25
    xor rax, rcx

    mov rcx, rax
    shr rcx, 27
    xor rax, rcx

    mov [rdi], rax

    mov rdx, 0x2545F4914F6CDD1D
    imul rax, rdx
    ret

; Initialize Q16.16 weights with deterministic values.
; RDI = destination qword array
; RSI = element count, range 1..65536
; RDX = pointer to PRNG state
; Each initialized value is in approximately [-0.5, +0.5).
; EAX = 1 success, 0 invalid.

aegis_ai_weights_init_q16:
    test rdi, rdi
    jz .weight_init_invalid
    test rsi, rsi
    jz .weight_init_invalid
    cmp rsi, 65536
    ja .weight_init_invalid
    test rdx, rdx
    jz .weight_init_invalid

    push rbx
    push r12
    push r13

    mov rbx, rdi
    mov r12, rdx
    mov r13, rsi

.weight_init_loop:
    mov rdi, r12
    call aegis_ai_xorshift64

    movsx rax, ax
    mov [rbx], rax

    add rbx, 8
    dec r13
    jnz .weight_init_loop

    mov eax, 1
    pop r13
    pop r12
    pop rbx
    ret

.weight_init_invalid:
    xor eax, eax
    ret

; Initialize model biases to zero.
; RDI = destination qword array
; RSI = element count, range 1..65536
; EAX = 1 success, 0 invalid.

aegis_ai_biases_zero_q16:
    test rdi, rdi
    jz .bias_zero_invalid
    test rsi, rsi
    jz .bias_zero_invalid
    cmp rsi, 65536
    ja .bias_zero_invalid

    xor eax, eax
    mov rcx, rsi
    rep stosq

    mov eax, 1
    ret

.bias_zero_invalid:
    xor eax, eax
    ret

; ============================================================
; END DETERMINISTIC MODEL INITIALIZATION
; ============================================================

; ============================================================
; AEGIS AI BACKPROPAGATION PRIMITIVES
; ============================================================

; RDI = pre-activation Q16.16
; RSI = incoming gradient Q16.16
; RAX = outgoing gradient

aegis_ai_relu_backward_q16:
    test rdi, rdi
    jle .relu_backward_zero
    mov rax, rsi
    ret

.relu_backward_zero:
    xor eax, eax
    ret

; RDI = gradient array
; RSI = element count, 1..4096
; RDX = Q16.16 scale factor
; EAX = success status

aegis_ai_gradient_scale_q16:
    test rdi, rdi
    jz .gradient_scale_invalid
    test rsi, rsi
    jz .gradient_scale_invalid
    cmp rsi, 4096
    ja .gradient_scale_invalid

    push rbx
    push r12
    push r13

    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

.gradient_scale_loop:
    mov rdi, [rbx]
    mov rsi, r13
    call aegis_ai_q16_mul
    mov [rbx], rax

    add rbx, 8
    dec r12
    jnz .gradient_scale_loop

    mov eax, 1
    pop r13
    pop r12
    pop rbx
    ret

.gradient_scale_invalid:
    xor eax, eax
    ret

; RDI = destination gradient array
; RSI = source gradient array
; RDX = element count, 1..4096
; EAX = success status

aegis_ai_gradient_accumulate_q16:
    test rdi, rdi
    jz .gradient_acc_invalid
    test rsi, rsi
    jz .gradient_acc_invalid
    test rdx, rdx
    jz .gradient_acc_invalid
    cmp rdx, 4096
    ja .gradient_acc_invalid

    push rbx
    push r12
    push r13

    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

.gradient_acc_loop:
    mov rdi, [rbx]
    mov rsi, [r12]
    call aegis_ai_q16_add_sat
    mov [rbx], rax

    add rbx, 8
    add r12, 8
    dec r13
    jnz .gradient_acc_loop

    mov eax, 1
    pop r13
    pop r12
    pop rbx
    ret

.gradient_acc_invalid:
    xor eax, eax
    ret

; ============================================================
; END AEGIS AI BACKPROPAGATION PRIMITIVES
; ============================================================

; ============================================================
; AEGIS AI OUTPUT ERROR AND DELTA
; ============================================================

; RDI = prediction Q16.16
; RSI = target Q16.16
; RAX = prediction - target (saturating)

aegis_ai_q16_error:
    jmp aegis_ai_q16_sub_sat

; RDI = preactivation array
; RSI = incoming gradient array
; RDX = output gradient array
; RCX = element count (1..4096)
; RAX = status

aegis_ai_relu_gradient_vector_q16:
    test rdi, rdi
    jz .relu_vec_invalid
    test rsi, rsi
    jz .relu_vec_invalid
    test rdx, rdx
    jz .relu_vec_invalid
    test rcx, rcx
    jz .relu_vec_invalid
    cmp rcx, 4096
    ja .relu_vec_invalid

    push rbx
    push r12
    push r13
    push r14

    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx

.relu_vec_loop:
    mov rax, [rbx]
    test rax, rax
    jle .relu_vec_zero

    mov rax, [r12]
    jmp .relu_vec_store

.relu_vec_zero:
    xor eax, eax

.relu_vec_store:
    mov [r13], rax
    add rbx, 8
    add r12, 8
    add r13, 8
    dec r14
    jnz .relu_vec_loop

    mov eax, 1
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.relu_vec_invalid:
    xor eax, eax
    ret

; RDI = prediction array
; RSI = target array
; RDX = preactivation array
; RCX = output delta array
; R8  = count (1..4096)
; RAX = status

aegis_ai_output_delta_relu_q16:
    test rdi, rdi
    jz .output_delta_invalid
    test rsi, rsi
    jz .output_delta_invalid
    test rdx, rdx
    jz .output_delta_invalid
    test rcx, rcx
    jz .output_delta_invalid
    test r8, r8
    jz .output_delta_invalid
    cmp r8, 4096
    ja .output_delta_invalid

    push rbx
    push r12
    push r13
    push r14
    push r15

    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    mov r15, r8

.output_delta_loop:
    mov rdi, [rbx]
    mov rsi, [r12]
    call aegis_ai_q16_sub_sat

    mov rdx, [r13]
    test rdx, rdx
    jle .output_delta_zero

    mov [r14], rax
    jmp .output_delta_next

.output_delta_zero:
    mov qword [r14], 0

.output_delta_next:
    add rbx, 8
    add r12, 8
    add r13, 8
    add r14, 8
    dec r15
    jnz .output_delta_loop

    mov eax, 1
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.output_delta_invalid:
    xor eax, eax
    ret

; ============================================================
; END AEGIS AI OUTPUT ERROR AND DELTA
; ============================================================

; ============================================================
; AEGIS AI TRAINING SAFETY
; ============================================================

; RDI = signed Q16.16 value
; RAX = saturated square Q16.16

aegis_ai_q16_square:
    mov rsi, rdi
    jmp aegis_ai_q16_mul

; RDI = gradient array
; RSI = element count (1..4096)
; RDX = Q16.16 normalization divisor
; RAX = success

aegis_ai_gradient_normalize_q16:
    test rdi, rdi
    jz .gradient_norm_invalid
    test rsi, rsi
    jz .gradient_norm_invalid
    cmp rsi, 4096
    ja .gradient_norm_invalid
    test rdx, rdx
    jle .gradient_norm_invalid

    push rbx
    push r12
    push r13

    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

.gradient_norm_loop:
    mov rdi, [rbx]
    mov rsi, r13
    call aegis_ai_q16_div
    mov [rbx], rax

    add rbx, 8
    dec r12
    jnz .gradient_norm_loop

    mov eax, 1
    pop r13
    pop r12
    pop rbx
    ret

.gradient_norm_invalid:
    xor eax, eax
    ret

; RDI = learning rate Q16.16
; RSI = batch size
; RDX = input count
; RCX = output count
; RAX = success (1/0)

aegis_ai_training_config_validate:
    test rsi, rsi
    jz .training_config_invalid
    test rdx, rdx
    jz .training_config_invalid
    test rcx, rcx
    jz .training_config_invalid

    cmp rsi, 4096
    ja .training_config_invalid
    cmp rdx, 65536
    ja .training_config_invalid
    cmp rcx, 65536
    ja .training_config_invalid

    push rbx
    push r12
    push r13
    push r14

    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx

    mov rdi, rbx
    call aegis_ai_learning_rate_validate
    test rax, rax
    jz .training_config_fail

    mov rax, r13
    imul rax, r14
    jo .training_config_fail
    cmp rax, 1048576
    ja .training_config_fail

    mov eax, 1
    jmp .training_config_exit

.training_config_fail:
    xor eax, eax

.training_config_exit:
    pop r14
    pop r13
    pop rbx
    ret

.training_config_invalid:
    xor eax, eax
    ret

; ============================================================
; END AEGIS AI TRAINING SAFETY
; ============================================================

; ============================================================
; AEGIS AI PARAMETER UPDATE
; ============================================================

; RDI = bias array
; RSI = gradient array
; RDX = element count (1..4096)
; RCX = learning rate Q16.16
; RAX = success

aegis_ai_bias_update_q16:
    test rdi, rdi
    jz .bias_update_invalid
    test rsi, rsi
    jz .bias_update_invalid
    test rdx, rdx
    jz .bias_update_invalid
    cmp rdx, 4096
    ja .bias_update_invalid

    push rbx
    push r12
    push r13
    push r14

    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx

.bias_update_loop:
    mov rdi, [r12]
    mov rsi, r14
    call aegis_ai_q16_mul

    mov rdi, [rbx]
    mov rsi, rax
    call aegis_ai_q16_sub_sat

    mov [rbx], rax

    add rbx, 8
    add r12, 8
    dec r13
    jnz .bias_update_loop

    mov eax, 1
    pop r14
    pop r13
    pop rbx
    ret

.bias_update_invalid:
    xor eax, eax
    ret

; RDI = weight array
; RSI = gradient array
; RDX = count (1..65536)
; RCX = learning rate Q16.16
; RAX = success

aegis_ai_parameter_update_q16:
    test rdi, rdi
    jz .parameter_update_invalid
    test rsi, rsi
    jz .parameter_update_invalid
    test rdx, rdx
    jz .parameter_update_invalid
    cmp rdx, 65536
    ja .parameter_update_invalid

    push rbx
    push r12
    push r13
    push r14

    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx

.parameter_update_loop:
    mov rdi, [r12]
    mov rsi, r14
    call aegis_ai_q16_mul

    mov rdi, [rbx]
    mov rsi, rax
    call aegis_ai_q16_sub_sat

    mov [rbx], rax

    add rbx, 8
    add r12, 8
    dec r13
    jnz .parameter_update_loop

    mov eax, 1
    pop r14
    pop r13
    pop rbx
    ret

.parameter_update_invalid:
    xor eax, eax
    ret

; RDI = parameter array
; RSI = element count
; RDX = signed minimum Q16.16
; RCX = signed maximum Q16.16
; RAX = success

aegis_ai_parameter_clamp_q16:
    test rdi, rdi
    jz .parameter_clamp_invalid
    test rsi, rsi
    jz .parameter_clamp_invalid
    cmp rsi, 65536
    ja .parameter_clamp_invalid
    cmp rdx, rcx
    jg .parameter_clamp_invalid

    push rbx
    push r12
    push r13
    push r14

    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx

.parameter_clamp_loop:
    mov rax, [rbx]
    cmp rax, r13
    jge .parameter_clamp_upper
    mov rax, r13

.parameter_clamp_upper:
    cmp rax, r14
    jle .parameter_clamp_store
    mov rax, r14

.parameter_clamp_store:
    mov [rbx], rax
    add rbx, 8
    dec r12
    jnz .parameter_clamp_loop

    mov eax, 1
    pop r14
    pop r13
    pop rbx
    ret

.parameter_clamp_invalid:
    xor eax, eax
    ret

; ============================================================
; END AEGIS AI PARAMETER UPDATE
; ============================================================

; ============================================================
; AEGIS AI MULTI-LAYER INFERENCE
; ============================================================

; RDI = layer descriptor
; RSI = expected input count
; RDX = expected output count
; RAX = success

aegis_ai_layer_validate_q16:
    test rdi, rdi
    jz .layer_validate_fail

    test rsi, rsi
    jz .layer_validate_fail
    test rdx, rdx
    jz .layer_validate_fail

    cmp rsi, 4096
    ja .layer_validate_fail
    cmp rdx, 4096
    ja .layer_validate_fail

    push rbx
    push r12
    push r13

    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    mov rdi, rbx
    call aegis_ai_model_validate
    test rax, rax
    jz .layer_validate_exit

    ; Descriptor input/output counts must match.
    cmp [rbx + 8], r12
    jne .layer_validate_fail_saved

    cmp [rbx + 12], r13
    jne .layer_validate_fail_saved

    mov eax, 1
    jmp .layer_validate_exit

.layer_validate_fail_saved:
    xor eax, eax

.layer_validate_exit:
    pop r13
    pop r12
    pop rbx
    ret

.layer_validate_fail:
    xor eax, eax
    ret

; RDI = array of layer descriptor pointers
; RSI = layer count (1..32)
; RDX = input Q16.16 pointer
; RCX = output Q16.16 pointer
; R8  = scratch buffer A
; R9  = scratch buffer B
; RAX = success
;
; Each layer descriptor:
; +0  qword weights pointer
; +8  dword input count
; +12 dword output count
; +16 qword biases pointer
;
; Intermediate layers use alternating scratch buffers.

aegis_ai_dense_chain_q16:
    test rdi, rdi
    jz .dense_chain_invalid
    test rsi, rsi
    jz .dense_chain_invalid
    cmp rsi, 32
    ja .dense_chain_invalid
    test rdx, rdx
    jz .dense_chain_invalid
    test rcx, rcx
    jz .dense_chain_invalid
    test r8, r8
    jz .dense_chain_invalid
    test r9, r9
    jz .dense_chain_invalid

    push rbx
    push r12
    push r13
    push r14
    push r15

    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    mov r15, r8
    mov [rsp-8], r9

    ; Keep first input in R13.
    xor r10d, r10d

.dense_chain_loop:
    mov rdi, [rbx]
    test rdi, rdi
    jz .dense_chain_fail

    mov esi, [rdi + 8]
    mov edx, [rdi + 12]
    test esi, esi
    jz .dense_chain_fail
    test edx, edx
    jz .dense_chain_fail
    cmp esi, 4096
    ja .dense_chain_fail
    cmp edx, 4096
    ja .dense_chain_fail

    mov r11, rdi
    mov rdi, [r11]
    test rdi, rdi
    jz .dense_chain_fail

    mov rdi, r11
    mov rsi, [r11]
    mov rdx, [r11 + 16]
    test rdx, rdx
    jz .dense_chain_fail

    ; Input pointer: first layer gets original input.
    ; Later layers get previous scratch output.
    test r10d, r10d
    jnz .dense_chain_previous

    mov rdi, r13
    jmp .dense_chain_output

.dense_chain_previous:
    ; Alternate scratch buffers by layer index parity.
    test r10b, 1
    jnz .dense_chain_previous_b
    mov rdi, r15
    jmp .dense_chain_output

.dense_chain_previous_b:
    mov rdi, [rsp-8]

.dense_chain_output:
    ; Output goes to caller output on final layer.
    cmp r12, 1
    jne .dense_chain_intermediate
    mov rcx, r14
    jmp .dense_chain_execute

.dense_chain_intermediate:
    test r10b, 1
    jnz .dense_chain_intermediate_b
    mov rcx, r15
    jmp .dense_chain_execute

.dense_chain_intermediate_b:
    mov rcx, [rsp-8]

.dense_chain_execute:
    ; Re-read descriptor values after pointer selection.
    mov r11, [rbx]
    mov rsi, [r11]
    mov rdx, [r11 + 16]
    mov r8d, [r11 + 12]
    mov r9d, [r11 + 8]
    call aegis_ai_dense_relu_q16

    test rax, rax
    jz .dense_chain_fail

    add rbx, 8
    inc r10
    dec r12
    jnz .dense_chain_loop

    mov eax, 1
    jmp .dense_chain_exit

.dense_chain_fail:
    xor eax, eax

.dense_chain_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.dense_chain_invalid:
    xor eax, eax
    ret

; RDI = input pointer
; RSI = input count
; RDX = output pointer
; RCX = output capacity
; RAX = success

aegis_ai_inference_validate_q16:
    test rdi, rdi
    jz .inference_validate_fail
    test rdx, rdx
    jz .inference_validate_fail
    test rsi, rsi
    jz .inference_validate_fail
    test rcx, rcx
    jz .inference_validate_fail

    cmp rsi, 4096
    ja .inference_validate_fail
    cmp rcx, 4096
    ja .inference_validate_fail

    mov eax, 1
    ret

.inference_validate_fail:
    xor eax, eax
    ret

; ============================================================
; END AEGIS AI MULTI-LAYER INFERENCE
; ============================================================

; ============================================================
; AEGIS AI MODEL INTEGRITY
; ============================================================

; RDI = qword array pointer
; RSI = qword count (1..65536)
; RAX = rolling checksum
; RDX = status

aegis_ai_checksum_qword:
    xor eax, eax
    xor edx, edx
    test rdi, rdi
    jz .checksum_done
    test rsi, rsi
    jz .checksum_done
    cmp rsi, 65536
    ja .checksum_done

    mov r8, 0x9E3779B185EBCA87
    mov rcx, rsi
    mov r9, rdi
    mov rax, 0xCBF29CE484222325

.checksum_loop:
    xor rax, [r9]
    imul rax, r8
    rol rax, 13
    add r9, 8
    dec rcx
    jnz .checksum_loop

    mov edx, 1
.checksum_done:
    ret

; RDI = weights pointer
; RSI = biases pointer
; RDX = weight count
; RCX = bias count
; RAX = status
; Checks non-null pointers and bounded element counts.
; Does not prove physical memory accessibility.

aegis_ai_model_memory_validate:
    test rdi, rdi
    jz .model_mem_fail
    test rsi, rsi
    jz .model_mem_fail
    test rdx, rdx
    jz .model_mem_fail
    test rcx, rcx
    jz .model_mem_fail
    cmp rdx, 65536
    ja .model_mem_fail
    cmp rcx, 4096
    ja .model_mem_fail

    mov rax, rdx
    shl rax, 3
    jc .model_mem_fail
    add rax, rdi
    jc .model_mem_fail

    mov rax, rcx
    shl rax, 3
    jc .model_mem_fail
    add rax, rsi
    jc .model_mem_fail

    mov eax, 1
    ret

.model_mem_fail:
    xor eax, eax
    ret

; RDI = input pointer
; RSI = input count
; RDX = expected input count
; RCX = max allowed count
; RAX = status

aegis_ai_inference_input_validate:
    test rdi, rdi
    jz .inference_input_fail
    test rsi, rsi
    jz .inference_input_fail
    test rdx, rdx
    jz .inference_input_fail
    test rcx, rcx
    jz .inference_input_fail

    cmp rsi, rdx
    jne .inference_input_fail
    cmp rsi, rcx
    ja .inference_input_fail
    cmp rsi, 4096
    ja .inference_input_fail

    mov eax, 1
    ret

.inference_input_fail:
    xor eax, eax
    ret

; ============================================================
; END AEGIS AI MODEL INTEGRITY
; ============================================================

; ============================================================
; AI CHECKSUM VERIFY
; RDI=data, RSI=count, RDX=expected checksum
; RAX=1 valid, 0 invalid
; ============================================================

aegis_ai_checksum_verify:
    push r10
    mov r10, rdx
    call aegis_ai_checksum_qword
    test rdx, rdx
    jz .checksum_verify_fail
    cmp rax, r10
    jne .checksum_verify_fail
    mov eax, 1
    pop r10
    ret

.checksum_verify_fail:
    xor eax, eax
    pop r10
    ret

; ============================================================
; AI VERSION VALIDATE
; RDI=actual version, RSI=required version
; RDX=maximum supported version
; RAX=1 valid, 0 invalid
; ============================================================

aegis_ai_version_validate:
    test rdi, rdi
    jz .version_invalid
    test rsi, rsi
    jz .version_invalid
    test rdx, rdx
    jz .version_invalid
    cmp rdi, rsi
    jb .version_invalid
    cmp rdi, rdx
    ja .version_invalid
    mov eax, 1
    ret

.version_invalid:
    xor eax, eax
    ret

; ============================================================
; AI BUFFER ALIGNMENT VALIDATE
; RDI=buffer pointer, RSI=required alignment
; RDX=element count, RCX=maximum count
; RAX=1 valid, 0 invalid
; Alignment must be a power of two.
; ============================================================

aegis_ai_buffer_alignment_validate:
    test rdi, rdi
    jz .alignment_invalid
    test rsi, rsi
    jz .alignment_invalid
    test rdx, rdx
    jz .alignment_invalid
    test rcx, rcx
    jz .alignment_invalid
    cmp rdx, rcx
    ja .alignment_invalid

    mov r8, rsi
    dec r8
    test rsi, r8
    jnz .alignment_invalid

    mov r8, rdi
    and r8, rsi
    ; Alignment mask is alignment-1.
    ; Recompute it without changing the requested alignment.
    mov r8, rsi
    dec r8
    test rdi, r8
    jnz .alignment_invalid

    mov eax, 1
    ret

.alignment_invalid:
    xor eax, eax
    ret
; ============================================================
; END AI VERIFICATION ROUTINES
; ============================================================

; ============================================================
; AI MEMORY RANGE VALIDATION
; RDI=address A, RSI=size A
; RDX=address B, RCX=size B
; RAX=1 when ranges do not overlap, 0 otherwise/invalid
; ============================================================

aegis_ai_memory_ranges_validate:
    test rdi, rdi
    jz .ranges_invalid
    test rdx, rdx
    jz .ranges_invalid
    test rsi, rsi
    jz .ranges_invalid
    test rcx, rcx
    jz .ranges_invalid

    mov r8, rdi
    add r8, rsi
    jc .ranges_invalid

    mov r9, rdx
    add r9, rcx
    jc .ranges_invalid

    cmp r8, rdx
    jbe .ranges_separate
    cmp r9, rdi
    jbe .ranges_separate
    jmp .ranges_invalid

.ranges_separate:
    mov eax, 1
    ret

.ranges_invalid:
    xor eax, eax
    ret

; ============================================================
; AI QWORD COUNT TO BYTE SIZE
; RDI=count (1..65536)
; RAX=byte size, RDX=status
; ============================================================

aegis_ai_qword_count_bytes:
    xor edx, edx
    test rdi, rdi
    jz .qword_bytes_fail
    cmp rdi, 65536
    ja .qword_bytes_fail

    mov rax, rdi
    shl rax, 3
    mov edx, 1
    ret

.qword_bytes_fail:
    xor eax, eax
    ret

; ============================================================
; END AI MEMORY ROUTINES
; ============================================================

; ============================================================
; AEGIS AI Q16.16 MATHEMATICS AND VECTOR ENGINE
; ============================================================

; RDI=value A, RSI=value B
; RAX=minimum

aegis_ai_q16_min:
    mov rax, rdi
    cmp rdi, rsi
    jle .qmin_done
    mov rax, rsi
.qmin_done:
    ret

; RDI=value A, RSI=value B
; RAX=maximum

aegis_ai_q16_max:
    mov rax, rdi
    cmp rdi, rsi
    jge .qmax_done
    mov rax, rsi
.qmax_done:
    ret

; RDI=value, RSI=minimum, RDX=maximum
; RAX=clamped value, RDX=status

aegis_ai_q16_clamp:
    cmp rsi, rdx
    jg .clamp_invalid
    mov rax, rdi
    cmp rax, rsi
    jge .clamp_check_max
    mov rax, rsi
.clamp_check_max:
    cmp rax, rdx
    jle .clamp_valid
    mov rax, rdx
.clamp_valid:
    mov edx, 1
    ret
.clamp_invalid:
    xor eax, eax
    xor edx, edx
    ret

; RDI=destination, RSI=count
; RAX=status

aegis_ai_vector_zero_q16:
    test rsi, rsi
    jz .vzero_empty
    test rdi, rdi
    jz .vzero_fail
    cmp rsi, 65536
    ja .vzero_fail

    xor eax, eax
    mov rcx, rsi
    rep stosq
    mov eax, 1
    ret
.vzero_empty:
    mov eax, 1
    ret
.vzero_fail:
    xor eax, eax
    ret

; RDI=destination, RSI=source, RDX=count
; Overlap-safe copy. RAX=status.

aegis_ai_vector_copy_q16:
    test rdx, rdx
    jz .vcopy_empty
    test rdi, rdi
    jz .vcopy_fail
    test rsi, rsi
    jz .vcopy_fail
    cmp rdx, 65536
    ja .vcopy_fail

    mov r9, rdx
    lea r8, [rsi+r9*8]
    jc .vcopy_fail

    cmp rdi, rsi
    jbe .vcopy_forward
    cmp rdi, r8
    jae .vcopy_forward

    lea rdi, [rdi+r9*8-8]
    lea rsi, [rsi+r9*8-8]
    mov rcx, r9
    std
    rep movsq
    cld
    mov eax, 1
    ret

.vcopy_forward:
    mov rcx, r9
    cld
    rep movsq
    mov eax, 1
    ret

.vcopy_empty:
    mov eax, 1
    ret
.vcopy_fail:
    cld
    xor eax, eax
    ret

; RDI=vector A, RSI=vector B
; RDX=output, RCX=count
; Saturating signed QWORD addition.

aegis_ai_vector_add_sat_q16:
    test rdi, rdi
    jz .vadd_fail
    test rsi, rsi
    jz .vadd_fail
    test rdx, rdx
    jz .vadd_fail
    test rcx, rcx
    jz .vadd_fail
    cmp rcx, 65536
    ja .vadd_fail

    mov r11, rcx
.vadd_loop:
    mov r8, [rdi]
    mov r9, [rsi]
    mov r10, r8
    add r10, r9
    jno .vadd_store
    test r8, r8
    js .vadd_negative
    mov r10, 0x7FFFFFFFFFFFFFFF
    jmp .vadd_store
.vadd_negative:
    mov r10, 0x8000000000000000
.vadd_store:
    mov [rdx], r10
    add rdi, 8
    add rsi, 8
    add rdx, 8
    dec r11
    jnz .vadd_loop
    mov eax, 1
    ret
.vadd_fail:
    xor eax, eax
    ret

; RDI=vector A, RSI=vector B
; RDX=output, RCX=count
; Saturating signed QWORD subtraction.

aegis_ai_vector_sub_sat_q16:
    test rdi, rdi
    jz .vsub_fail
    test rsi, rsi
    jz .vsub_fail
    test rdx, rdx
    jz .vsub_fail
    test rcx, rcx
    jz .vsub_fail
    cmp rcx, 65536
    ja .vsub_fail

    mov r11, rcx
.vsub_loop:
    mov r8, [rdi]
    mov r9, [rsi]
    mov r10, r8
    sub r10, r9
    jno .vsub_store
    test r8, r8
    js .vsub_negative
    mov r10, 0x7FFFFFFFFFFFFFFF
    jmp .vsub_store
.vsub_negative:
    mov r10, 0x8000000000000000
.vsub_store:
    mov [rdx], r10
    add rdi, 8
    add rsi, 8
    add rdx, 8
    dec r11
    jnz .vsub_loop
    mov eax, 1
    ret
.vsub_fail:
    xor eax, eax
    ret

; RDI=vector, RSI=count
; RAX=saturating sum

aegis_ai_vector_sum_sat_q16:
    xor eax, eax
    test rdi, rdi
    jz .vsum_done
    test rsi, rsi
    jz .vsum_done
    cmp rsi, 65536
    ja .vsum_done

    mov rcx, rsi
.vsum_loop:
    mov r8, [rdi]
    add rax, r8
    jno .vsum_next
    test r8, r8
    js .vsum_negative
    mov rax, 0x7FFFFFFFFFFFFFFF
    jmp .vsum_next
.vsum_negative:
    mov rax, 0x8000000000000000
.vsum_next:
    add rdi, 8
    dec rcx
    jnz .vsum_loop
.vsum_done:
    ret

; RDI=vector, RSI=count
; RAX=maximum, RDX=status

aegis_ai_vector_max_q16:
    test rdi, rdi
    jz .vmax_fail
    test rsi, rsi
    jz .vmax_fail
    cmp rsi, 65536
    ja .vmax_fail

    mov rax, [rdi]
    add rdi, 8
    dec rsi
.vmax_loop:
    test rsi, rsi
    jz .vmax_success
    mov r8, [rdi]
    cmp r8, rax
    jle .vmax_next
    mov rax, r8
.vmax_next:
    add rdi, 8
    dec rsi
    jmp .vmax_loop
.vmax_success:
    mov edx, 1
    ret
.vmax_fail:
    xor eax, eax
    xor edx, edx
    ret

; RDI=vector, RSI=count
; RAX=minimum, RDX=status

aegis_ai_vector_min_q16:
    test rdi, rdi
    jz .vmin_fail
    test rsi, rsi
    jz .vmin_fail
    cmp rsi, 65536
    ja .vmin_fail

    mov rax, [rdi]
    add rdi, 8
    dec rsi
.vmin_loop:
    test rsi, rsi
    jz .vmin_success
    mov r8, [rdi]
    cmp r8, rax
    jge .vmin_next
    mov rax, r8
.vmin_next:
    add rdi, 8
    dec rsi
    jmp .vmin_loop
.vmin_success:
    mov edx, 1
    ret
.vmin_fail:
    xor eax, eax
    xor edx, edx
    ret

; ============================================================
; END AI MATHEMATICS AND VECTOR ENGINE
; ============================================================

; ============================================================
; AEGIS AI VECTOR PROCESSING ENGINE - PART 2
; ============================================================

; RDI=destination, RSI=count, RDX=Q16.16 fill value
; RAX=status

aegis_ai_vector_fill_q16:
    test rsi, rsi
    jz .fill_empty
    test rdi, rdi
    jz .fill_fail
    cmp rsi, 65536
    ja .fill_fail
    mov rax, rdx
    mov rcx, rsi
    cld
    rep stosq
    mov eax, 1
    ret
.fill_empty:
    mov eax, 1
    ret
.fill_fail:
    xor eax, eax
    ret

; RDI=source, RSI=destination, RDX=count
; INT64_MIN is saturated to INT64_MAX.

aegis_ai_vector_abs_q16:
    test rdx, rdx
    jz .abs_empty
    test rdi, rdi
    jz .abs_fail
    test rsi, rsi
    jz .abs_fail
    cmp rdx, 65536
    ja .abs_fail
    mov rcx, rdx
.abs_loop:
    mov rax, [rdi]
    test rax, rax
    jns .abs_store
    mov r8, 0x8000000000000000
    cmp rax, r8
    jne .abs_negate
    mov rax, 0x7FFFFFFFFFFFFFFF
    jmp .abs_store
.abs_negate:
    neg rax
.abs_store:
    mov [rsi], rax
    add rdi, 8
    add rsi, 8
    dec rcx
    jnz .abs_loop
    mov eax, 1
    ret
.abs_empty:
    mov eax, 1
    ret
.abs_fail:
    xor eax, eax
    ret

; RDI=source, RSI=destination, RDX=count
; Saturating negation.

aegis_ai_vector_negate_sat_q16:
    test rdx, rdx
    jz .neg_empty
    test rdi, rdi
    jz .neg_fail
    test rsi, rsi
    jz .neg_fail
    cmp rdx, 65536
    ja .neg_fail
    mov rcx, rdx
.neg_loop:
    mov rax, [rdi]
    mov r8, 0x8000000000000000
    cmp rax, r8
    jne .neg_normal
    mov rax, 0x7FFFFFFFFFFFFFFF
    jmp .neg_store
.neg_normal:
    neg rax
.neg_store:
    mov [rsi], rax
    add rdi, 8
    add rsi, 8
    dec rcx
    jnz .neg_loop
    mov eax, 1
    ret
.neg_empty:
    mov eax, 1
    ret
.neg_fail:
    xor eax, eax
    ret

; RDI=vector, RSI=count
; RAX=number of positive elements

aegis_ai_vector_count_positive:
    xor eax, eax
    test rdi, rdi
    jz .positive_done
    test rsi, rsi
    jz .positive_done
    cmp rsi, 65536
    ja .positive_done
    mov rcx, rsi
.positive_loop:
    cmp qword [rdi], 0
    jle .positive_next
    inc rax
.positive_next:
    add rdi, 8
    dec rcx
    jnz .positive_loop
.positive_done:
    ret

; RDI=vector, RSI=count
; RAX=number of negative elements

aegis_ai_vector_count_negative:
    xor eax, eax
    test rdi, rdi
    jz .negative_done
    test rsi, rsi
    jz .negative_done
    cmp rsi, 65536
    ja .negative_done
    mov rcx, rsi
.negative_loop:
    cmp qword [rdi], 0
    jge .negative_next
    inc rax
.negative_next:
    add rdi, 8
    dec rcx
    jnz .negative_loop
.negative_done:
    ret

; RDI=vector, RSI=count
; RAX=number of zero elements

aegis_ai_vector_count_zero:
    xor eax, eax
    test rdi, rdi
    jz .zero_count_done
    test rsi, rsi
    jz .zero_count_done
    cmp rsi, 65536
    ja .zero_count_done
    mov rcx, rsi
.zero_count_loop:
    cmp qword [rdi], 0
    jne .zero_count_next
    inc rax
.zero_count_next:
    add rdi, 8
    dec rcx
    jnz .zero_count_loop
.zero_count_done:
    ret

; RDI=input, RSI=output mask, RDX=count, RCX=threshold
; Output qwords: 1 if input >= threshold, otherwise 0.
; RAX=status

aegis_ai_vector_threshold_mask:
    test rdx, rdx
    jz .mask_empty
    test rdi, rdi
    jz .mask_fail
    test rsi, rsi
    jz .mask_fail
    cmp rdx, 65536
    ja .mask_fail
    mov r8, rdx
.mask_loop:
    mov r9, [rdi]
    cmp r9, rcx
    jl .mask_zero
    mov qword [rsi], 1
    jmp .mask_next
.mask_zero:
    mov qword [rsi], 0
.mask_next:
    add rdi, 8
    add rsi, 8
    dec r8
    jnz .mask_loop
    mov eax, 1
    ret
.mask_empty:
    mov eax, 1
    ret
.mask_fail:
    xor eax, eax
    ret

; RDI=input, RSI=output, RDX=count
; RCX=minimum, R8=maximum
; RAX=status

aegis_ai_vector_clamp_q16:
    cmp rcx, r8
    jg .vclamp_fail
    test rdx, rdx
    jz .vclamp_empty
    test rdi, rdi
    jz .vclamp_fail
    test rsi, rsi
    jz .vclamp_fail
    cmp rdx, 65536
    ja .vclamp_fail
    mov r9, rdx
.vclamp_loop:
    mov r10, [rdi]
    cmp r10, rcx
    jge .vclamp_upper
    mov r10, rcx
.vclamp_upper:
    cmp r10, r8
    jle .vclamp_store
    mov r10, r8
.vclamp_store:
    mov [rsi], r10
    add rdi, 8
    add rsi, 8
    dec r9
    jnz .vclamp_loop
    mov eax, 1
    ret
.vclamp_empty:
    mov eax, 1
    ret
.vclamp_fail:
    xor eax, eax
    ret

; RDI=vector A, RSI=vector B, RDX=count
; RAX=1 equal, 0 different or invalid

aegis_ai_vector_equal_q16:
    test rdx, rdx
    jz .equal_true
    test rdi, rdi
    jz .equal_false
    test rsi, rsi
    jz .equal_false
    cmp rdx, 65536
    ja .equal_false
    mov rcx, rdx
.equal_loop:
    mov r8, [rdi]
    cmp r8, [rsi]
    jne .equal_false
    add rdi, 8
    add rsi, 8
    dec rcx
    jnz .equal_loop
.equal_true:
    mov eax, 1
    ret
.equal_false:
    xor eax, eax
    ret

; RDI=vector, RSI=count
; RAX=1 if every element is zero, otherwise 0.

aegis_ai_vector_is_zero:
    test rsi, rsi
    jz .is_zero_false
    test rdi, rdi
    jz .is_zero_false
    cmp rsi, 65536
    ja .is_zero_false
    mov rcx, rsi
.is_zero_loop:
    cmp qword [rdi], 0
    jne .is_zero_false
    add rdi, 8
    dec rcx
    jnz .is_zero_loop
    mov eax, 1
    ret
.is_zero_false:
    xor eax, eax
    ret

; ============================================================
; END AI VECTOR PROCESSING ENGINE - PART 2
; ============================================================

; ============================================================
; AEGIS AI ACTIVATION AND NORMALIZATION ENGINE
; Q16.16 signed 64-bit values
; ============================================================

; RDI=input, RAX=approximate tanh(input)
; Piecewise linear approximation, not exact transcendental tanh.

aegis_ai_tanh_q16:
    mov rax, rdi
    mov r8, 65536
    cmp rax, r8
    jg .tanh_positive_limit
    neg r8
    cmp rax, r8
    jl .tanh_negative_limit
    mov r8, 32768
    cmp rax, r8
    jg .tanh_positive_mid
    neg r8
    cmp rax, r8
    jl .tanh_negative_mid
    ret
.tanh_positive_mid:
    mov rax, 49152
    ret
.tanh_negative_mid:
    mov rax, -49152
    ret
.tanh_positive_limit:
    mov rax, 65536
    ret
.tanh_negative_limit:
    mov rax, -65536
    ret

; RDI=input, RAX=bounded sigmoid approximation.
; Linear approximation centered at 0.5.

aegis_ai_sigmoid_precise_q16:
    mov rax, rdi
    sar rax, 2
    add rax, 32768
    cmp rax, 0
    jg .sigmoid_lower
    xor eax, eax
.sigmoid_lower:
    cmp rax, 65536
    jl .sigmoid_done
    mov rax, 65536
.sigmoid_done:
    ret

; RDI=input, RAX=softsign approximation x/(1+|x|)
; Uses Q16.16 integer division through existing q16_div.

aegis_ai_softsign_q16:
    push rbx
    mov rbx, rdi
    mov rax, rdi
    test rax, rax
    jns .softsign_abs_ready
    neg rax
.softsign_abs_ready:
    add rax, 65536
    jo .softsign_saturate
    mov rsi, rax
    mov rdi, rbx
    shl rdi, 16
    call aegis_ai_q16_div
    pop rbx
    ret
.softsign_saturate:
    mov rax, 0
    pop rbx
    ret

; RDI=input, RSI=alpha Q16.16
; ELU: x if x>=0, otherwise alpha*(exp(x)-1) approximation.
; Negative branch uses bounded linear approximation.

aegis_ai_elu_q16:
    test rdi, rdi
    jns .elu_positive
    mov rax, rdi
    sar rax, 2
    imul rax, rsi
    sar rax, 16
    ret
.elu_positive:
    mov rax, rdi
    ret

; RDI=input, RSI=negative slope Q16.16
; RAX=parametric leaky ReLU result.

aegis_ai_param_leaky_relu_q16:
    test rdi, rdi
    jns .pleaky_positive
    mov rax, rdi
    imul rax, rsi
    sar rax, 16
    ret
.pleaky_positive:
    mov rax, rdi
    ret

; RDI=input, RSI=output, RDX=count
; RAX=status

aegis_ai_vector_relu_q16:
    test rdx, rdx
    jz .vrelu_empty
    test rdi, rdi
    jz .vrelu_fail
    test rsi, rsi
    jz .vrelu_fail
    cmp rdx, 65536
    ja .vrelu_fail
    mov rcx, rdx
.vrelu_loop:
    mov rax, [rdi]
    test rax, rax
    jns .vrelu_store
    xor eax, eax
.vrelu_store:
    mov [rsi], rax
    add rdi, 8
    add rsi, 8
    dec rcx
    jnz .vrelu_loop
    mov eax, 1
    ret
.vrelu_empty:
    mov eax, 1
    ret
.vrelu_fail:
    xor eax, eax
    ret

; RDI=input, RSI=output, RDX=count
; Uses bounded tanh approximation.

aegis_ai_vector_tanh_q16:
    test rdx, rdx
    jz .vtanh_empty
    test rdi, rdi
    jz .vtanh_fail
    test rsi, rsi
    jz .vtanh_fail
    cmp rdx, 65536
    ja .vtanh_fail
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    mov rcx, rdx
.vtanh_loop:
    mov rdi, [rbx]
    call aegis_ai_tanh_q16
    mov [r12], rax
    add rbx, 8
    add r12, 8
    dec rcx
    jnz .vtanh_loop
    pop r12
    pop rbx
    mov eax, 1
    ret
.vtanh_empty:
    mov eax, 1
    ret
.vtanh_fail:
    xor eax, eax
    ret

; RDI=input, RSI=output, RDX=count
; RCX=minimum, R8=maximum
; RAX=status

aegis_ai_vector_activation_clamp_q16:
    cmp rcx, r8
    jg .vact_clamp_fail
    test rdx, rdx
    jz .vact_clamp_empty
    test rdi, rdi
    jz .vact_clamp_fail
    test rsi, rsi
    jz .vact_clamp_fail
    cmp rdx, 65536
    ja .vact_clamp_fail
    mov r9, rdx
.vact_clamp_loop:
    mov r10, [rdi]
    cmp r10, rcx
    jge .vact_clamp_upper
    mov r10, rcx
.vact_clamp_upper:
    cmp r10, r8
    jle .vact_clamp_store
    mov r10, r8
.vact_clamp_store:
    mov [rsi], r10
    add rdi, 8
    add rsi, 8
    dec r9
    jnz .vact_clamp_loop
    mov eax, 1
    ret
.vact_clamp_empty:
    mov eax, 1
    ret
.vact_clamp_fail:
    xor eax, eax
    ret

; RDI=vector, RSI=count
; RAX=integer Q16.16 mean, RDX=status
; Uses existing saturating vector sum.

aegis_ai_vector_mean_q16:
    test rdi, rdi
    jz .mean_fail
    test rsi, rsi
    jz .mean_fail
    cmp rsi, 65536
    ja .mean_fail
    push rdi
    push rsi
    call aegis_ai_vector_sum_sat_q16
    pop rsi
    pop rdi
    shl rsi, 16
    test rsi, rsi
    jz .mean_fail
    mov rdi, rax
    mov rax, rdi
    cqo
    idiv rsi
    mov edx, 1
    ret
.mean_fail:
    xor eax, eax
    xor edx, edx
    ret

; RDI=vector, RSI=count
; RAX=approximate population variance, RDX=status.
; Computes average squared distance using bounded integer arithmetic.

aegis_ai_vector_variance_q16:
    test rdi, rdi
    jz .variance_fail
    test rsi, rsi
    jz .variance_fail
    cmp rsi, 4096
    ja .variance_fail
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov rdi, rbx
    mov rsi, r12
    call aegis_ai_vector_mean_q16
    test rdx, rdx
    jz .variance_cleanup_fail
    mov r13, rax
    xor r8, r8
    mov rcx, r12
.variance_loop:
    mov rax, [rbx]
    sub rax, r13
    jo .variance_cleanup_fail
    imul rax, rax
    jo .variance_cleanup_fail
    add r8, rax
    jo .variance_cleanup_fail
    add rbx, 8
    dec rcx
    jnz .variance_loop
    mov rax, r8
    cqo
    mov r9, r12
    idiv r9
    mov edx, 1
    jmp .variance_cleanup
.variance_cleanup_fail:
    xor eax, eax
    xor edx, edx
.variance_cleanup:
    pop r13
    pop r12
    pop rbx
    ret
.variance_fail:
    xor eax, eax
    xor edx, edx
    ret

; ============================================================
; END AEGIS AI ACTIVATION ENGINE
; ============================================================

; ============================================================
; DATASET SAMPLE ACCESS
; RDI = dataset descriptor
; RSI = sample index
; Returns RAX=input pointer, RDX=target pointer, RCX=status
; Descriptor:
; +0 magic, +8 sample count, +12 input count,
; +16 target count, +24 inputs pointer, +32 targets pointer
; ============================================================

aegis_ai_dataset_sample_get:
    xor eax, eax
    xor edx, edx
    xor ecx, ecx

    test rdi, rdi
    jz .sample_get_done

    mov rax, 0x4145474953445331
    cmp qword [rdi], rax
    jne .sample_get_done

    mov r8d, [rdi+8]
    test r8d, r8d
    jz .sample_get_done

    cmp rsi, r8
    jae .sample_get_done

    mov r9d, [rdi+12]
    mov r10d, [rdi+16]
    test r9d, r9d
    jz .sample_get_done
    test r10d, r10d
    jz .sample_get_done

    cmp r9d, 65536
    ja .sample_get_done
    cmp r10d, 65536
    ja .sample_get_done

    mov r11, [rdi+24]
    test r11, r11
    jz .sample_get_done

    mov rax, [rdi+32]
    test rax, rax
    jz .sample_get_done

    ; Input offset = sample_index * input_count * 8
    mov rax, rsi
    mul r9
    test rdx, rdx
    jnz .sample_get_done
    shl rax, 3
    jc .sample_get_done
    add r11, rax
    jc .sample_get_done

    ; Target offset = sample_index * target_count * 8
    mov r8, [rdi+32]
    mov rax, rsi
    mul r10
    test rdx, rdx
    jnz .sample_get_done
    shl rax, 3
    jc .sample_get_done
    add r8, rax
    jc .sample_get_done

    mov rax, r11
    mov rdx, r8
    mov ecx, 1

.sample_get_done:
    ret

; ============================================================
; BATCH BOUNDS
; RDI = total sample count
; RSI = batch size
; RDX = batch index
; Returns RAX=first index, RCX=actual count, R8=status
; ============================================================

aegis_ai_batch_bounds:
    xor eax, eax
    xor ecx, ecx
    xor r8d, r8d

    test rdi, rdi
    jz .batch_bounds_done
    test rsi, rsi
    jz .batch_bounds_done

    ; first = batch_index * batch_size
    mov rax, rdx
    mul rsi
    test rdx, rdx
    jnz .batch_bounds_done

    cmp rax, rdi
    jae .batch_bounds_done

    ; remaining = total - first
    mov rcx, rdi
    sub rcx, rax

    ; actual_count = min(batch_size, remaining)
    cmp rcx, rsi
    jbe .batch_bounds_ready
    mov rcx, rsi

.batch_bounds_ready:
    mov r8d, 1

.batch_bounds_done:
    ret


; ============================================================
; AEGIS AI DATASET ACCESSORS
; Descriptor:
; +0 magic, +8 samples, +12 inputs, +16 targets
; +24 input pointer, +32 target pointer
; ============================================================

aegis_ai_dataset_get_sample_count:
    xor eax, eax
    xor edx, edx
    test rdi, rdi
    jz .dsc_done
    mov rax, 0x4145474953445331
    cmp [rdi], rax
    jne .dsc_done
    mov eax, [rdi+8]
    test eax, eax
    jz .dsc_done
    mov edx, 1
.dsc_done:
    ret

aegis_ai_dataset_get_input_count:
    xor eax, eax
    xor edx, edx
    test rdi, rdi
    jz .dic_done
    mov rax, 0x4145474953445331
    cmp [rdi], rax
    jne .dic_done
    mov eax, [rdi+12]
    test eax, eax
    jz .dic_done
    cmp eax, 65536
    ja .dic_done
    mov edx, 1
.dic_done:
    ret

aegis_ai_dataset_get_target_count:
    xor eax, eax
    xor edx, edx
    test rdi, rdi
    jz .dtc_done
    mov rax, 0x4145474953445331
    cmp [rdi], rax
    jne .dtc_done
    mov eax, [rdi+16]
    test eax, eax
    jz .dtc_done
    cmp eax, 65536
    ja .dtc_done
    mov edx, 1
.dtc_done:
    ret

aegis_ai_dataset_get_inputs_ptr:
    xor eax, eax
    xor edx, edx
    test rdi, rdi
    jz .dip_done
    mov rax, 0x4145474953445331
    cmp [rdi], rax
    jne .dip_done
    mov rax, [rdi+24]
    test rax, rax
    jz .dip_done
    mov edx, 1
.dip_done:
    ret

aegis_ai_dataset_get_targets_ptr:
    xor eax, eax
    xor edx, edx
    test rdi, rdi
    jz .dtp_done
    mov rax, 0x4145474953445331
    cmp [rdi], rax
    jne .dtp_done
    mov rax, [rdi+32]
    test rax, rax
    jz .dtp_done
    mov edx, 1
.dtp_done:
    ret

; RDI=descriptor, RSI=sample index
; RAX=sample input pointer, RDX=status

aegis_ai_dataset_input_sample_ptr:
    xor eax, eax
    xor edx, edx
    test rdi, rdi
    jz .disp_done
    mov rax, 0x4145474953445331
    cmp [rdi], rax
    jne .disp_done
    mov r8d, [rdi+8]
    cmp rsi, r8
    jae .disp_done
    mov r9d, [rdi+12]
    test r9d, r9d
    jz .disp_done
    cmp r9d, 65536
    ja .disp_done
    mov r10, [rdi+24]
    test r10, r10
    jz .disp_done
    mov rax, rsi
    mul r9
    test rdx, rdx
    jnz .disp_done
    mov r11, 0x1FFFFFFFFFFFFFFF
    cmp rax, r11
    ja .disp_done
    shl rax, 3
    add rax, r10
    jc .disp_done
    mov edx, 1
.disp_done:
    ret

; RDI=descriptor, RSI=sample index
; RAX=sample target pointer, RDX=status

aegis_ai_dataset_target_sample_ptr:
    xor eax, eax
    xor edx, edx
    test rdi, rdi
    jz .dtsp_done
    mov rax, 0x4145474953445331
    cmp [rdi], rax
    jne .dtsp_done
    mov r8d, [rdi+8]
    cmp rsi, r8
    jae .dtsp_done
    mov r9d, [rdi+16]
    test r9d, r9d
    jz .dtsp_done
    cmp r9d, 65536
    ja .dtsp_done
    mov r10, [rdi+32]
    test r10, r10
    jz .dtsp_done
    mov rax, rsi
    mul r9
    test rdx, rdx
    jnz .dtsp_done
    mov r11, 0x1FFFFFFFFFFFFFFF
    cmp rax, r11
    ja .dtsp_done
    shl rax, 3
    add rax, r10
    jc .dtsp_done
    mov edx, 1
.dtsp_done:
    ret

; ============================================================
; BATCH STATE: +0 total, +8 batch size, +16 cursor
; ============================================================

; RDI=state, RSI=total samples, RDX=batch size

aegis_ai_batch_state_init:
    xor eax, eax
    test rdi, rdi
    jz .bsi_done
    test rsi, rsi
    jz .bsi_done
    test rdx, rdx
    jz .bsi_done
    mov [rdi], rsi
    mov [rdi+8], rdx
    mov qword [rdi+16], 0
    mov eax, 1
.bsi_done:
    ret

; RDI=state

aegis_ai_batch_state_reset:
    xor eax, eax
    test rdi, rdi
    jz .bsr_done
    mov qword [rdi+16], 0
    mov eax, 1
.bsr_done:
    ret

; RDI=state
; RAX=first sample, RCX=count, RDX=status

aegis_ai_batch_state_next:
    xor eax, eax
    xor ecx, ecx
    xor edx, edx
    test rdi, rdi
    jz .bsn_done
    mov r8, [rdi]
    mov r9, [rdi+8]
    mov r10, [rdi+16]
    test r8, r8
    jz .bsn_done
    test r9, r9
    jz .bsn_done
    cmp r10, r8
    jae .bsn_done
    mov rax, r10
    mov rcx, r8
    sub rcx, r10
    cmp rcx, r9
    jbe .bsn_count_ready
    mov rcx, r9
.bsn_count_ready:
    add r10, rcx
    jc .bsn_done
    mov [rdi+16], r10
    mov edx, 1
.bsn_done:
    ret

; RDI=state, RAX=remaining, RDX=status

aegis_ai_batch_state_remaining:
    xor eax, eax
    xor edx, edx
    test rdi, rdi
    jz .bsrem_done
    mov rax, [rdi]
    mov rcx, [rdi+16]
    cmp rcx, rax
    ja .bsrem_done
    sub rax, rcx
    mov edx, 1
.bsrem_done:
    ret

; RDI=state, RAX=1 if completed, RDX=status

aegis_ai_batch_state_done:
    xor eax, eax
    xor edx, edx
    test rdi, rdi
    jz .bsd_done
    mov rcx, [rdi+16]
    cmp rcx, [rdi]
    ja .bsd_done
    xor eax, eax
    cmp rcx, [rdi]
    setae al
    mov edx, 1
.bsd_done:
    ret

; ============================================================
; Q16.16 SIGN AND COMPARISON HELPERS
; ============================================================

; RDI=input, RAX=-1, 0, or 1

aegis_ai_q16_signum:
    xor eax, eax
    test rdi, rdi
    jz .qsign_done
    mov eax, 1
    jg .qsign_done
    mov rax, -1
.qsign_done:
    ret

; RDI=input, RAX=1 if negative

aegis_ai_q16_is_negative:
    xor eax, eax
    test rdi, rdi
    setl al
    ret

; RDI=input, RAX=1 if positive

aegis_ai_q16_is_positive:
    xor eax, eax
    test rdi, rdi
    setg al
    ret

; RDI=input, RAX=saturating absolute value

aegis_ai_q16_abs_sat:
    mov rax, rdi
    test rax, rax
    jns .qabs_done
    mov rcx, 0x8000000000000000
    cmp rax, rcx
    je .qabs_limit
    neg rax
    ret
.qabs_limit:
    mov rax, 0x7FFFFFFFFFFFFFFF
.qabs_done:
    ret

; RDI=input, RAX=saturating negation

aegis_ai_q16_neg_sat:
    mov rax, rdi
    mov rcx, 0x8000000000000000
    cmp rax, rcx
    je .qneg_limit
    neg rax
    ret
.qneg_limit:
    mov rax, 0x7FFFFFFFFFFFFFFF
    ret

; RDI=left, RSI=right, RAX=-1, 0, or 1

aegis_ai_q16_compare:
    xor eax, eax
    cmp rdi, rsi
    setg al
    setl dl
    movzx edx, dl
    sub eax, edx
    ret


; ============================================================
; AEGIS AI Q16.16 EXTENDED MATHEMATICS
; Input/output values are signed Q16.16 in 64-bit registers.
; ============================================================

; RDI=input, RAX=floor(input)

aegis_ai_q16_floor:
    mov rax, rdi
    sar rax, 16
    shl rax, 16
    ret

; RDI=input, RAX=ceil(input), saturating on overflow

aegis_ai_q16_ceil:
    mov rax, rdi
    mov rcx, 0xFFFF
    test rax, rcx
    jz .ceil_done
    sar rax, 16
    inc rax
    jo .ceil_max
    shl rax, 16
.ceil_done:
    ret
.ceil_max:
    mov rax, 0x7FFFFFFFFFFFFFFF
    ret

; RDI=input, RAX=truncate toward zero

aegis_ai_q16_trunc:
    mov rax, rdi
    sar rax, 16
    shl rax, 16
    test rdi, rdi
    jns .trunc_done
    mov rcx, 0xFFFF
    test rdi, rcx
    jz .trunc_done
    add rax, 65536
.trunc_done:
    ret

; RDI=input, RAX=nearest integer Q16.16
; Halfway values round away from zero.

aegis_ai_q16_round:
    mov rax, rdi
    test rax, rax
    js .round_negative
    add rax, 32768
    jo .round_positive_limit
    sar rax, 16
    shl rax, 16
    ret
.round_negative:
    neg rax
    add rax, 32768
    jo .round_negative_limit
    sar rax, 16
    shl rax, 16
    neg rax
    ret
.round_positive_limit:
    mov rax, 0x7FFFFFFFFFFFFFFF
    ret
.round_negative_limit:
    mov rax, 0x8000000000000000
    ret

; RDI=input, RAX=fractional component

aegis_ai_q16_fraction:
    mov rax, rdi
    mov rcx, rdi
    sar rcx, 16
    shl rcx, 16
    sub rax, rcx
    ret

; RDI=input, RAX=1 if zero

aegis_ai_q16_is_zero:
    xor eax, eax
    test rdi, rdi
    sete al
    ret

; RDI=left, RSI=right, RAX=1 if equal

aegis_ai_q16_equal:
    xor eax, eax
    cmp rdi, rsi
    sete al
    ret

; RDI=left, RSI=right, RAX=1 if not equal

aegis_ai_q16_not_equal:
    xor eax, eax
    cmp rdi, rsi
    setne al
    ret

; RDI=left, RSI=right, RAX=1 if left < right

aegis_ai_q16_less:
    xor eax, eax
    cmp rdi, rsi
    setl al
    ret

; RDI=left, RSI=right, RAX=1 if left <= right

aegis_ai_q16_less_equal:
    xor eax, eax
    cmp rdi, rsi
    setle al
    ret

; RDI=left, RSI=right, RAX=1 if left > right

aegis_ai_q16_greater:
    xor eax, eax
    cmp rdi, rsi
    setg al
    ret

; RDI=left, RSI=right, RAX=1 if left >= right

aegis_ai_q16_greater_equal:
    xor eax, eax
    cmp rdi, rsi
    setge al
    ret

; RDI=input, RAX=clamp(input, 0, 65536)

aegis_ai_q16_clamp01:
    test rdi, rdi
    js .clamp01_zero
    cmp rdi, 65536
    jg .clamp01_one
    mov rax, rdi
    ret
.clamp01_zero:
    xor eax, eax
    ret
.clamp01_one:
    mov eax, 65536
    ret

; RDI=input, RSI=positive absolute bound
; RAX=clamped value

aegis_ai_q16_clamp_symmetric:
    test rsi, rsi
    js .clamp_sym_invalid
    mov rax, rsi
    neg rax
    cmp rdi, rax
    jl .clamp_sym_low
    cmp rdi, rsi
    jg .clamp_sym_high
    mov rax, rdi
    ret
.clamp_sym_low:
    mov rax, rsi
    neg rax
    ret
.clamp_sym_high:
    mov rax, rsi
    ret
.clamp_sym_invalid:
    xor eax, eax
    ret

; RDI=left, RSI=right, RAX=saturating average

aegis_ai_q16_average2:
    call aegis_ai_q16_add_sat
    sar rax, 1
    ret

; RDI=left, RSI=right, RAX=midpoint

aegis_ai_q16_midpoint:
    call aegis_ai_q16_average2
    ret

; RDI=left, RSI=right, RAX=absolute distance

aegis_ai_q16_distance_abs:
    call aegis_ai_q16_sub_sat
    mov rdi, rax
    jmp aegis_ai_q16_abs_sat

; RDI=start, RSI=end, RDX=t
; RAX=start + (end-start)*t

aegis_ai_q16_lerp:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rdx
    mov rdi, rsi
    mov rsi, rbx
    call aegis_ai_q16_sub_sat
    mov rdi, rax
    mov rsi, r12
    call aegis_ai_q16_mul
    mov rdi, rax
    mov rsi, rbx
    call aegis_ai_q16_add_sat
    pop r12
    pop rbx
    ret

; RDI=input, RAX=saturated square

aegis_ai_q16_square_sat:
    mov rsi, rdi
    jmp aegis_ai_q16_mul

; RDI=input, RAX=saturated cube

aegis_ai_q16_cube_sat:
    push rbx
    mov rbx, rdi
    mov rsi, rdi
    call aegis_ai_q16_mul
    mov rdi, rax
    mov rsi, rbx
    call aegis_ai_q16_mul
    pop rbx
    ret

; ============================================================
; END EXTENDED Q16.16 MATHEMATICS
; ============================================================

; ============================================================
; AEGIS AI BACKPROPAGATION CORE
; Q16.16 signed fixed-point arithmetic
; ============================================================

BITS 64

; ------------------------------------------------------------
; Output delta with ReLU derivative
; RDI = output activations
; RSI = target values
; RDX = destination delta buffer
; RCX = element count
; Returns RAX=0 success, RAX=-1 invalid arguments
; delta = (output - target) if output > 0, otherwise 0
; ------------------------------------------------------------
aegis_ai_backprop_output_delta_relu_q16:
    test rcx, rcx
    jz .delta_success
    test rdi, rdi
    jz .delta_invalid
    test rsi, rsi
    jz .delta_invalid
    test rdx, rdx
    jz .delta_invalid

    mov r8, rcx
    mov r9, rdi
    mov r10, rsi
    mov r11, rdx

.delta_loop:
    mov rax, [r9]
    test rax, rax
    jle .delta_zero

    mov rdx, [r10]
    sub rax, rdx
    jno .delta_store

    test rdx, rdx
    js .delta_positive_overflow
    mov rax, 0x8000000000000000
    jmp .delta_store

.delta_positive_overflow:
    mov rax, 0x7FFFFFFFFFFFFFFF
    jmp .delta_store

.delta_zero:
    xor eax, eax

.delta_store:
    mov [r11], rax
    add r9, 8
    add r10, 8
    add r11, 8
    dec r8
    jnz .delta_loop

.delta_success:
    xor eax, eax
    ret

.delta_invalid:
    mov rax, -1
    ret


; ------------------------------------------------------------
; Dense-layer per-sample weight gradients
; RDI = input vector
; RSI = delta vector
; RDX = destination gradient matrix
; RCX = input count
; R8  = neuron count
; Matrix layout: [neuron][input], qword Q16.16
; gradient[j][i] = delta[j] * input[i]
; Returns RAX=0 success, RAX=-1 invalid arguments
; ------------------------------------------------------------
aegis_ai_backprop_dense_weight_gradients_q16:
    test rcx, rcx
    jz .weight_invalid
    test r8, r8
    jz .weight_invalid
    test rdi, rdi
    jz .weight_invalid
    test rsi, rsi
    jz .weight_invalid
    test rdx, rdx
    jz .weight_invalid

    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r13, rdi
    mov r14, rsi
    mov r12, rdx
    mov r15, rcx
    mov rbx, r8

    xor r8d, r8d

.weight_neuron_loop:
    cmp r8, rbx
    jae .weight_done

    mov rdi, [r14 + r8*8]
    xor r9d, r9d

.weight_input_loop:
    cmp r9, r15
    jae .weight_next_neuron

    mov rax, [r13 + r9*8]
    imul rdi

    ; Convert signed 128-bit product to Q16.16.
    mov r10, rdx
    sar r10, 16
    shrd rax, rdx, 16

    ; Saturate if the shifted result exceeds signed 64-bit.
    mov r11, rax
    sar r11, 63
    cmp r10, r11
    je .weight_store

    test r10, r10
    js .weight_negative_overflow

    mov rax, 0x7FFFFFFFFFFFFFFF
    jmp .weight_store

.weight_negative_overflow:
    mov rax, 0x8000000000000000

.weight_store:
    mov [r12 + r9*8], rax
    inc r9
    jmp .weight_input_loop

.weight_next_neuron:
    lea r12, [r12 + r15*8]
    inc r8
    jmp .weight_neuron_loop

.weight_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx

    xor eax, eax
    ret

.weight_invalid:
    mov rax, -1
    ret


; ------------------------------------------------------------
; Bias gradients
; RDI = delta vector
; RSI = destination bias-gradient vector
; RDX = neuron count
; bias_gradient[j] = delta[j]
; Returns RAX=0 success, RAX=-1 invalid arguments
; ------------------------------------------------------------
aegis_ai_backprop_bias_gradients_q16:
    test rdx, rdx
    jz .bias_success
    test rdi, rdi
    jz .bias_invalid
    test rsi, rsi
    jz .bias_invalid

    mov rcx, rdx
    rep movsq

.bias_success:
    xor eax, eax
    ret

.bias_invalid:
    mov rax, -1
    ret


times 45056-($-$$) db 0

; ============================================================
; AEGIS AI LOSS ENGINE - Q16.16
; Calling convention:
; MAE/MSE: RDI=prediction ptr, RSI=target ptr, RDX=count
; Return: RAX=Q16.16 loss, RCX=status
; Huber/SmoothL1: RDI=Q16.16 error, RSI=Q16.16 delta
; Hinge: RDI=Q16.16 score, RSI=Q16.16 label (+1 or -1)
; ============================================================

aegis_ai_loss_mae_q16:
    xor eax, eax
    xor ecx, ecx
    test rdi, rdi
    jz .mae_fixed_done
    test rsi, rsi
    jz .mae_fixed_done
    test rdx, rdx
    jz .mae_fixed_done
    cmp rdx, 4096
    ja .mae_fixed_done
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov rbx, rdx
    xor r8, r8
.mae_fixed_loop:
    mov rdi, [r12]
    mov rsi, [r13]
    call aegis_ai_q16_abs_diff
    test rax, rax
    js .mae_fixed_overflow
    add r8, rax
    jo .mae_fixed_overflow
    add r12, 8
    add r13, 8
    dec rbx
    jnz .mae_fixed_loop
    mov rax, r8
    cqo
    idiv r14
    mov ecx, 1
    jmp .mae_fixed_exit
.mae_fixed_overflow:
    mov rax, 0x7FFFFFFFFFFFFFFF
    mov ecx, 1
.mae_fixed_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
.mae_fixed_done:
    ret
aegis_ai_loss_mse_q16:
    xor eax, eax
    xor ecx, ecx
    test rdi, rdi
    jz .mse_fixed_done
    test rsi, rsi
    jz .mse_fixed_done
    test rdx, rdx
    jz .mse_fixed_done
    cmp rdx, 1024
    ja .mse_fixed_done
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov rbx, rdx
    xor r8, r8
.mse_fixed_loop:
    mov rdi, [r12]
    mov rsi, [r13]
    call aegis_ai_q16_abs_diff
    mov rdi, rax
    mov rsi, rax
    call aegis_ai_q16_mul
    test rax, rax
    js .mse_fixed_overflow
    add r8, rax
    jo .mse_fixed_overflow
    add r12, 8
    add r13, 8
    dec rbx
    jnz .mse_fixed_loop
    mov rax, r8
    cqo
    idiv r14
    mov ecx, 1
    jmp .mse_fixed_exit
.mse_fixed_overflow:
    mov rax, 0x7FFFFFFFFFFFFFFF
    mov ecx, 1
.mse_fixed_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
.mse_fixed_done:
    ret
aegis_ai_loss_huber_q16:
    xor ecx, ecx
    test rsi, rsi
    jle .huber_fixed_invalid
    mov rax, rdi
    test rax, rax
    jns .huber_fixed_abs
    neg rax
    jo .huber_fixed_invalid
.huber_fixed_abs:
    cmp rax, rsi
    ja .huber_fixed_linear
    mov rdi, rax
    mov rsi, rax
    call aegis_ai_q16_mul
    test rax, rax
    js .huber_fixed_invalid
    mov rdi, rax
    mov rsi, 131072
    call aegis_ai_q16_div
    mov ecx, 1
    ret
.huber_fixed_linear:
    mov r8, rax
    mov rdi, rsi
    mov rsi, rsi
    call aegis_ai_q16_mul
    test rax, rax
    js .huber_fixed_invalid
    mov r9, rax
    mov rdi, r8
    sub rdi, rsi
    mov rsi, rsi
    call aegis_ai_q16_mul
    add rax, r9
    jo .huber_fixed_invalid
    mov rdi, rax
    mov rsi, 131072
    call aegis_ai_q16_div
    mov ecx, 1
    ret
.huber_fixed_invalid:
    xor eax, eax
    ret
aegis_ai_loss_smooth_l1_q16:
    jmp aegis_ai_loss_huber_q16
aegis_ai_loss_hinge_q16:
    xor ecx, ecx
    cmp rsi, 0
    je .hinge_invalid
    mov rax, rdi
    imul rax, rsi
    sar rax, 16
    mov r8, 65536
    sub r8, rax
    jle .hinge_zero
    mov rax, r8
    mov ecx, 1
    ret
.hinge_zero:
    xor eax, eax
    mov ecx, 1
    ret
.hinge_invalid:
    xor eax, eax
    ret

; RDI=accumulator pointer, RSI=loss
aegis_ai_loss_accumulate_q16:
    xor eax, eax
    test rdi, rdi
    jz .loss_acc_done
    mov rax, [rdi]
    add rax, rsi
    jo .loss_acc_overflow
    mov [rdi], rax
    mov eax, 1
    ret
.loss_acc_overflow:
    mov rax, 0x7FFFFFFFFFFFFFFF
    mov [rdi], rax
    mov eax, 1
.loss_acc_done:
    ret

; RDI=sum pointer, RSI=count
aegis_ai_loss_average_q16:
    xor eax, eax
    xor ecx, ecx
    test rdi, rdi
    jz .loss_avg_done
    test rsi, rsi
    jz .loss_avg_done
    mov rax, [rdi]
    cqo
    idiv rsi
    mov ecx, 1
.loss_avg_done:
    ret

; RDI=accumulator pointer
aegis_ai_loss_reset:
    xor eax, eax
    test rdi, rdi
    jz .loss_reset_done
    mov qword [rdi], 0
    mov eax, 1
.loss_reset_done:
    ret

; RDI=loss value, RSI=maximum allowed nonnegative loss
aegis_ai_loss_validate:
    xor eax, eax
    test rdi, rdi
    js .loss_validate_done
    test rsi, rsi
    js .loss_validate_done
    cmp rdi, rsi
    ja .loss_validate_done
    mov eax, 1
.loss_validate_done:
    ret

; RDI=loss A, RSI=loss B
; RAX=-1 if A<B, 0 if equal, 1 if A>B
aegis_ai_loss_compare_q16:
    xor eax, eax
    cmp rdi, rsi
    setg al
    setl dl
    movzx edx, dl
    sub eax, edx
    ret


; ============================================================
; AEGIS AI BACKPROPAGATION - Q16.16
; Q16.16 values are signed 64-bit integers.
; ============================================================

; RDI=prediction, RSI=target
; RAX=output delta (prediction-target), RCX=status
aegis_ai_backprop_output_delta_q16:
    xor ecx, ecx
    mov rdi, rdi
    mov rsi, rsi
    call aegis_ai_q16_sub_sat
    mov ecx, 1
    ret

; RDI=next-layer delta array
; RSI=next-layer weight matrix (row-major)
; RDX=output neuron count
; RCX=weight row stride / current neuron index
; R8=current neuron index
; R9=next-layer neuron count
; RAX=weighted delta sum, R10=status
aegis_ai_backprop_hidden_delta_q16:
    xor eax, eax
    xor r10d, r10d
    test rdi, rdi
    jz .bphd_done
    test rsi, rsi
    jz .bphd_done
    test r9, r9
    jz .bphd_done
    cmp r9, 4096
    ja .bphd_done
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi
    mov rbx, r9
    xor r11, r11
.bphd_loop:
    mov rdi, [r12]
    mov rax, rbx
    dec rax
    sub rax, rbx
    ; Current-neuron weight offset = neuron_index * 8.
    mov rax, r8
    shl rax, 3
    add rax, r13
    mov rsi, [rax]
    call aegis_ai_q16_mul
    add r11, rax
    jo .bphd_overflow
    add r12, 8
    add r13, rcx
    dec rbx
    jnz .bphd_loop
    mov rax, r11
    mov r10d, 1
    jmp .bphd_exit
.bphd_overflow:
    mov rax, 0x7FFFFFFFFFFFFFFF
    mov r10d, 1
.bphd_exit:
    pop r13
    pop r12
    pop rbx
.bphd_done:
    ret

; RDI=activation output
; RAX=ReLU derivative (1.0 or 0.0)
aegis_ai_backprop_relu_derivative_q16:
    xor eax, eax
    test rdi, rdi
    jle .bprd_done
    mov eax, 65536
.bprd_done:
    ret

; RDI=tanh output in Q16.16
; derivative = 1 - y*y
aegis_ai_backprop_tanh_derivative_q16:
    mov rsi, rdi
    mov rdi, rdi
    call aegis_ai_q16_mul
    mov rdi, 65536
    mov rsi, rax
    call aegis_ai_q16_sub_sat
    ret

; RDI=sigmoid output in Q16.16
; derivative = y * (1-y)
aegis_ai_backprop_sigmoid_derivative_q16:
    mov rsi, rdi
    mov rdi, 65536
    call aegis_ai_q16_sub_sat
    mov rsi, rax
    mov rdi, rdi
    call aegis_ai_q16_mul
    ret

; RDI=delta, RSI=input activation
; RAX=weight gradient
aegis_ai_backprop_weight_gradient_q16:
    jmp aegis_ai_q16_mul

; RDI=delta
; RAX=bias gradient
aegis_ai_backprop_bias_gradient_q16:
    mov rax, rdi
    ret

; RDI=delta, RSI=weight
; RAX=input gradient
aegis_ai_backprop_input_gradient_q16:
    jmp aegis_ai_q16_mul

; RDI=gradient array, RSI=delta array
; RDX=count
; Adds RSI[i] into RDI[i] using saturating addition.
; RAX=1 success, 0 invalid
aegis_ai_backprop_gradient_accumulate_q16:
    xor eax, eax
    test rdi, rdi
    jz .bpgacc_done
    test rsi, rsi
    jz .bpgacc_done
    test rdx, rdx
    jz .bpgacc_done
    cmp rdx, 4096
    ja .bpgacc_done
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi
    mov rbx, rdx
.bpgacc_loop:
    mov rdi, [r12]
    mov rsi, [r13]
    call aegis_ai_q16_add_sat
    mov [r12], rax
    add r12, 8
    add r13, 8
    dec rbx
    jnz .bpgacc_loop
    mov eax, 1
    pop r13
    pop r12
    pop rbx
.bpgacc_done:
    ret

; RDI=delta ptr, RSI=weight ptr, RDX=activation ptr
; RCX=neuron count, R8=input count
; RAX=1 valid, 0 invalid
aegis_ai_backprop_validate:
    xor eax, eax
    test rdi, rdi
    jz .bpv_done
    test rsi, rsi
    jz .bpv_done
    test rdx, rdx
    jz .bpv_done
    test rcx, rcx
    jz .bpv_done
    test r8, r8
    jz .bpv_done
    cmp rcx, 4096
    ja .bpv_done
    cmp r8, 4096
    ja .bpv_done
    mov eax, 1
.bpv_done:
    ret


; ============================================================
; AEGIS AI OPTIMIZER ENGINE - Q16.16
; ============================================================

; RDI=weights, RSI=gradients, RDX=learning_rate, RCX=count
; weights[i] -= gradients[i] * learning_rate
; RAX=1 success, 0 invalid
aegis_ai_optimizer_sgd_q16:
    xor eax, eax
    test rdi, rdi
    jz .sgd_done
    test rsi, rsi
    jz .sgd_done
    test rcx, rcx
    jz .sgd_done
    cmp rcx, 4096
    ja .sgd_done
    test rdx, rdx
    jle .sgd_done
    cmp rdx, 65536
    ja .sgd_done
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov rbx, rcx
.sgd_loop:
    mov rdi, [r13]
    mov rsi, r14
    call aegis_ai_q16_mul
    mov rdi, [r12]
    mov rsi, rax
    call aegis_ai_q16_sub_sat
    mov [r12], rax
    add r12, 8
    add r13, 8
    dec rbx
    jnz .sgd_loop
    mov eax, 1
    pop r14
    pop r13
    pop r12
    pop rbx
.sgd_done:
    ret

; RDI=velocity buffer, RSI=count
; Initializes momentum state to zero.
aegis_ai_optimizer_momentum_init:
    test rdi, rdi
    jz .mom_init_fail
    test rsi, rsi
    jz .mom_init_fail
    cmp rsi, 4096
    ja .mom_init_fail
    push rdi
    mov rcx, rsi
    xor eax, eax
    rep stosq
    pop rdi
    mov eax, 1
    ret
.mom_init_fail:
    xor eax, eax
    ret

; RDI=velocity, RSI=gradient, RDX=beta Q16.16
; RCX=count
; velocity = beta*velocity + (1-beta)*gradient
aegis_ai_optimizer_momentum_q16:
    test rdi, rdi
    jz .mom_fail
    test rsi, rsi
    jz .mom_fail
    test rcx, rcx
    jz .mom_fail
    cmp rcx, 4096
    ja .mom_fail
    cmp rdx, 0
    jl .mom_fail
    cmp rdx, 65536
    ja .mom_fail
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    mov rbx, 65536
    sub rbx, r14
.mom_loop:
    mov rdi, [r12]
    mov rsi, r14
    call aegis_ai_q16_mul
    mov r8, rax
    mov rdi, [r13]
    mov rsi, rbx
    call aegis_ai_q16_mul
    mov rdi, r8
    mov rsi, rax
    call aegis_ai_q16_add_sat
    mov [r12], rax
    add r12, 8
    add r13, 8
    dec r15
    jnz .mom_loop
    mov eax, 1
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.mom_fail:
    xor eax, eax
    ret

; RDI=first moment, RSI=second moment, RDX=count
aegis_ai_optimizer_adam_init:
    test rdi, rdi
    jz .adam_init_fail
    test rsi, rsi
    jz .adam_init_fail
    test rdx, rdx
    jz .adam_init_fail
    cmp rdx, 4096
    ja .adam_init_fail
    push rdi
    push rsi
    mov rcx, rdx
    xor eax, eax
    rep stosq
    pop rdi
    mov rcx, rdx
    xor eax, eax
    rep stosq
    pop rdi
    mov eax, 1
    ret
.adam_init_fail:
    xor eax, eax
    ret

; RDI=m, RSI=v, RDX=gradient, RCX=beta1, R8=beta2, R9=count
; m=beta1*m+(1-beta1)*g
; v=beta2*v+(1-beta2)*g*g
aegis_ai_optimizer_adam_moments_q16:
    test rdi, rdi
    jz .adam_mom_fail
    test rsi, rsi
    jz .adam_mom_fail
    test rdx, rdx
    jz .adam_mom_fail
    test r9, r9
    jz .adam_mom_fail
    cmp r9, 4096
    ja .adam_mom_fail
    cmp rcx, 0
    jl .adam_mom_fail
    cmp rcx, 65536
    ja .adam_mom_fail
    cmp r8, 0
    jl .adam_mom_fail
    cmp r8, 65536
    ja .adam_mom_fail
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, r9
    mov r10, rcx
    mov r11, r8
.adam_mom_loop:
    mov rdi, [r12]
    mov rsi, r10
    call aegis_ai_q16_mul
    mov rbx, rax
    mov rdi, [r14]
    mov rsi, 65536
    sub rsi, r10
    call aegis_ai_q16_mul
    mov rdi, rbx
    mov rsi, rax
    call aegis_ai_q16_add_sat
    mov [r12], rax

    mov rdi, [r14]
    mov rsi, [r14]
    call aegis_ai_q16_mul
    mov rbx, rax
    mov rdi, [r13]
    mov rsi, r11
    call aegis_ai_q16_mul
    mov rdi, rbx
    mov rsi, 65536
    sub rsi, r11
    mov rdi, rax
    call aegis_ai_q16_mul
    mov rdi, [r13]
    mov rsi, rax
    call aegis_ai_q16_add_sat
    mov [r13], rax

    add r12, 8
    add r13, 8
    add r14, 8
    dec r15
    jnz .adam_mom_loop
    mov eax, 1
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.adam_mom_fail:
    xor eax, eax
    ret

; RDI=moment, RSI=beta^step Q16.16
; RAX=moment/(1-beta^step), RCX=status
aegis_ai_optimizer_adam_bias_correction_q16:
    xor ecx, ecx
    test rdi, rdi
    jz .adam_bc_fail
    cmp rsi, 65535
    ja .adam_bc_fail
    mov r8, 65536
    sub r8, rsi
    test r8, r8
    jz .adam_bc_fail
    mov rsi, r8
    call aegis_ai_q16_div
    mov ecx, 1
    ret
.adam_bc_fail:
    xor eax, eax
    ret

; RDI=weights, RSI=corrected m, RDX=corrected v
; RCX=learning rate, R8=epsilon, R9=count
; Update uses m/(sqrt(v)+epsilon); square root supplied separately.
aegis_ai_optimizer_adam_update_q16:
    xor eax, eax
    test rdi, rdi
    jz .adam_up_done
    test rsi, rsi
    jz .adam_up_done
    test rdx, rdx
    jz .adam_up_done
    test r9, r9
    jz .adam_up_done
    cmp r9, 4096
    ja .adam_up_done
    test rcx, rcx
    jle .adam_up_done
    test r8, r8
    jle .adam_up_done
    ; Deliberately refuse update until a verified Q16 sqrt routine exists.
    ret
.adam_up_done:
    ret

; RDI=current LR, RSI=decay factor Q16.16
; RAX=new LR, RCX=status
aegis_ai_optimizer_lr_decay_q16:
    xor ecx, ecx
    test rdi, rdi
    jle .lr_decay_fail
    cmp rsi, 0
    jl .lr_decay_fail
    cmp rsi, 65536
    ja .lr_decay_fail
    call aegis_ai_q16_mul
    mov ecx, 1
    ret
.lr_decay_fail:
    xor eax, eax
    ret

; RDI=gradient buffer, RSI=count, RDX=max absolute value
; Clips each element to [-max,+max].
aegis_ai_optimizer_clip_gradient_q16:
    xor eax, eax
    test rdi, rdi
    jz .clip_grad_done
    test rsi, rsi
    jz .clip_grad_done
    cmp rsi, 4096
    ja .clip_grad_done
    test rdx, rdx
    jle .clip_grad_done
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi
    mov rbx, rdx
.clip_grad_loop:
    mov rax, [r12]
    mov rdx, rbx
    cmp rax, rdx
    jle .clip_grad_lower
    mov [r12], rdx
    jmp .clip_grad_next
.clip_grad_lower:
    mov rdx, rbx
    neg rdx
    cmp rax, rdx
    jge .clip_grad_next
    mov [r12], rdx
.clip_grad_next:
    add r12, 8
    dec r13
    jnz .clip_grad_loop
    mov eax, 1
    pop r13
    pop r12
    pop rbx
.clip_grad_done:
    ret

; RDI=state pointer, RSI=state bytes, RDX=required bytes
; RAX=1 if state has sufficient declared size.
aegis_ai_optimizer_state_validate:
    xor eax, eax
    test rdi, rdi
    jz .opt_state_done
    test rsi, rsi
    jz .opt_state_done
    test rdx, rdx
    jz .opt_state_done
    cmp rsi, rdx
    jb .opt_state_done
    mov eax, 1
.opt_state_done:
    ret

; ===== AEGIS AI TRAINING COMPLETION =====

aegis_ai_epoch_state_init:
    xor eax, eax
    test rdi, rdi
    jz .esi_done
    test rsi, rsi
    jz .esi_done
    cmp rsi, 100000
    ja .esi_done
    mov qword [rdi], 0
    mov [rdi+8], rsi
    mov qword [rdi+16], 0
    mov qword [rdi+24], 0
    mov eax, 1
.esi_done:
    ret

aegis_ai_epoch_complete:
    xor eax, eax
    test rdi, rdi
    jz .ec_done
    mov r8, [rdi]
    cmp r8, [rdi+8]
    jae .ec_done
    inc qword [rdi]
    mov qword [rdi+16], 0
    mov qword [rdi+24], 0
    mov eax, 1
.ec_done:
    ret

aegis_ai_metrics_accumulate:
    xor eax, eax
    test rdi, rdi
    jz .ma_done
    test rcx, rcx
    jz .ma_done
    mov r8, [rdi]
    add r8, rsi
    jo .ma_done
    mov r9, [rdi+8]
    add r9, rdx
    jc .ma_done
    mov r10, [rdi+16]
    add r10, rcx
    jc .ma_done
    mov [rdi], r8
    mov [rdi+8], r9
    mov [rdi+16], r10
    mov eax, 1
.ma_done:
    ret

aegis_ai_validation_compare:
    xor eax, eax
    cmp rdi, rsi
    jae .vc_done
    mov eax, 1
.vc_done:
    ret

aegis_ai_early_stopping_update:
    xor eax, eax
    xor ecx, ecx
    test rdi, rdi
    jz .esu_done
    test rdx, rdx
    jz .esu_done
    mov r10, [rdi+16]
    test r10, r10
    jz .esu_init
    cmp rsi, [rdi]
    jae .esu_no_improve
    mov [rdi], rsi
    mov qword [rdi+8], 0
    mov [rdi+16], rdx
    mov eax, 1
    mov ecx, 1
    ret
.esu_init:
    mov [rdi], rsi
    mov qword [rdi+8], 0
    mov [rdi+16], rdx
    mov eax, 1
    mov ecx, 1
    ret
.esu_no_improve:
    cmp qword [rdi+8], -1
    je .esu_stop
    inc qword [rdi+8]
    mov rax, [rdi+8]
    cmp rax, r10
    jae .esu_stop
    mov eax, 1
    ret
.esu_stop:
    xor eax, eax
.esu_done:
    ret

aegis_ai_checkpoint_copy:
    xor eax, eax
    test rdi, rdi
    jz .cc_done
    test rsi, rsi
    jz .cc_done
    test rdx, rdx
    jz .cc_done
    cmp rdx, 65536
    ja .cc_done
    cmp rdi, rsi
    je .cc_success
    jb .cc_forward
    mov r8, rdx
    shl r8, 3
    jc .cc_done
    add rdi, r8
    jc .cc_done
    add rsi, r8
    jc .cc_done
    std
    sub rdi, 8
    sub rsi, 8
    mov rcx, rdx
    rep movsq
    cld
    jmp .cc_success
.cc_forward:
    mov rcx, rdx
    cld
    rep movsq
.cc_success:
    mov eax, 1
.cc_done:
    cld
    ret

aegis_ai_training_self_test:
    mov rdi, 10
    mov rsi, 4
    mov rdx, 20
    mov r8, 65536
    call aegis_ai_training_config_validate
    test eax, eax
    jz .tst_fail
    mov rdi, 10
    mov rsi, 20
    call aegis_ai_validation_compare
    test eax, eax
    jz .tst_fail
    mov eax, 1
    ret
.tst_fail:
    xor eax, eax
    ret


; ============================================================
; AEGIS AI TRAINING / OPTIMIZER V2
; Q16.16, 64-bit NASM
; ============================================================

; 1. RDI=gradient buffer, RSI=count
aegis_ai_batch_gradient_zero_v2:
    test rsi, rsi
    jz .done
    test rdi, rdi
    jz .bad
    xor eax, eax
.loop:
    mov [rdi], rax
    add rdi, 8
    dec rsi
    jnz .loop
.done:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 2. RDI=accumulator, RSI=gradient, RDX=count
aegis_ai_batch_gradient_accumulate_v2:
    test rdx, rdx
    jz .done
    test rdi, rdi
    jz .bad
    test rsi, rsi
    jz .bad
.loop:
    mov rax, [rsi]
    add [rdi], rax
    add rdi, 8
    add rsi, 8
    dec rdx
    jnz .loop
.done:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 3. RDI=gradient buffer, RSI=count, RDX=sample count
aegis_ai_batch_gradient_average_v2:
    test rsi, rsi
    jz .done
    test rdx, rdx
    jz .bad
    test rdi, rdi
    jz .bad
    push rbx
    mov rbx, rdx
.loop:
    mov rax, [rdi]
    cqo
    idiv rbx
    mov [rdi], rax
    add rdi, 8
    dec rsi
    jnz .loop
    pop rbx
.done:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 4. RDI=batch state, RSI=gradient ptr, RDX=gradient count, RCX=batch target
; state: +0 magic, +8 target, +16 seen, +24 gradient ptr, +32 gradient count
aegis_ai_batch_state_init_v2:
    test rdi, rdi
    jz .bad
    test rsi, rsi
    jz .bad
    test rdx, rdx
    jz .bad
    test rcx, rcx
    jz .bad
    mov rax, 0x4145474241545632
    mov [rdi], rax
    mov [rdi+8], rcx
    mov qword [rdi+16], 0
    mov [rdi+24], rsi
    mov [rdi+32], rdx
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 5. RDI=batch state; resets sample count and gradient buffer
aegis_ai_batch_state_reset_v2:
    test rdi, rdi
    jz .bad
    mov rax, 0x4145474241545632
    cmp [rdi], rax
    jne .bad
    mov qword [rdi+16], 0
    mov rdi, [rdi+24]
    mov rcx, [rdi+0] 
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 6. RDI=batch state; increments sample count
aegis_ai_batch_state_add_sample_v2:
    test rdi, rdi
    jz .bad
    mov rax, 0x4145474241545632
    cmp [rdi], rax
    jne .bad
    mov rax, [rdi+16]
    cmp rax, [rdi+8]
    jae .bad
    inc qword [rdi+16]
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 7. RDI=batch state; returns RAX=1 ready, 0 not ready, -1 invalid
aegis_ai_batch_state_ready_v2:
    test rdi, rdi
    jz .bad
    mov rax, 0x4145474241545632
    cmp [rdi], rax
    jne .bad
    mov rax, [rdi+16]
    cmp rax, [rdi+8]
    jb .not_ready
    mov eax, 1
    ret
.not_ready:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 8. RDI=first moment buffer, RSI=second moment buffer, RDX=count
aegis_ai_optimizer_state_init_v2:
    test rdx, rdx
    jz .done
    test rdi, rdi
    jz .bad
    test rsi, rsi
    jz .bad
.loop:
    mov qword [rdi], 0
    mov qword [rsi], 0
    add rdi, 8
    add rsi, 8
    dec rdx
    jnz .loop
.done:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 9. RDI=optimizer step counter
aegis_ai_optimizer_step_increment_v2:
    test rdi, rdi
    jz .bad
    cmp qword [rdi], -1
    je .bad
    inc qword [rdi]
    mov rax, [rdi]
    ret
.bad:
    mov rax, -1
    ret

; 10. RDI=momentum buffer, RSI=gradient buffer, RDX=count, RCX=beta Q16.16
; m = beta*m + (1-beta)*gradient
aegis_ai_momentum_update_v2:
    test rdx, rdx
    jz .done
    test rdi, rdi
    jz .bad
    test rsi, rsi
    jz .bad
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi
    mov rbx, rdx
    mov r8, rcx
    mov r9, 0x10000
    sub r9, r8
.loop:
    mov rax, [r12]
    imul r8
    shrd rax, rdx, 16
    mov r10, rax
    mov rax, [r13]
    imul r9
    shrd rax, rdx, 16
    add rax, r10
    mov [r12], rax
    add r12, 8
    add r13, 8
    dec rbx
    jnz .loop
    pop r13
    pop r12
    pop rbx
.done:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 11. RDI=weights, RSI=momentum, RDX=count, RCX=learning rate Q16.16
; weights -= learning_rate * momentum
aegis_ai_momentum_apply_v2:
    test rdx, rdx
    jz .done
    test rdi, rdi
    jz .bad
    test rsi, rsi
    jz .bad
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi
    mov rbx, rdx
    mov r8, rcx
.loop:
    mov rax, [r13]
    imul r8
    shrd rax, rdx, 16
    sub [r12], rax
    add r12, 8
    add r13, 8
    dec rbx
    jnz .loop
    pop r13
    pop r12
    pop rbx
.done:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 12. Adam first moment: RDI=m, RSI=g, RDX=count, RCX=beta1 Q16.16
aegis_ai_adam_first_moment_v2:
    test rdx, rdx
    jz .done
    test rdi, rdi
    jz .bad
    test rsi, rsi
    jz .bad
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi
    mov rbx, rdx
    mov r8, rcx
    mov r9, 0x10000
    sub r9, r8
.loop:
    mov rax, [r12]
    imul r8
    shrd rax, rdx, 16
    mov r10, rax
    mov rax, [r13]
    imul r9
    shrd rax, rdx, 16
    add rax, r10
    mov [r12], rax
    add r12, 8
    add r13, 8
    dec rbx
    jnz .loop
    pop r13
    pop r12
    pop rbx
.done:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 13. Adam second moment: RDI=v, RSI=g, RDX=count, RCX=beta2 Q16.16
aegis_ai_adam_second_moment_v2:
    test rdx, rdx
    jz .done
    test rdi, rdi
    jz .bad
    test rsi, rsi
    jz .bad
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi
    mov rbx, rdx
    mov r8, rcx
    mov r9, 0x10000
    sub r9, r8
.loop:
    mov rax, [r12]
    imul r8
    shrd rax, rdx, 16
    mov r10, rax
    mov rax, [r13]
    imul rax
    shrd rax, rdx, 16
    imul r9
    shrd rax, rdx, 16
    add rax, r10
    mov [r12], rax
    add r12, 8
    add r13, 8
    dec rbx
    jnz .loop
    pop r13
    pop r12
    pop rbx
.done:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 14. RDI=moment buffer, RSI=output, RDX=count, RCX=bias correction factor Q16.16
aegis_ai_adam_bias_correct_v2:
    test rdx, rdx
    jz .done
    test rdi, rdi
    jz .bad
    test rsi, rsi
    jz .bad
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi
    mov rbx, rdx
    mov r8, rcx
.loop:
    mov rax, [r12]
    imul r8
    shrd rax, rdx, 16
    mov [r13], rax
    add r12, 8
    add r13, 8
    dec rbx
    jnz .loop
    pop r13
    pop r12
    pop rbx
.done:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 15. Adam parameter update
; RDI=weights, RSI=m_hat, RDX=v_hat, RCX=count, R8=learning rate, R9=epsilon
; Uses integer sqrt approximation input: denominator must be precomputed in v_hat buffer.
; This routine applies lr*m_hat/(v_hat+epsilon).
aegis_ai_adam_apply_v2:
    test rcx, rcx
    jz .done
    test rdi, rdi
    jz .bad
    test rsi, rsi
    jz .bad
    test rdx, rdx
    jz .bad
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    mov rbx, r8
.loop:
    mov r10, [r14]
    add r10, r9
    test r10, r10
    jle .bad_restore
    mov rax, [r13]
    shld rdx, rax, 16
    shl rax, 16
    idiv r10
    imul rbx
    shrd rax, rdx, 16
    sub [r12], rax
    add r12, 8
    add r13, 8
    add r14, 8
    dec r15
    jnz .loop
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
.done:
    xor eax, eax
    ret
.bad_restore:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
.bad:
    mov rax, -1
    ret

; 16. Q16.16 sqrt approximation: RDI=input, returns RAX=sqrt(input)
; Newton iteration, nonnegative values only.
aegis_ai_sqrt_q16_v2:
    test rdi, rdi
    js .bad
    test rdi, rdi
    jz .zero
    mov rax, rdi
    shr rax, 1
    add rax, 0x8000
    mov rcx, 12
.iter:
    test rax, rax
    jz .bad
    mov rdx, rdi
    shl rdx, 16
    mov r8, rax
    mov rax, rdx
    xor edx, edx
    div r8
    add rax, r8
    shr rax, 1
    dec rcx
    jnz .iter
    ret
.zero:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 17. RDI=epoch state; initializes epoch index, sample count and loss sum
aegis_ai_training_epoch_init_v2:
    test rdi, rdi
    jz .bad
    mov qword [rdi], 0
    mov qword [rdi+8], 0
    mov qword [rdi+16], 0
    mov qword [rdi+24], 0
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 18. RDI=epoch state, RSI=sample count, RDX=loss Q16.16
aegis_ai_training_epoch_record_v2:
    test rdi, rdi
    jz .bad
    add [rdi+8], rsi
    add [rdi+16], rdx
    inc qword [rdi+24]
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 19. RDI=early-stop state, RSI=current loss, RDX=patience
; state: +0 best loss, +8 stale epochs, +16 stop flag
aegis_ai_early_stopping_v2:
    test rdi, rdi
    jz .bad
    test rdx, rdx
    jz .bad
    mov rax, [rdi]
    cmp rax, rsi
    jle .stale
    mov [rdi], rsi
    mov qword [rdi+8], 0
    mov qword [rdi+16], 0
    xor eax, eax
    ret
.stale:
    inc qword [rdi+8]
    mov qword [rdi+16], 0
    mov rax, [rdi+8]
    cmp rax, rdx
    jb .continue
    mov qword [rdi+16], 1
.continue:
    mov rax, [rdi+16]
    ret
.bad:
    mov rax, -1
    ret

; 20. RDI=batch state; returns 1 if ready, 0 otherwise, -1 invalid
aegis_ai_training_batch_complete_v2:
    jmp aegis_ai_batch_state_ready_v2

; ============================================================
; END AEGIS AI TRAINING / OPTIMIZER V2
; ============================================================


; ============================================================
; AEGIS AI OPTIMIZER V3 - Q16.16
; ============================================================

; 1. Saturating signed Q16.16 multiply
; RDI=a, RSI=b, returns RAX
aegis_ai_q16_mul_sat_v3:
    mov rax, rdi
    imul rsi
    mov r8, rdx
    sar r8, 16
    shrd rax, rdx, 16
    mov r9, rax
    sar r9, 63
    cmp r8, r9
    je .ok
    test r8, r8
    js .negative
    mov rax, 0x7FFFFFFFFFFFFFFF
    ret
.negative:
    mov rax, 0x8000000000000000
    ret
.ok:
    ret

; 2. Absolute value with saturation
; RDI=value, returns RAX
aegis_ai_abs_sat_v3:
    mov rax, rdi
    test rax, rax
    jns .done
    neg rax
    jno .done
    mov rax, 0x7FFFFFFFFFFFFFFF
.done:
    ret

; 3. Q16.16 square
; RDI=value, returns RAX
aegis_ai_square_q16_v3:
    mov rsi, rdi
    jmp aegis_ai_q16_mul_sat_v3

; 4. Integer square root of unsigned Q32.32; returns Q16.16
; RDI=value, returns RAX
aegis_ai_sqrt_q16_v3:
    test rdi, rdi
    js .bad
    test rdi, rdi
    jz .zero
    mov r8, rdi
    shl r8, 16
    xor r9d, r9d
    mov r10, 1
    shl r10, 62
.adjust:
    cmp r10, r8
    jbe .iterate
    shr r10, 2
    jmp .adjust
.iterate:
    test r10, r10
    jz .done
    lea r11, [r9+r10]
    cmp r8, r11
    jb .reduce
    sub r8, r11
    shr r9, 1
    add r9, r10
    jmp .next
.reduce:
    shr r9, 1
.next:
    shr r10, 2
    jmp .iterate
.done:
    mov rax, r9
    ret
.zero:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 5. Adam denominator: RDI=v_hat, RSI=epsilon Q16.16
; returns sqrt(v_hat)+epsilon
aegis_ai_adam_denominator_v3:
    test rdi, rdi
    js .bad
    mov r8, rsi
    call aegis_ai_sqrt_q16_v3
    test rax, rax
    js .bad
    add rax, r8
    jo .bad
    ret
.bad:
    mov rax, -1
    ret

; 6. Adam bias correction factor
; RDI=beta Q16.16, RSI=step; returns 1-beta^step
; bounded integer fixed-point exponentiation
aegis_ai_adam_bias_factor_v3:
    cmp rdi, 0
    jl .bad
    cmp rdi, 0x10000
    ja .bad
    test rsi, rsi
    jz .bad
    mov r8, rdi
    mov r9, 0x10000
    mov rcx, rsi
.pow:
    test rcx, rcx
    jz .finish
    test rcx, 1
    jz .square
    mov rax, r9
    imul r8
    shrd rax, rdx, 16
    mov r9, rax
.square:
    mov rax, r8
    imul r8
    shrd rax, rdx, 16
    mov r8, rax
    shr rcx, 1
    jmp .pow
.finish:
    mov rax, 0x10000
    sub rax, r9
    ret
.bad:
    mov rax, -1
    ret

; 7. Apply bias correction to one moment
; RDI=moment, RSI=factor, returns corrected moment
aegis_ai_adam_correct_scalar_v3:
    mov rax, rdi
    imul rsi
    shrd rax, rdx, 16
    ret

; 8. Adam update scalar
; RDI=weight, RSI=m_hat, RDX=sqrt(v_hat)+epsilon, RCX=lr
aegis_ai_adam_update_scalar_v3:
    test rdx, rdx
    jle .bad
    mov rax, rsi
    shl rax, 16
    cqo
    idiv rdx
    imul rcx
    shrd rax, rdx, 16
    mov r8, rdi
    sub r8, rax
    jo .overflow
    mov rax, r8
    ret
.overflow:
    test rax, rax
    js .negative
    mov rax, 0x7FFFFFFFFFFFFFFF
    ret
.negative:
    mov rax, 0x8000000000000000
    ret
.bad:
    mov rax, -1
    ret

; 9. Batch gradient reset with explicit count
; RDI=batch state, RSI=buffer count
aegis_ai_batch_reset_v3:
    test rdi, rdi
    jz .bad
    test rsi, rsi
    jz .bad
    mov rax, 0x4145474241545632
    cmp [rdi], rax
    jne .bad
    mov r8, [rdi+24]
    test r8, r8
    jz .bad
    mov qword [rdi+16], 0
.loop:
    mov qword [r8], 0
    add r8, 8
    dec rsi
    jnz .loop
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 10. Batch sample increment with overflow guard
; RDI=batch state
aegis_ai_batch_increment_v3:
    test rdi, rdi
    jz .bad
    mov rax, 0x4145474241545632
    cmp [rdi], rax
    jne .bad
    mov rax, [rdi+16]
    cmp rax, [rdi+8]
    jae .bad
    inc rax
    mov [rdi+16], rax
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 11. Batch remaining count
; RDI=batch state, returns RAX=remaining
aegis_ai_batch_remaining_v3:
    test rdi, rdi
    jz .bad
    mov rax, 0x4145474241545632
    cmp [rdi], rax
    jne .bad
    mov rax, [rdi+8]
    sub rax, [rdi+16]
    jnc .done
    xor eax, eax
.done:
    ret
.bad:
    mov rax, -1
    ret

; 12. Batch gradient accumulation with saturating addition
; RDI=dst, RSI=src, RDX=count
aegis_ai_gradient_accumulate_sat_v3:
    test rdx, rdx
    jz .done
    test rdi, rdi
    jz .bad
    test rsi, rsi
    jz .bad
.loop:
    mov rax, [rdi]
    add rax, [rsi]
    jno .store
    mov rdx, [rdi]
    js .negative
    mov rax, 0x7FFFFFFFFFFFFFFF
    jmp .store
.negative:
    mov rax, 0x8000000000000000
.store:
    mov [rdi], rax
    add rdi, 8
    add rsi, 8
    dec rdx
    jnz .loop
.done:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 13. Gradient normalize
; RDI=buffer, RSI=count, RDX=divisor
aegis_ai_gradient_normalize_v3:
    test rsi, rsi
    jz .done
    test rdi, rdi
    jz .bad
    test rdx, rdx
    jz .bad
    push rbx
    mov rbx, rdx
.loop:
    mov rax, [rdi]
    cqo
    idiv rbx
    mov [rdi], rax
    add rdi, 8
    dec rsi
    jnz .loop
    pop rbx
.done:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 14. Optimizer state validate
; RDI=state, RSI=parameter count
; layout: magic, step, m ptr, v ptr, count
aegis_ai_optimizer_validate_v3:
    test rdi, rdi
    jz .bad
    mov rax, 0x4145474F50545633
    cmp [rdi], rax
    jne .bad
    cmp [rdi+32], rsi
    jne .bad
    cmp qword [rdi+16], 0
    je .bad
    cmp qword [rdi+24], 0
    je .bad
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 15. Optimizer state init
; RDI=state, RSI=m ptr, RDX=v ptr, RCX=count
aegis_ai_optimizer_init_v3:
    test rdi, rdi
    jz .bad
    test rsi, rsi
    jz .bad
    test rdx, rdx
    jz .bad
    test rcx, rcx
    jz .bad
    mov rax, 0x4145474F50545633
    mov [rdi], rax
    mov qword [rdi+8], 0
    mov [rdi+16], rsi
    mov [rdi+24], rdx
    mov [rdi+32], rcx
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 16. Optimizer step increment
; RDI=optimizer state
aegis_ai_optimizer_step_v3:
    test rdi, rdi
    jz .bad
    mov rax, 0x4145474F50545633
    cmp [rdi], rax
    jne .bad
    cmp qword [rdi+8], -1
    je .bad
    inc qword [rdi+8]
    mov rax, [rdi+8]
    ret
.bad:
    mov rax, -1
    ret

; 17. Epoch sample counter
; RDI=epoch state
aegis_ai_epoch_sample_increment_v3:
    test rdi, rdi
    jz .bad
    cmp qword [rdi+8], -1
    je .bad
    inc qword [rdi+8]
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 18. Epoch loss accumulation
; RDI=epoch state, RSI=loss Q16.16
aegis_ai_epoch_loss_accumulate_v3:
    test rdi, rdi
    jz .bad
    mov rax, [rdi+16]
    add rax, rsi
    jo .bad
    mov [rdi+16], rax
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; 19. Epoch average loss
; RDI=epoch state; returns RAX=average Q16.16
aegis_ai_epoch_average_loss_v3:
    test rdi, rdi
    jz .bad
    mov rcx, [rdi+8]
    test rcx, rcx
    jz .bad
    mov rax, [rdi+16]
    cqo
    idiv rcx
    ret
.bad:
    mov rax, -1
    ret

; 20. Training status
; RDI=batch state, RSI=epoch state
; RAX=1 batch ready, 0 pending, -1 invalid
aegis_ai_training_status_v3:
    test rdi, rdi
    jz .bad
    test rsi, rsi
    jz .bad
    mov rax, 0x4145474241545632
    cmp [rdi], rax
    jne .bad
    mov rax, [rdi+16]
    cmp rax, [rdi+8]
    jb .pending
    mov eax, 1
    ret
.pending:
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret


; AEGIS AI TRAINING ORCHESTRATION V4 - LABEL FIXED

aegis_ai_train_context_init_v4:
    test rdi,rdi
    jz near aegis_ai_train_context_init_v4_bad
    test rsi,rsi
    jz near aegis_ai_train_context_init_v4_bad
    test rdx,rdx
    jz near aegis_ai_train_context_init_v4_bad
    test rcx,rcx
    jz near aegis_ai_train_context_init_v4_bad
    mov rax,0x4145475452563401
    mov [rdi],rax
    mov [rdi+8],rsi
    mov [rdi+16],rdx
    mov qword [rdi+24],0
    mov [rdi+32],rcx
    mov qword [rdi+40],0
    mov qword [rdi+48],0
    mov qword [rdi+56],1
    mov qword [rdi+64],0
    mov qword [rdi+72],0
    mov qword [rdi+80],0
    mov qword [rdi+88],0
    mov qword [rdi+96],0
    mov qword [rdi+104],0
    xor eax,eax
    ret
aegis_ai_train_context_init_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_context_validate_v4:
    test rdi,rdi
    jz near aegis_ai_train_context_validate_v4_bad
    mov rax,0x4145475452563401
    cmp [rdi],rax
    jne near aegis_ai_train_context_validate_v4_bad
    cmp qword [rdi+8],0
    je near aegis_ai_train_context_validate_v4_bad
    cmp qword [rdi+16],0
    je near aegis_ai_train_context_validate_v4_bad
    cmp qword [rdi+32],0
    je near aegis_ai_train_context_validate_v4_bad
    xor eax,eax
    ret
aegis_ai_train_context_validate_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_model_validate_v4:
    test rdi,rdi
    jz near aegis_ai_train_model_validate_v4_bad
    jmp aegis_ai_model_validate
aegis_ai_train_model_validate_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_batch_begin_v4:
    test rdi,rdi
    jz near aegis_ai_train_batch_begin_v4_bad
    test rsi,rsi
    jz near aegis_ai_train_batch_begin_v4_bad
    mov rax,0x4145475452563401
    cmp [rdi],rax
    jne near aegis_ai_train_batch_begin_v4_bad
    mov qword [rdi+40],0
    mov qword [rdi+48],0
    mov [rdi+64],rsi
    mov qword [rdi+72],1
    xor eax,eax
    ret
aegis_ai_train_batch_begin_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_batch_add_v4:
    test rdi,rdi
    jz near aegis_ai_train_batch_add_v4_bad
    cmp qword [rdi+72],1
    jne near aegis_ai_train_batch_add_v4_bad
    mov rax,[rdi+48]
    add rax,rsi
    jo near aegis_ai_train_batch_add_v4_bad
    mov [rdi+48],rax
    inc qword [rdi+40]
    xor eax,eax
    ret
aegis_ai_train_batch_add_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_batch_finish_v4:
    test rdi,rdi
    jz near aegis_ai_train_batch_finish_v4_bad
    cmp qword [rdi+72],1
    jne near aegis_ai_train_batch_finish_v4_bad
    mov rcx,[rdi+40]
    test rcx,rcx
    jz near aegis_ai_train_batch_finish_v4_bad
    mov rax,[rdi+48]
    cqo
    idiv rcx
    mov qword [rdi+72],0
    ret
aegis_ai_train_batch_finish_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_gradient_zero_v4:
    test rdi,rdi
    jz near aegis_ai_train_gradient_zero_v4_bad
    test rsi,rsi
    jz near aegis_ai_train_gradient_zero_v4_bad
    xor eax,eax
aegis_ai_train_gradient_zero_v4_loop:
    mov [rdi],rax
    add rdi,8
    dec rsi
    jnz near aegis_ai_train_gradient_zero_v4_loop
    ret
aegis_ai_train_gradient_zero_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_gradient_accumulate_v4:
    test rdi,rdi
    jz near aegis_ai_train_gradient_accumulate_v4_bad
    test rsi,rsi
    jz near aegis_ai_train_gradient_accumulate_v4_bad
    test rdx,rdx
    jz near aegis_ai_train_gradient_accumulate_v4_bad
aegis_ai_train_gradient_accumulate_v4_loop:
    mov rax,[rdi]
    add rax,[rsi]
    jo near aegis_ai_train_gradient_accumulate_v4_bad
    mov [rdi],rax
    add rdi,8
    add rsi,8
    dec rdx
    jnz near aegis_ai_train_gradient_accumulate_v4_loop
    xor eax,eax
    ret
aegis_ai_train_gradient_accumulate_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_gradient_average_v4:
    test rdi,rdi
    jz near aegis_ai_train_gradient_average_v4_bad
    test rsi,rsi
    jz near aegis_ai_train_gradient_average_v4_bad
    test rdx,rdx
    jz near aegis_ai_train_gradient_average_v4_bad
    push rbx
    mov rbx,rdx
aegis_ai_train_gradient_average_v4_loop:
    mov rax,[rdi]
    cqo
    idiv rbx
    mov [rdi],rax
    add rdi,8
    dec rsi
    jnz near aegis_ai_train_gradient_average_v4_loop
    pop rbx
    xor eax,eax
    ret
aegis_ai_train_gradient_average_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_parameter_count_v4:
    test rdi,rdi
    jz near aegis_ai_train_parameter_count_v4_bad
    mov rax,[rdi+8]
    test rax,rax
    jz near aegis_ai_train_parameter_count_v4_bad
    mov rcx,[rdi+16]
    test rcx,rcx
    jz near aegis_ai_train_parameter_count_v4_bad
    mul rcx
    test rdx,rdx
    jnz near aegis_ai_train_parameter_count_v4_bad
    ret
aegis_ai_train_parameter_count_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_parameter_update_v4:
    test rdi,rdi
    jz near aegis_ai_train_parameter_update_v4_bad
    test rsi,rsi
    jz near aegis_ai_train_parameter_update_v4_bad
    test rdx,rdx
    jz near aegis_ai_train_parameter_update_v4_bad
    push rbx
    push r12
    push r13
    mov r12,rdi
    mov r13,rsi
    mov rbx,rdx
    mov r9,rcx
aegis_ai_train_parameter_update_v4_loop:
    mov rax,[r13]
    imul r9
    shrd rax,rdx,16
    sub [r12],rax
    jo near aegis_ai_train_parameter_update_v4_overflow
    add r12,8
    add r13,8
    dec rbx
    jnz near aegis_ai_train_parameter_update_v4_loop
    pop r13
    pop r12
    pop rbx
    xor eax,eax
    ret
aegis_ai_train_parameter_update_v4_overflow:
    pop r13
    pop r12
    pop rbx
aegis_ai_train_parameter_update_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_momentum_update_v4:
    jmp aegis_ai_momentum_apply_v2

aegis_ai_train_adam_update_v4:
    jmp aegis_ai_adam_update_scalar_v3

aegis_ai_train_loss_record_v4:
    test rdi,rdi
    jz near aegis_ai_train_loss_record_v4_bad
    mov rax,[rdi+48]
    add rax,rsi
    jo near aegis_ai_train_loss_record_v4_bad
    mov [rdi+48],rax
    xor eax,eax
    ret
aegis_ai_train_loss_record_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_epoch_begin_v4:
    test rdi,rdi
    jz near aegis_ai_train_epoch_begin_v4_bad
    mov rax,[rdi+24]
    cmp rax,[rdi+32]
    jae near aegis_ai_train_epoch_begin_v4_bad
    inc qword [rdi+24]
    mov qword [rdi+40],0
    mov qword [rdi+48],0
    mov qword [rdi+72],0
    mov qword [rdi+88],0
    xor eax,eax
    ret
aegis_ai_train_epoch_begin_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_epoch_finish_v4:
    test rdi,rdi
    jz near aegis_ai_train_epoch_finish_v4_bad
    mov rcx,[rdi+40]
    test rcx,rcx
    jz near aegis_ai_train_epoch_finish_v4_bad
    mov rax,[rdi+48]
    cqo
    idiv rcx
    ret
aegis_ai_train_epoch_finish_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_validation_record_v4:
    test rdi,rdi
    jz near aegis_ai_train_validation_record_v4_bad
    mov [rdi+80],rsi
    mov qword [rdi+88],1
    xor eax,eax
    ret
aegis_ai_train_validation_record_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_checkpoint_save_v4:
    test rdi,rdi
    jz near aegis_ai_train_checkpoint_save_v4_bad
    test rsi,rsi
    jz near aegis_ai_train_checkpoint_save_v4_bad
    test rdx,rdx
    jz near aegis_ai_train_checkpoint_save_v4_bad
    push rdi
    push rsi
    push rcx
    mov rcx,rdx
    rep movsq
    pop rcx
    pop rsi
    pop rdi
    xor eax,eax
    ret
aegis_ai_train_checkpoint_save_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_early_stop_v4:
    test rdi,rdi
    jz near aegis_ai_train_early_stop_v4_bad
    test rsi,rsi
    jz near aegis_ai_train_early_stop_v4_bad
    cmp qword [rdi+88],1
    jne near aegis_ai_train_early_stop_v4_bad
    mov rax,[rdi+80]
    cmp rax,[rdi+96]
    jge near aegis_ai_train_early_stop_v4_stale
    mov [rdi+96],rax
    mov qword [rdi+104],0
    xor eax,eax
    ret
aegis_ai_train_early_stop_v4_stale:
    inc qword [rdi+104]
    mov rax,[rdi+104]
    cmp rax,rsi
    jb near aegis_ai_train_early_stop_v4_continue
    mov eax,1
    ret
aegis_ai_train_early_stop_v4_continue:
    xor eax,eax
    ret
aegis_ai_train_early_stop_v4_bad:
    mov rax,-1
    ret

aegis_ai_train_status_v4:
    test rdi,rdi
    jz near aegis_ai_train_status_v4_bad
    mov rax,0x4145475452563401
    cmp [rdi],rax
    jne near aegis_ai_train_status_v4_bad
    cmp qword [rdi+56],0
    je near aegis_ai_train_status_v4_finished
    mov rax,[rdi+24]
    cmp rax,[rdi+32]
    jb near aegis_ai_train_status_v4_running
aegis_ai_train_status_v4_finished:
    mov eax,1
    ret
aegis_ai_train_status_v4_running:
    xor eax,eax
    ret
aegis_ai_train_status_v4_bad:
    mov rax,-1
    ret


; ============================================================
; AEGIS AI DATASET AND MINI-BATCH PIPELINE V5
;
; Dataset descriptor:
; +0  magic qword
; +8  sample_count dword
; +12 input_count dword
; +16 target_count dword
; +24 inputs pointer
; +32 targets pointer
;
; Batch context:
; +0  magic
; +8  dataset pointer
; +16 batch_size
; +24 cursor
; +32 end_index
; +40 current_index
; +48 state (0 idle, 1 active, 2 finished)
; ============================================================

; 1. Dataset sample count
; RDI=dataset, RAX=count
aegis_ai_dataset_sample_count_v5:
    test rdi,rdi
    jz near .bad
    mov rax,0x4145474953445331
    cmp [rdi],rax
    jne near .bad
    mov eax,[rdi+8]
    ret
.bad:
    mov rax,-1
    ret

; 2. Dataset input count
aegis_ai_dataset_input_count_v5:
    test rdi,rdi
    jz near .bad
    mov rax,0x4145474953445331
    cmp [rdi],rax
    jne near .bad
    mov eax,[rdi+12]
    ret
.bad:
    mov rax,-1
    ret

; 3. Dataset target count
aegis_ai_dataset_target_count_v5:
    test rdi,rdi
    jz near .bad
    mov rax,0x4145474953445331
    cmp [rdi],rax
    jne near .bad
    mov eax,[rdi+16]
    ret
.bad:
    mov rax,-1
    ret

; 4. Validate sample index
; RDI=dataset, RSI=index
aegis_ai_dataset_sample_validate_v5:
    test rdi,rdi
    jz near .bad
    mov rax,0x4145474953445331
    cmp [rdi],rax
    jne near .bad
    mov eax,[rdi+8]
    cmp rsi,rax
    jae near .bad
    xor eax,eax
    ret
.bad:
    mov rax,-1
    ret

; 5. Get input sample pointer
; RDI=dataset, RSI=index, RAX=pointer
aegis_ai_dataset_input_ptr_v5:
    test rdi,rdi
    jz near .bad
    mov rax,0x4145474953445331
    cmp [rdi],rax
    jne near .bad
    mov rax,rsi
    cmp rax,[rdi+8]
    jae near .bad
    mov rcx,[rdi+12]
    test rcx,rcx
    jz near .bad
    mul rcx
    test rdx,rdx
    jnz near .bad
    shl rax,3
    jc near .bad
    add rax,[rdi+24]
    jc near .bad
    ret
.bad:
    mov rax,-1
    ret

; 6. Get target sample pointer
; RDI=dataset, RSI=index, RAX=pointer
aegis_ai_dataset_target_ptr_v5:
    test rdi,rdi
    jz near .bad
    mov rax,0x4145474953445331
    cmp [rdi],rax
    jne near .bad
    mov rax,rsi
    cmp rax,[rdi+8]
    jae near .bad
    mov rcx,[rdi+16]
    test rcx,rcx
    jz near .bad
    mul rcx
    test rdx,rdx
    jnz near .bad
    shl rax,3
    jc near .bad
    add rax,[rdi+32]
    jc near .bad
    ret
.bad:
    mov rax,-1
    ret

; 7. Copy input sample
; RDI=dataset, RSI=index, RDX=destination
aegis_ai_dataset_input_copy_v5:
    test rdx,rdx
    jz near .bad
    push rbx
    push r12
    mov r12,rdx
    call aegis_ai_dataset_input_ptr_v5
    test rax,rax
    js near .copy_bad
    mov rbx,rax
    mov ecx,[rdi+12]
    mov rdi,rbx
    mov rsi,r12
    rep movsq
    pop r12
    pop rbx
    xor eax,eax
    ret
.copy_bad:
    pop r12
    pop rbx
.bad:
    mov rax,-1
    ret

; 8. Copy target sample
; RDI=dataset, RSI=index, RDX=destination
aegis_ai_dataset_target_copy_v5:
    test rdx,rdx
    jz near .bad
    push rbx
    push r12
    mov r12,rdx
    call aegis_ai_dataset_target_ptr_v5
    test rax,rax
    js near .copy_bad
    mov rbx,rax
    mov ecx,[rdi+16]
    mov rdi,rbx
    mov rsi,r12
    rep movsq
    pop r12
    pop rbx
    xor eax,eax
    ret
.copy_bad:
    pop r12
    pop rbx
.bad:
    mov rax,-1
    ret

; 9. Initialize batch context
; RDI=context, RSI=dataset, RDX=batch size
aegis_ai_batch_context_init_v5:
    test rdi,rdi
    jz near .bad
    test rsi,rsi
    jz near .bad
    test rdx,rdx
    jz near .bad
    mov rax,0x4145474953445331
    cmp [rsi],rax
    jne near .bad
    cmp dword [rsi+8],0
    je near .bad
    mov rax,0x4145474241543501
    mov [rdi],rax
    mov [rdi+8],rsi
    mov [rdi+16],rdx
    mov qword [rdi+24],0
    mov qword [rdi+32],0
    mov qword [rdi+40],0
    mov qword [rdi+48],0
    xor eax,eax
    ret
.bad:
    mov rax,-1
    ret

; 10. Validate batch context
; RDI=context
aegis_ai_batch_context_validate_v5:
    test rdi,rdi
    jz near .bad
    mov rax,0x4145474241543501
    cmp [rdi],rax
    jne near .bad
    cmp qword [rdi+8],0
    je near .bad
    cmp qword [rdi+16],0
    je near .bad
    mov rdx,[rdi+8]
    mov rax,0x4145474953445331
    cmp [rdx],rax
    jne near .bad
    xor eax,eax
    ret
.bad:
    mov rax,-1
    ret

; 11. Begin batch
; RDI=context, RSI=start index
aegis_ai_batch_begin_v5:
    test rdi,rdi
    jz near .bad
    mov rax,0x4145474241543501
    cmp [rdi],rax
    jne near .bad
    mov rdx,[rdi+8]
    mov eax,[rdx+8]
    cmp rsi,rax
    jae near .bad
    mov [rdi+24],rsi
    mov rax,rsi
    add rax,[rdi+16]
    jc near .cap
    mov ecx,[rdx+8]
    cmp rax,rcx
    jbe near .end_ready
.cap:
    mov eax,[rdx+8]
.end_ready:
    mov [rdi+32],rax
    mov qword [rdi+40],0
    mov qword [rdi+48],1
    xor eax,eax
    ret
.bad:
    mov rax,-1
    ret

; 12. Check whether batch has next sample
; RDI=context, RAX=1/0
aegis_ai_batch_has_next_v5:
    test rdi,rdi
    jz near .bad
    cmp qword [rdi+48],1
    jne near .no
    mov rax,[rdi+24]
    cmp rax,[rdi+32]
    jae near .no
    mov eax,1
    ret
.no:
    xor eax,eax
    ret
.bad:
    mov rax,-1
    ret

; 13. Return next sample index and advance cursor
; RDI=context, RAX=index
aegis_ai_batch_next_index_v5:
    test rdi,rdi
    jz near .bad
    cmp qword [rdi+48],1
    jne near .bad
    mov rax,[rdi+24]
    cmp rax,[rdi+32]
    jae near .bad
    mov [rdi+40],rax
    inc qword [rdi+24]
    ret
.bad:
    mov rax,-1
    ret

; 14. Get current sample index
; RDI=context
aegis_ai_batch_current_index_v5:
    test rdi,rdi
    jz near .bad
    cmp qword [rdi+48],1
    jne near .bad
    mov rax,[rdi+40]
    ret
.bad:
    mov rax,-1
    ret

; 15. Get remaining samples in batch
; RDI=context
aegis_ai_batch_remaining_v5:
    test rdi,rdi
    jz near .bad
    cmp qword [rdi+48],1
    jne near .bad
    mov rax,[rdi+32]
    sub rax,[rdi+24]
    ret
.bad:
    mov rax,-1
    ret

; 16. Get current input pointer
; RDI=context
aegis_ai_batch_input_ptr_v5:
    test rdi,rdi
    jz near .bad
    cmp qword [rdi+48],1
    jne near .bad
    mov rsi,[rdi+40]
    mov rdi,[rdi+8]
    jmp aegis_ai_dataset_input_ptr_v5
.bad:
    mov rax,-1
    ret

; 17. Get current target pointer
; RDI=context
aegis_ai_batch_target_ptr_v5:
    test rdi,rdi
    jz near .bad
    cmp qword [rdi+48],1
    jne near .bad
    mov rsi,[rdi+40]
    mov rdi,[rdi+8]
    jmp aegis_ai_dataset_target_ptr_v5
.bad:
    mov rax,-1
    ret

; 18. Mark current sample processed
; RDI=context
aegis_ai_batch_advance_v5:
    test rdi,rdi
    jz near .bad
    cmp qword [rdi+48],1
    jne near .bad
    mov qword [rdi+40],0
    xor eax,eax
    ret
.bad:
    mov rax,-1
    ret

; 19. Finish batch
; RDI=context
aegis_ai_batch_finish_v5:
    test rdi,rdi
    jz near .bad
    mov rax,0x4145474241543501
    cmp [rdi],rax
    jne near .bad
    mov qword [rdi+48],2
    xor eax,eax
    ret
.bad:
    mov rax,-1
    ret

; 20. Reset batch for next epoch
; RDI=context
aegis_ai_batch_epoch_reset_v5:
    test rdi,rdi
    jz near .bad
    mov rax,0x4145474241543501
    cmp [rdi],rax
    jne near .bad
    mov qword [rdi+24],0
    mov qword [rdi+32],0
    mov qword [rdi+40],0
    mov qword [rdi+48],0
    xor eax,eax
    ret
.bad:
    mov rax,-1
    ret

; END V5 DATASET/BATCH PIPELINE


; ============================================================
; AEGIS AI EVALUATION METRICS V6
;
; Metrics structure: 80 bytes
; +0  magic
; +8  TP
; +16 TN
; +24 FP
; +32 FN
; +40 sample_count
; +48 correct_count
; +56 loss_sum Q16.16
; +64 finalized
; +72 reserved
;
; Classification:
; RSI=actual class (0 or 1)
; RDX=predicted class (0 or 1)
; ============================================================

; 1. Initialize metrics
; RDI=metrics
aegis_ai_metrics_init_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_init_v6_bad
    mov rax,0x4145474D45545636
    mov [rdi],rax
    xor eax,eax
    mov [rdi+8],rax
    mov [rdi+16],rax
    mov [rdi+24],rax
    mov [rdi+32],rax
    mov [rdi+40],rax
    mov [rdi+48],rax
    mov [rdi+56],rax
    mov [rdi+64],rax
    mov [rdi+72],rax
    ret
aegis_ai_metrics_init_v6_bad:
    mov rax,-1
    ret

; 2. Validate metrics
aegis_ai_metrics_validate_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_validate_v6_bad
    mov rax,0x4145474D45545636
    cmp [rdi],rax
    jne near aegis_ai_metrics_validate_v6_bad
    xor eax,eax
    ret
aegis_ai_metrics_validate_v6_bad:
    mov rax,-1
    ret

; 3. Reset metrics
aegis_ai_metrics_reset_v6:
    jmp aegis_ai_metrics_init_v6

; 4. Record classification
; RDI=metrics, RSI=actual, RDX=predicted
aegis_ai_metrics_record_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_record_v6_bad
    mov rax, 0x4145474D45545636
    jne near aegis_ai_metrics_record_v6_bad
    cmp rsi,1
    ja near aegis_ai_metrics_record_v6_bad
    cmp rdx,1
    ja near aegis_ai_metrics_record_v6_bad

    inc qword [rdi+40]

    cmp rsi,rdx
    jne near aegis_ai_metrics_record_v6_mismatch
    inc qword [rdi+48]

    test rsi,rsi
    jz near aegis_ai_metrics_record_v6_tn
    inc qword [rdi+8]
    xor eax,eax
    ret

aegis_ai_metrics_record_v6_tn:
    inc qword [rdi+16]
    xor eax,eax
    ret

aegis_ai_metrics_record_v6_mismatch:
    test rsi,rsi
    jz near aegis_ai_metrics_record_v6_fp
    inc qword [rdi+32]
    xor eax,eax
    ret

aegis_ai_metrics_record_v6_fp:
    inc qword [rdi+24]
    xor eax,eax
    ret

aegis_ai_metrics_record_v6_bad:
    mov rax,-1
    ret

; 5. Record loss
; RDI=metrics, RSI=loss Q16.16
aegis_ai_metrics_record_loss_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_record_loss_v6_bad
    mov rax,0x4145474D45545636
    cmp [rdi],rax
    jne near aegis_ai_metrics_record_loss_v6_bad
    mov rax,[rdi+56]
    add rax,rsi
    jo near aegis_ai_metrics_record_loss_v6_bad
    mov [rdi+56],rax
    xor eax,eax
    ret
aegis_ai_metrics_record_loss_v6_bad:
    mov rax,-1
    ret

; 6. Accuracy Q16.16
; RDI=metrics
aegis_ai_metrics_accuracy_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_accuracy_v6_bad
    mov rcx,[rdi+40]
    test rcx,rcx
    jz near aegis_ai_metrics_accuracy_v6_bad
    mov rax,[rdi+48]
    xor edx,edx
    shld rdx,rax,16
    shl rax,16
    div rcx
    ret
aegis_ai_metrics_accuracy_v6_bad:
    mov rax,-1
    ret

; 7. Precision Q16.16
aegis_ai_metrics_precision_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_precision_v6_bad
    mov rcx,[rdi+8]
    add rcx,[rdi+24]
    test rcx,rcx
    jz near aegis_ai_metrics_precision_v6_bad
    mov rax,[rdi+8]
    xor edx,edx
    shld rdx,rax,16
    shl rax,16
    div rcx
    ret
aegis_ai_metrics_precision_v6_bad:
    mov rax,-1
    ret

; 8. Recall Q16.16
aegis_ai_metrics_recall_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_recall_v6_bad
    mov rcx,[rdi+8]
    add rcx,[rdi+32]
    test rcx,rcx
    jz near aegis_ai_metrics_recall_v6_bad
    mov rax,[rdi+8]
    xor edx,edx
    shld rdx,rax,16
    shl rax,16
    div rcx
    ret
aegis_ai_metrics_recall_v6_bad:
    mov rax,-1
    ret

; 9. Specificity Q16.16
aegis_ai_metrics_specificity_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_specificity_v6_bad
    mov rcx,[rdi+16]
    add rcx,[rdi+24]
    test rcx,rcx
    jz near aegis_ai_metrics_specificity_v6_bad
    mov rax,[rdi+16]
    xor edx,edx
    shld rdx,rax,16
    shl rax,16
    div rcx
    ret
aegis_ai_metrics_specificity_v6_bad:
    mov rax,-1
    ret

; 10. F1 score Q16.16
aegis_ai_metrics_f1_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_f1_v6_bad
    push rbx
    mov rax,[rdi+8]
    mov rbx,[rdi+24]
    add rbx,[rdi+32]
    shl rax,1
    jo near aegis_ai_metrics_f1_v6_overflow
    add rax,rbx
    jc near aegis_ai_metrics_f1_v6_overflow
    test rax,rax
    jz near aegis_ai_metrics_f1_v6_overflow
    mov rcx,rax
    mov rax,[rdi+8]
    shl rax,17
    xor edx,edx
    div rcx
    pop rbx
    ret
aegis_ai_metrics_f1_v6_overflow:
    pop rbx
aegis_ai_metrics_f1_v6_bad:
    mov rax,-1
    ret

; 11. Error rate Q16.16
aegis_ai_metrics_error_rate_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_error_rate_v6_bad
    mov rcx,[rdi+40]
    test rcx,rcx
    jz near aegis_ai_metrics_error_rate_v6_bad
    mov rax,[rdi+40]
    sub rax,[rdi+48]
    xor edx,edx
    shld rdx,rax,16
    shl rax,16
    div rcx
    ret
aegis_ai_metrics_error_rate_v6_bad:
    mov rax,-1
    ret

; 12. Sample count
aegis_ai_metrics_sample_count_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_sample_count_v6_bad
    mov rax,[rdi+40]
    ret
aegis_ai_metrics_sample_count_v6_bad:
    mov rax,-1
    ret

; 13. Correct count
aegis_ai_metrics_correct_count_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_correct_count_v6_bad
    mov rax,[rdi+48]
    ret
aegis_ai_metrics_correct_count_v6_bad:
    mov rax,-1
    ret

; 14. False positive count
aegis_ai_metrics_false_positive_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_false_positive_v6_bad
    mov rax,[rdi+24]
    ret
aegis_ai_metrics_false_positive_v6_bad:
    mov rax,-1
    ret

; 15. False negative count
aegis_ai_metrics_false_negative_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_false_negative_v6_bad
    mov rax,[rdi+32]
    ret
aegis_ai_metrics_false_negative_v6_bad:
    mov rax,-1
    ret

; 16. True positive count
aegis_ai_metrics_true_positive_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_true_positive_v6_bad
    mov rax,[rdi+8]
    ret
aegis_ai_metrics_true_positive_v6_bad:
    mov rax,-1
    ret

; 17. True negative count
aegis_ai_metrics_true_negative_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_true_negative_v6_bad
    mov rax,[rdi+16]
    ret
aegis_ai_metrics_true_negative_v6_bad:
    mov rax,-1
    ret

; 18. Average loss Q16.16
; RDI=metrics, RSI=loss sample count
aegis_ai_metrics_average_loss_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_average_loss_v6_bad
    test rsi,rsi
    jz near aegis_ai_metrics_average_loss_v6_bad
    mov rax,[rdi+56]
    cqo
    idiv rsi
    ret
aegis_ai_metrics_average_loss_v6_bad:
    mov rax,-1
    ret

; 19. Snapshot metrics
; RDI=source, RSI=destination
aegis_ai_metrics_snapshot_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_snapshot_v6_bad
    test rsi,rsi
    jz near aegis_ai_metrics_snapshot_v6_bad
    push rdi
    push rsi
    mov rcx,10
    rep movsq
    pop rsi
    pop rdi
    xor eax,eax
    ret
aegis_ai_metrics_snapshot_v6_bad:
    mov rax,-1
    ret

; 20. Finalize metrics
; RDI=metrics
aegis_ai_metrics_finalize_v6:
    test rdi,rdi
    jz near aegis_ai_metrics_finalize_v6_bad
    mov rax,0x4145474D45545636
    cmp [rdi],rax
    jne near aegis_ai_metrics_finalize_v6_bad
    cmp qword [rdi+40],0
    je near aegis_ai_metrics_finalize_v6_bad
    mov qword [rdi+64],1
    xor eax,eax
    ret
aegis_ai_metrics_finalize_v6_bad:
    mov rax,-1
    ret

; END V6


; ============================================================
; AEGIS AI PREDICTION EVALUATION BRIDGE V7
;
; Prediction values: Q16.16 probabilities [0.0, 1.0]
; Binary threshold: 0.5 = 32768
; Labels: byte values 0 or 1
;
; V6 metrics layout:
; +0 magic, +8 TP, +16 TN, +24 FP, +32 FN
; +40 samples, +48 correct, +56 loss, +64 finalized
;
; V7 evaluation context (64 bytes):
; +0 magic
; +8 metrics pointer
; +16 labels pointer
; +24 predictions pointer
; +32 sample count
; +40 cursor
; +48 processed count
; +56 state (0 idle, 1 active, 2 complete)
; ============================================================

; 1. Validate prediction buffer
; RDI=prediction qword array, RSI=count
aegis_ai_prediction_buffer_validate_v7:
    test rdi,rdi
    jz near aegis_ai_prediction_buffer_validate_v7_bad
    test rsi,rsi
    jz near aegis_ai_prediction_buffer_validate_v7_bad
    xor eax,eax
aegis_ai_prediction_buffer_validate_v7_loop:
    mov rax,[rdi]
    test rax,rax
    js near aegis_ai_prediction_buffer_validate_v7_bad
    cmp rax,65536
    ja near aegis_ai_prediction_buffer_validate_v7_bad
    add rdi,8
    dec rsi
    jnz near aegis_ai_prediction_buffer_validate_v7_loop
    xor eax,eax
    ret
aegis_ai_prediction_buffer_validate_v7_bad:
    mov rax,-1
    ret

; 2. Validate byte label buffer
; RDI=labels, RSI=count
aegis_ai_label_buffer_validate_v7:
    test rdi,rdi
    jz near aegis_ai_label_buffer_validate_v7_bad
    test rsi,rsi
    jz near aegis_ai_label_buffer_validate_v7_bad
aegis_ai_label_buffer_validate_v7_loop:
    movzx eax,byte [rdi]
    cmp eax,1
    ja near aegis_ai_label_buffer_validate_v7_bad
    inc rdi
    dec rsi
    jnz near aegis_ai_label_buffer_validate_v7_loop
    xor eax,eax
    ret
aegis_ai_label_buffer_validate_v7_bad:
    mov rax,-1
    ret

; 3. Convert probability to binary class
; RDI=Q16.16 probability, RAX=0 or 1
aegis_ai_prediction_threshold_v7:
    test rdi,rdi
    js near aegis_ai_prediction_threshold_v7_bad
    cmp rdi,65536
    ja near aegis_ai_prediction_threshold_v7_bad
    xor eax,eax
    cmp rdi,32768
    setae al
    ret
aegis_ai_prediction_threshold_v7_bad:
    mov rax,-1
    ret

; 4. Classify one prediction
; RDI=Q16.16 probability
aegis_ai_prediction_classify_v7:
    jmp aegis_ai_prediction_threshold_v7

; 5. Record one prediction directly into V6 metrics
; RDI=metrics, RSI=actual byte, RDX=predicted class
aegis_ai_prediction_record_v7:
    test rdi,rdi
    jz near aegis_ai_prediction_record_v7_bad
    mov rax,0x4145474D45545636
    cmp [rdi],rax
    jne near aegis_ai_prediction_record_v7_bad
    cmp rsi,1
    ja near aegis_ai_prediction_record_v7_bad
    cmp rdx,1
    ja near aegis_ai_prediction_record_v7_bad
    cmp qword [rdi+64],0
    jne near aegis_ai_prediction_record_v7_bad
    cmp qword [rdi+40],-1
    je near aegis_ai_prediction_record_v7_bad
    inc qword [rdi+40]
    cmp rsi,rdx
    jne near aegis_ai_prediction_record_v7_mismatch
    inc qword [rdi+48]
    test rsi,rsi
    jz near aegis_ai_prediction_record_v7_tn
    inc qword [rdi+8]
    xor eax,eax
    ret
aegis_ai_prediction_record_v7_tn:
    inc qword [rdi+16]
    xor eax,eax
    ret
aegis_ai_prediction_record_v7_mismatch:
    test rsi,rsi
    jz near aegis_ai_prediction_record_v7_fp
    inc qword [rdi+32]
    xor eax,eax
    ret
aegis_ai_prediction_record_v7_fp:
    inc qword [rdi+24]
    xor eax,eax
    ret
aegis_ai_prediction_record_v7_bad:
    mov rax,-1
    ret

; 6. Compare one actual label and probability
; RDI=actual label, RSI=probability
; RAX=0 correct, 1 incorrect, -1 invalid
aegis_ai_prediction_compare_v7:
    cmp rdi,1
    ja near aegis_ai_prediction_compare_v7_bad
    mov rdi,rsi
    call aegis_ai_prediction_threshold_v7
    test rax,rax
    js near aegis_ai_prediction_compare_v7_bad
    cmp rax,rdi
    sete al
    xor ecx,ecx
    cmp rax,0
    setne cl
    mov eax,ecx
    ret
aegis_ai_prediction_compare_v7_bad:
    mov rax,-1
    ret

; 7. Initialize evaluation context
; RDI=context
aegis_ai_evaluation_context_init_v7:
    test rdi,rdi
    jz near aegis_ai_evaluation_context_init_v7_bad
    mov rax,0x4145474556414C37
    mov [rdi],rax
    xor eax,eax
    mov [rdi+8],rax
    mov [rdi+16],rax
    mov [rdi+24],rax
    mov [rdi+32],rax
    mov [rdi+40],rax
    mov [rdi+48],rax
    mov [rdi+56],rax
    ret
aegis_ai_evaluation_context_init_v7_bad:
    mov rax,-1
    ret

; 8. Validate evaluation context
; RDI=context
aegis_ai_evaluation_context_validate_v7:
    test rdi,rdi
    jz near aegis_ai_evaluation_context_validate_v7_bad
    mov rax,0x4145474556414C37
    cmp [rdi],rax
    jne near aegis_ai_evaluation_context_validate_v7_bad
    xor eax,eax
    ret
aegis_ai_evaluation_context_validate_v7_bad:
    mov rax,-1
    ret

; 9. Begin evaluation
; RDI=context, RSI=metrics, RDX=labels, RCX=predictions, R8=count
aegis_ai_evaluation_begin_v7:
    test rdi,rdi
    jz near aegis_ai_evaluation_begin_v7_bad
    test rsi,rsi
    jz near aegis_ai_evaluation_begin_v7_bad
    test rdx,rdx
    jz near aegis_ai_evaluation_begin_v7_bad
    test rcx,rcx
    jz near aegis_ai_evaluation_begin_v7_bad
    test r8,r8
    jz near aegis_ai_evaluation_begin_v7_bad
    mov rax,0x4145474556414C37
    cmp [rdi],rax
    jne near aegis_ai_evaluation_begin_v7_bad
    mov rax,0x4145474D45545636
    cmp [rsi],rax
    jne near aegis_ai_evaluation_begin_v7_bad
    cmp qword [rsi+40],0
    jne near aegis_ai_evaluation_begin_v7_bad
    cmp qword [rsi+64],0
    jne near aegis_ai_evaluation_begin_v7_bad
    mov [rdi+8],rsi
    mov [rdi+16],rdx
    mov [rdi+24],rcx
    mov [rdi+32],r8
    mov qword [rdi+40],0
    mov qword [rdi+48],0
    mov qword [rdi+56],1
    xor eax,eax
    ret
aegis_ai_evaluation_begin_v7_bad:
    mov rax,-1
    ret

; 10. Process one evaluation sample
; RDI=context
aegis_ai_evaluation_step_v7:
    test rdi,rdi
    jz near aegis_ai_evaluation_step_v7_bad
    mov rax,0x4145474556414C37
    cmp [rdi],rax
    jne near aegis_ai_evaluation_step_v7_bad
    cmp qword [rdi+56],1
    jne near aegis_ai_evaluation_step_v7_bad
    mov rax,[rdi+40]
    cmp rax,[rdi+32]
    jae near aegis_ai_evaluation_step_v7_bad

    push rbx
    push r12
    push r13
    mov r12,rdi
    mov r13,rax

    mov rbx,[r12+24]
    mov rdi,[rbx+r13*8]
    call aegis_ai_prediction_threshold_v7
    test rax,rax
    js near aegis_ai_evaluation_step_v7_restore_bad

    mov rdx,rax
    mov rbx,[r12+16]
    movzx rsi,byte [rbx+r13]
    mov rdi,[r12+8]
    call aegis_ai_prediction_record_v7
    test rax,rax
    js near aegis_ai_evaluation_step_v7_restore_bad

    inc qword [r12+40]
    inc qword [r12+48]
    pop r13
    pop r12
    pop rbx
    xor eax,eax
    ret

aegis_ai_evaluation_step_v7_restore_bad:
    pop r13
    pop r12
    pop rbx
aegis_ai_evaluation_step_v7_bad:
    mov rax,-1
    ret

; 11. Run complete evaluation
; RDI=context
aegis_ai_evaluation_run_v7:
    test rdi,rdi
    jz near aegis_ai_evaluation_run_v7_bad
    push rbx
    mov rbx,rdi
aegis_ai_evaluation_run_v7_loop:
    mov rax,[rbx+40]
    cmp rax,[rbx+32]
    jae near aegis_ai_evaluation_run_v7_done
    mov rdi,rbx
    call aegis_ai_evaluation_step_v7
    test rax,rax
    js near aegis_ai_evaluation_run_v7_error
    jmp near aegis_ai_evaluation_run_v7_loop
aegis_ai_evaluation_run_v7_done:
    pop rbx
    xor eax,eax
    ret
aegis_ai_evaluation_run_v7_error:
    pop rbx
    mov rax,-1
    ret
aegis_ai_evaluation_run_v7_bad:
    mov rax,-1
    ret

; 12. Return evaluation progress
; RDI=context, RAX=processed samples
aegis_ai_evaluation_progress_v7:
    test rdi,rdi
    jz near aegis_ai_evaluation_progress_v7_bad
    mov rax,[rdi+48]
    ret
aegis_ai_evaluation_progress_v7_bad:
    mov rax,-1
    ret

; 13. Finish evaluation
; RDI=context
aegis_ai_evaluation_finish_v7:
    test rdi,rdi
    jz near aegis_ai_evaluation_finish_v7_bad
    mov rax,0x4145474556414C37
    cmp [rdi],rax
    jne near aegis_ai_evaluation_finish_v7_bad
    mov rax,[rdi+40]
    cmp rax,[rdi+32]
    jne near aegis_ai_evaluation_finish_v7_bad
    mov rax,[rdi+8]
    test rax,rax
    jz near aegis_ai_evaluation_finish_v7_bad
    mov qword [rdi+56],2
    mov qword [rax+64],1
    xor eax,eax
    ret
aegis_ai_evaluation_finish_v7_bad:
    mov rax,-1
    ret

; 14. Get accuracy Q16.16
; RDI=context
aegis_ai_evaluation_accuracy_v7:
    test rdi,rdi
    jz near aegis_ai_evaluation_accuracy_v7_bad
    mov rdi,[rdi+8]
    jmp aegis_ai_metrics_accuracy_v6
aegis_ai_evaluation_accuracy_v7_bad:
    mov rax,-1
    ret

; 15. Get precision Q16.16
aegis_ai_evaluation_precision_v7:
    test rdi,rdi
    jz near aegis_ai_evaluation_precision_v7_bad
    mov rdi,[rdi+8]
    jmp aegis_ai_metrics_precision_v6
aegis_ai_evaluation_precision_v7_bad:
    mov rax,-1
    ret

; 16. Get recall Q16.16
aegis_ai_evaluation_recall_v7:
    test rdi,rdi
    jz near aegis_ai_evaluation_recall_v7_bad
    mov rdi,[rdi+8]
    jmp aegis_ai_metrics_recall_v6
aegis_ai_evaluation_recall_v7_bad:
    mov rax,-1
    ret

; 17. Get specificity Q16.16
aegis_ai_evaluation_specificity_v7:
    test rdi,rdi
    jz near aegis_ai_evaluation_specificity_v7_bad
    mov rdi,[rdi+8]
    jmp aegis_ai_metrics_specificity_v6
aegis_ai_evaluation_specificity_v7_bad:
    mov rax,-1
    ret

; 18. Get F1 Q16.16
aegis_ai_evaluation_f1_v7:
    test rdi,rdi
    jz near aegis_ai_evaluation_f1_v7_bad
    mov rdi,[rdi+8]
    jmp aegis_ai_metrics_f1_v6
aegis_ai_evaluation_f1_v7_bad:
    mov rax,-1
    ret

; 19. Snapshot metrics
; RDI=context, RSI=destination
aegis_ai_evaluation_snapshot_v7:
    test rdi,rdi
    jz near aegis_ai_evaluation_snapshot_v7_bad
    test rsi,rsi
    jz near aegis_ai_evaluation_snapshot_v7_bad
    mov rdi,[rdi+8]
    test rdi,rdi
    jz near aegis_ai_evaluation_snapshot_v7_bad
    mov rcx,10
    rep movsq
    xor eax,eax
    ret
aegis_ai_evaluation_snapshot_v7_bad:
    mov rax,-1
    ret

; 20. Reset evaluation context
; RDI=context
aegis_ai_evaluation_reset_v7:
    jmp aegis_ai_evaluation_context_init_v7

; END V7 PREDICTION EVALUATION BRIDGE

; ============================================================
; AEGIS AI V8 - MULTICLASS EVALUATION / CONFUSION MATRIX
; NASM x86-64
;
; Descriptor:
; +0  qword magic
; +8  dword class_count
; +12 dword reserved
; +16 qword matrix_pointer
; +24 qword total_samples
;
; Matrix: row-major qword counters.
; Cell[row, column] = actual class, predicted class.
; Maximum classes: 32.
; Ratios return Q16.16.
; ============================================================

aegis_ai_cm_init_v8:
    test rdi, rdi
    jz aegis_ai_cm_init_v8_bad
    test rsi, rsi
    jz aegis_ai_cm_init_v8_bad
    cmp edx, 1
    jb aegis_ai_cm_init_v8_bad
    cmp edx, 32
    ja aegis_ai_cm_init_v8_bad
    mov rax, 0x414547434D563831
    mov [rdi], rax
    mov [rdi+8], edx
    mov qword [rdi+16], rsi
    mov qword [rdi+24], 0
    mov dword [rdi+12], 0
    mov eax, 1
    ret
aegis_ai_cm_init_v8_bad:
    xor eax, eax
    ret

aegis_ai_cm_validate_v8:
    test rdi, rdi
    jz aegis_ai_cm_validate_v8_bad
    mov rax, 0x414547434D563831
    cmp [rdi], rax
    jne aegis_ai_cm_validate_v8_bad
    mov eax, [rdi+8]
    cmp eax, 1
    jb aegis_ai_cm_validate_v8_bad
    cmp eax, 32
    ja aegis_ai_cm_validate_v8_bad
    cmp qword [rdi+16], 0
    je aegis_ai_cm_validate_v8_bad
    mov eax, 1
    ret
aegis_ai_cm_validate_v8_bad:
    xor eax, eax
    ret

aegis_ai_cm_reset_v8:
    push rbx
    push r12
    mov rbx, rdi
    call aegis_ai_cm_validate_v8
    test eax, eax
    jz aegis_ai_cm_reset_v8_bad
    mov ecx, [rbx+8]
    imul ecx, ecx
    mov r12, [rbx+16]
aegis_ai_cm_reset_v8_loop:
    test ecx, ecx
    jz aegis_ai_cm_reset_v8_done
    mov qword [r12], 0
    add r12, 8
    dec ecx
    jmp aegis_ai_cm_reset_v8_loop
aegis_ai_cm_reset_v8_done:
    mov qword [rbx+24], 0
    mov eax, 1
    pop r12
    pop rbx
    ret
aegis_ai_cm_reset_v8_bad:
    xor eax, eax
    pop r12
    pop rbx
    ret

aegis_ai_cm_record_v8:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi
    mov r13d, edx
    call aegis_ai_cm_validate_v8
    test eax, eax
    jz aegis_ai_cm_record_v8_bad
    mov ecx, [rbx+8]
    cmp r12d, ecx
    jae aegis_ai_cm_record_v8_bad
    cmp r13d, ecx
    jae aegis_ai_cm_record_v8_bad
    mov eax, r12d
    imul eax, ecx
    add eax, r13d
    mov rdx, [rbx+16]
    inc qword [rdx+rax*8]
    inc qword [rbx+24]
    mov eax, 1
    jmp aegis_ai_cm_record_v8_exit
aegis_ai_cm_record_v8_bad:
    xor eax, eax
aegis_ai_cm_record_v8_exit:
    pop r13
    pop r12
    pop rbx
    ret

aegis_ai_cm_get_cell_v8:
    push rbx
    mov rbx, rdi
    call aegis_ai_cm_validate_v8
    test eax, eax
    jz aegis_ai_cm_get_cell_v8_bad
    mov ecx, [rbx+8]
    cmp esi, ecx
    jae aegis_ai_cm_get_cell_v8_bad
    cmp edx, ecx
    jae aegis_ai_cm_get_cell_v8_bad
    mov eax, esi
    imul eax, ecx
    add eax, edx
    mov rdx, [rbx+16]
    mov rax, [rdx+rax*8]
    pop rbx
    ret
aegis_ai_cm_get_cell_v8_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_cm_total_v8:
    call aegis_ai_cm_validate_v8
    test eax, eax
    jz aegis_ai_cm_total_v8_bad
    mov rax, [rdi+24]
    ret
aegis_ai_cm_total_v8_bad:
    xor eax, eax
    ret

aegis_ai_cm_correct_v8:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    call aegis_ai_cm_validate_v8
    test eax, eax
    jz aegis_ai_cm_correct_v8_bad
    mov r12d, [rbx+8]
    mov r13, [rbx+16]
    xor r8, r8
    xor ecx, ecx
aegis_ai_cm_correct_v8_loop:
    cmp ecx, r12d
    jae aegis_ai_cm_correct_v8_done
    mov eax, ecx
    imul eax, r12d
    add eax, ecx
    add r8, [r13+rax*8]
    inc ecx
    jmp aegis_ai_cm_correct_v8_loop
aegis_ai_cm_correct_v8_done:
    mov rax, r8
    pop r13
    pop r12
    pop rbx
    ret
aegis_ai_cm_correct_v8_bad:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; RDI=numerator, RSI=denominator; result Q16.16.
aegis_ai_cm_ratio_v8:
    test rsi, rsi
    jz aegis_ai_cm_ratio_v8_bad
    mov rax, rdi
    shl rax, 16
    xor edx, edx
    div rsi
    ret
aegis_ai_cm_ratio_v8_bad:
    xor eax, eax
    ret

aegis_ai_cm_accuracy_v8:
    push rbx
    mov rbx, rdi
    call aegis_ai_cm_correct_v8
    mov rdi, rax
    mov rsi, [rbx+24]
    call aegis_ai_cm_ratio_v8
    pop rbx
    ret

aegis_ai_cm_tp_v8:
    push rbx
    mov rbx, rdi
    mov edx, esi
    mov esi, edx
    call aegis_ai_cm_get_cell_v8
    pop rbx
    ret

aegis_ai_cm_fp_v8:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12d, esi
    call aegis_ai_cm_validate_v8
    test eax, eax
    jz aegis_ai_cm_fp_v8_bad
    mov r13d, [rbx+8]
    cmp r12d, r13d
    jae aegis_ai_cm_fp_v8_bad
    mov r14, [rbx+16]
    xor r8, r8
    xor ecx, ecx
aegis_ai_cm_fp_v8_loop:
    cmp ecx, r13d
    jae aegis_ai_cm_fp_v8_done
    cmp ecx, r12d
    je aegis_ai_cm_fp_v8_next
    mov eax, ecx
    imul eax, r13d
    add eax, r12d
    add r8, [r14+rax*8]
aegis_ai_cm_fp_v8_next:
    inc ecx
    jmp aegis_ai_cm_fp_v8_loop
aegis_ai_cm_fp_v8_done:
    mov rax, r8
    jmp aegis_ai_cm_fp_v8_exit
aegis_ai_cm_fp_v8_bad:
    xor eax, eax
aegis_ai_cm_fp_v8_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

aegis_ai_cm_fn_v8:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12d, esi
    call aegis_ai_cm_validate_v8
    test eax, eax
    jz aegis_ai_cm_fn_v8_bad
    mov r13d, [rbx+8]
    cmp r12d, r13d
    jae aegis_ai_cm_fn_v8_bad
    mov r14, [rbx+16]
    mov eax, r12d
    imul eax, r13d
    lea r9, [r14+rax*8]
    xor r8, r8
    xor ecx, ecx
aegis_ai_cm_fn_v8_loop:
    cmp ecx, r13d
    jae aegis_ai_cm_fn_v8_done
    cmp ecx, r12d
    je aegis_ai_cm_fn_v8_next
    add r8, [r9+rcx*8]
aegis_ai_cm_fn_v8_next:
    inc ecx
    jmp aegis_ai_cm_fn_v8_loop
aegis_ai_cm_fn_v8_done:
    mov rax, r8
    jmp aegis_ai_cm_fn_v8_exit
aegis_ai_cm_fn_v8_bad:
    xor eax, eax
aegis_ai_cm_fn_v8_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

aegis_ai_cm_tn_v8:
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, esi
    call aegis_ai_cm_total_v8
    mov r12, rax
    mov rdi, rbx
    mov esi, r12d
    call aegis_ai_cm_tp_v8
    mov r8, rax
    mov rdi, rbx
    mov esi, r12d
    call aegis_ai_cm_fp_v8
    add r8, rax
    mov rdi, rbx
    mov esi, r12d
    call aegis_ai_cm_fn_v8
    add r8, rax
    mov rax, r12
    sub rax, r8
    pop r12
    pop rbx
    ret

aegis_ai_cm_precision_v8:
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, esi
    call aegis_ai_cm_tp_v8
    mov r8, rax
    mov rdi, rbx
    mov esi, r12d
    call aegis_ai_cm_fp_v8
    add rax, r8
    mov rsi, rax
    mov rdi, r8
    call aegis_ai_cm_ratio_v8
    pop r12
    pop rbx
    ret

aegis_ai_cm_recall_v8:
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, esi
    call aegis_ai_cm_tp_v8
    mov r8, rax
    mov rdi, rbx
    mov esi, r12d
    call aegis_ai_cm_fn_v8
    add rax, r8
    mov rsi, rax
    mov rdi, r8
    call aegis_ai_cm_ratio_v8
    pop r12
    pop rbx
    ret

aegis_ai_cm_specificity_v8:
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, esi
    call aegis_ai_cm_tn_v8
    mov r8, rax
    mov rdi, rbx
    mov esi, r12d
    call aegis_ai_cm_fp_v8
    add rax, r8
    mov rsi, rax
    mov rdi, r8
    call aegis_ai_cm_ratio_v8
    pop r12
    pop rbx
    ret

aegis_ai_cm_f1_v8:
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, esi
    call aegis_ai_cm_tp_v8
    mov r8, rax
    mov rdi, rbx
    mov esi, r12d
    call aegis_ai_cm_fp_v8
    mov r9, rax
    mov rdi, rbx
    mov esi, r12d
    call aegis_ai_cm_fn_v8
    lea rsi, [r8*2]
    add rsi, r9
    add rsi, rax
    lea rdi, [r8*2]
    call aegis_ai_cm_ratio_v8
    pop r12
    pop rbx
    ret

; RDI=Q16.16 score array, ESI=count.
; Returns class index, or -1 if invalid.
aegis_ai_argmax_v8:
    test rdi, rdi
    jz aegis_ai_argmax_v8_bad
    test esi, esi
    jz aegis_ai_argmax_v8_bad
    cmp esi, 32
    ja aegis_ai_argmax_v8_bad
    mov r8, rdi
    mov ecx, esi
    mov r9, [r8]
    xor edx, edx
    mov eax, 1
aegis_ai_argmax_v8_loop:
    cmp eax, ecx
    jae aegis_ai_argmax_v8_done
    mov r10, [r8+rax*8]
    cmp r10, r9
    jle aegis_ai_argmax_v8_next
    mov r9, r10
    mov edx, eax
aegis_ai_argmax_v8_next:
    inc eax
    jmp aegis_ai_argmax_v8_loop
aegis_ai_argmax_v8_done:
    mov eax, edx
    ret
aegis_ai_argmax_v8_bad:
    mov rax, -1
    ret

; RDI=byte labels, ESI=count, EDX=class_count.
; Every label must be less than class_count.
aegis_ai_labels_validate_v8:
    test rdi, rdi
    jz aegis_ai_labels_validate_v8_bad
    test esi, esi
    jz aegis_ai_labels_validate_v8_bad
    cmp edx, 1
    jb aegis_ai_labels_validate_v8_bad
    cmp edx, 32
    ja aegis_ai_labels_validate_v8_bad
    mov ecx, esi
    xor eax, eax
aegis_ai_labels_validate_v8_loop:
    test ecx, ecx
    jz aegis_ai_labels_validate_v8_good
    movzx r8d, byte [rdi]
    cmp r8d, edx
    jae aegis_ai_labels_validate_v8_bad
    inc rdi
    dec ecx
    jmp aegis_ai_labels_validate_v8_loop
aegis_ai_labels_validate_v8_good:
    mov eax, 1
    ret
aegis_ai_labels_validate_v8_bad:
    xor eax, eax
    ret

; RDI=matrix descriptor, RSI=actual byte labels,
; RDX=predicted byte labels, RCX=count.
aegis_ai_cm_batch_record_v8:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    xor r15, r15
aegis_ai_cm_batch_record_v8_loop:
    cmp r15, r14
    jae aegis_ai_cm_batch_record_v8_done
    movzx esi, byte [r12+r15]
    movzx edx, byte [r13+r15]
    mov rdi, rbx
    call aegis_ai_cm_record_v8
    test eax, eax
    jz aegis_ai_cm_batch_record_v8_bad
    inc r15
    jmp aegis_ai_cm_batch_record_v8_loop
aegis_ai_cm_batch_record_v8_done:
    mov rax, r15
    jmp aegis_ai_cm_batch_record_v8_exit
aegis_ai_cm_batch_record_v8_bad:
    mov rax, -1
aegis_ai_cm_batch_record_v8_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=destination.
; Copies N*N counters followed by total_samples.
aegis_ai_cm_snapshot_v8:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    call aegis_ai_cm_validate_v8
    test eax, eax
    jz aegis_ai_cm_snapshot_v8_bad
    mov ecx, [rbx+8]
    imul ecx, ecx
    mov rsi, [rbx+16]
    mov rdi, r12
    rep movsq
    mov rax, [rbx+24]
    mov [rdi], rax
    mov eax, 1
    jmp aegis_ai_cm_snapshot_v8_exit
aegis_ai_cm_snapshot_v8_bad:
    xor eax, eax
aegis_ai_cm_snapshot_v8_exit:
    pop r13
    pop r12
    pop rbx
    ret


; ============================================================
; AEGIS AI V9 - MODEL CHECKPOINT MANAGEMENT
;
; Descriptor layout:
; +0  magic
; +8  model pointer
; +16 backup pointer
; +24 qword count
; +32 generation
; +40 checksum
; +48 state (0 invalid, 1 saved)
; +56 version
;
; Maximum qwords: 8192
; ============================================================

aegis_ai_checkpoint_init_v9:
    test rdi, rdi
    jz aegis_ai_checkpoint_init_v9_bad
    test rsi, rsi
    jz aegis_ai_checkpoint_init_v9_bad
    test rdx, rdx
    jz aegis_ai_checkpoint_init_v9_bad
    test rcx, rcx
    jz aegis_ai_checkpoint_init_v9_bad
    cmp rcx, 8192
    ja aegis_ai_checkpoint_init_v9_bad
    mov rax, 0x414547434B505439
    mov [rdi], rax
    mov [rdi+8], rsi
    mov [rdi+16], rdx
    mov [rdi+24], rcx
    mov qword [rdi+32], 0
    mov qword [rdi+40], 0
    mov qword [rdi+48], 0
    mov qword [rdi+56], 1
    mov eax, 1
    ret
aegis_ai_checkpoint_init_v9_bad:
    xor eax, eax
    ret

aegis_ai_checkpoint_validate_v9:
    test rdi, rdi
    jz aegis_ai_checkpoint_validate_v9_bad
    mov rax, 0x414547434B505439
    cmp [rdi], rax
    jne aegis_ai_checkpoint_validate_v9_bad
    cmp qword [rdi+8], 0
    je aegis_ai_checkpoint_validate_v9_bad
    cmp qword [rdi+16], 0
    je aegis_ai_checkpoint_validate_v9_bad
    cmp qword [rdi+24], 0
    je aegis_ai_checkpoint_validate_v9_bad
    cmp qword [rdi+24], 8192
    ja aegis_ai_checkpoint_validate_v9_bad
    mov eax, 1
    ret
aegis_ai_checkpoint_validate_v9_bad:
    xor eax, eax
    ret

; RDI=buffer, RSI=qword count.
; Returns a 64-bit rotate/xor checksum.
aegis_ai_checkpoint_checksum_v9:
    test rdi, rdi
    jz aegis_ai_checkpoint_checksum_v9_bad
    test rsi, rsi
    jz aegis_ai_checkpoint_checksum_v9_bad
    cmp rsi, 8192
    ja aegis_ai_checkpoint_checksum_v9_bad
    mov r8, rdi
    mov rcx, rsi
    mov rax, 0x9E3779B97F4A7C15
aegis_ai_checkpoint_checksum_v9_loop:
    mov r9, [r8]
    rol rax, 7
    xor rax, r9
    mov rdx, 0x517CC1B727220A95
    add r8, 8
    dec rcx
    jnz aegis_ai_checkpoint_checksum_v9_loop
    ret
aegis_ai_checkpoint_checksum_v9_bad:
    xor eax, eax
    ret

; RDI=destination, RSI=source, RDX=qword count.
aegis_ai_checkpoint_copy_v9:
    test rdi, rdi
    jz aegis_ai_checkpoint_copy_v9_bad
    test rsi, rsi
    jz aegis_ai_checkpoint_copy_v9_bad
    test rdx, rdx
    jz aegis_ai_checkpoint_copy_v9_bad
    cmp rdx, 8192
    ja aegis_ai_checkpoint_copy_v9_bad
    mov rcx, rdx
    rep movsq
    mov eax, 1
    ret
aegis_ai_checkpoint_copy_v9_bad:
    xor eax, eax
    ret

aegis_ai_checkpoint_save_v9:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    call aegis_ai_checkpoint_validate_v9
    test eax, eax
    jz aegis_ai_checkpoint_save_v9_bad
    mov r12, [rbx+8]
    mov r13, [rbx+16]
    mov rdx, [rbx+24]
    mov rdi, r13
    mov rsi, r12
    call aegis_ai_checkpoint_copy_v9
    test eax, eax
    jz aegis_ai_checkpoint_save_v9_bad
    mov rdi, r13
    mov rsi, [rbx+24]
    call aegis_ai_checkpoint_checksum_v9
    mov [rbx+40], rax
    inc qword [rbx+32]
    mov qword [rbx+48], 1
    mov eax, 1
    jmp aegis_ai_checkpoint_save_v9_exit
aegis_ai_checkpoint_save_v9_bad:
    xor eax, eax
aegis_ai_checkpoint_save_v9_exit:
    pop r13
    pop r12
    pop rbx
    ret

aegis_ai_checkpoint_verify_v9:
    push rbx
    mov rbx, rdi
    call aegis_ai_checkpoint_validate_v9
    test eax, eax
    jz aegis_ai_checkpoint_verify_v9_bad
    cmp qword [rbx+48], 1
    jne aegis_ai_checkpoint_verify_v9_bad
    mov rdi, [rbx+16]
    mov rsi, [rbx+24]
    call aegis_ai_checkpoint_checksum_v9
    cmp rax, [rbx+40]
    jne aegis_ai_checkpoint_verify_v9_bad
    mov eax, 1
    pop rbx
    ret
aegis_ai_checkpoint_verify_v9_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_checkpoint_restore_v9:
    push rbx
    mov rbx, rdi
    call aegis_ai_checkpoint_verify_v9
    test eax, eax
    jz aegis_ai_checkpoint_restore_v9_bad
    mov rdi, [rbx+8]
    mov rsi, [rbx+16]
    mov rdx, [rbx+24]
    call aegis_ai_checkpoint_copy_v9
    jmp aegis_ai_checkpoint_restore_v9_exit
aegis_ai_checkpoint_restore_v9_bad:
    xor eax, eax
aegis_ai_checkpoint_restore_v9_exit:
    pop rbx
    ret

aegis_ai_checkpoint_generation_v9:
    call aegis_ai_checkpoint_validate_v9
    test eax, eax
    jz aegis_ai_checkpoint_generation_v9_bad
    mov rax, [rdi+32]
    ret
aegis_ai_checkpoint_generation_v9_bad:
    xor eax, eax
    ret

aegis_ai_checkpoint_state_v9:
    call aegis_ai_checkpoint_validate_v9
    test eax, eax
    jz aegis_ai_checkpoint_state_v9_bad
    mov rax, [rdi+48]
    ret
aegis_ai_checkpoint_state_v9_bad:
    xor eax, eax
    ret

aegis_ai_checkpoint_invalidate_v9:
    call aegis_ai_checkpoint_validate_v9
    test eax, eax
    jz aegis_ai_checkpoint_invalidate_v9_bad
    mov qword [rdi+48], 0
    mov qword [rdi+40], 0
    mov eax, 1
    ret
aegis_ai_checkpoint_invalidate_v9_bad:
    xor eax, eax
    ret

; RDI=first buffer, RSI=second buffer, RDX=qword count.
; Returns 1 if identical, 0 otherwise.
aegis_ai_checkpoint_compare_v9:
    test rdi, rdi
    jz aegis_ai_checkpoint_compare_v9_bad
    test rsi, rsi
    jz aegis_ai_checkpoint_compare_v9_bad
    test rdx, rdx
    jz aegis_ai_checkpoint_compare_v9_bad
    cmp rdx, 8192
    ja aegis_ai_checkpoint_compare_v9_bad
    mov rcx, rdx
aegis_ai_checkpoint_compare_v9_loop:
    mov rax, [rdi]
    cmp rax, [rsi]
    jne aegis_ai_checkpoint_compare_v9_bad
    add rdi, 8
    add rsi, 8
    dec rcx
    jnz aegis_ai_checkpoint_compare_v9_loop
    mov eax, 1
    ret
aegis_ai_checkpoint_compare_v9_bad:
    xor eax, eax
    ret

; RDI=buffer, RSI=qword count.
aegis_ai_checkpoint_zero_v9:
    test rdi, rdi
    jz aegis_ai_checkpoint_zero_v9_bad
    test rsi, rsi
    jz aegis_ai_checkpoint_zero_v9_bad
    cmp rsi, 8192
    ja aegis_ai_checkpoint_zero_v9_bad
    xor eax, eax
    mov rcx, rsi
    rep stosq
    mov eax, 1
    ret
aegis_ai_checkpoint_zero_v9_bad:
    xor eax, eax
    ret

; RDI=descriptor, RSI=destination buffer.
aegis_ai_checkpoint_snapshot_v9:
    push rbx
    mov rbx, rdi
    call aegis_ai_checkpoint_verify_v9
    test eax, eax
    jz aegis_ai_checkpoint_snapshot_v9_bad
    mov rdi, rsi
    mov rsi, [rbx+16]
    mov rdx, [rbx+24]
    call aegis_ai_checkpoint_copy_v9
    jmp aegis_ai_checkpoint_snapshot_v9_exit
aegis_ai_checkpoint_snapshot_v9_bad:
    xor eax, eax
aegis_ai_checkpoint_snapshot_v9_exit:
    pop rbx
    ret

aegis_ai_checkpoint_rollback_v9:
    jmp aegis_ai_checkpoint_restore_v9

aegis_ai_checkpoint_commit_v9:
    jmp aegis_ai_checkpoint_save_v9

aegis_ai_checkpoint_version_v9:
    call aegis_ai_checkpoint_validate_v9
    test eax, eax
    jz aegis_ai_checkpoint_version_v9_bad
    mov rax, [rdi+56]
    ret
aegis_ai_checkpoint_version_v9_bad:
    xor eax, eax
    ret

; RDI=descriptor, RSI=new version.
aegis_ai_checkpoint_set_version_v9:
    push rbx
    mov rbx, rdi
    call aegis_ai_checkpoint_validate_v9
    test eax, eax
    jz aegis_ai_checkpoint_set_version_v9_bad
    test rsi, rsi
    jz aegis_ai_checkpoint_set_version_v9_bad
    mov [rbx+56], rsi
    mov eax, 1
    pop rbx
    ret
aegis_ai_checkpoint_set_version_v9_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_checkpoint_model_ptr_v9:
    call aegis_ai_checkpoint_validate_v9
    test eax, eax
    jz aegis_ai_checkpoint_model_ptr_v9_bad
    mov rax, [rdi+8]
    ret
aegis_ai_checkpoint_model_ptr_v9_bad:
    xor eax, eax
    ret

aegis_ai_checkpoint_backup_ptr_v9:
    call aegis_ai_checkpoint_validate_v9
    test eax, eax
    jz aegis_ai_checkpoint_backup_ptr_v9_bad
    mov rax, [rdi+16]
    ret
aegis_ai_checkpoint_backup_ptr_v9_bad:
    xor eax, eax
    ret

aegis_ai_checkpoint_size_bytes_v9:
    call aegis_ai_checkpoint_validate_v9
    test eax, eax
    jz aegis_ai_checkpoint_size_bytes_v9_bad
    mov rax, [rdi+24]
    shl rax, 3
    ret
aegis_ai_checkpoint_size_bytes_v9_bad:
    xor eax, eax
    ret


; ============================================================
; AEGIS AI V10 - TRAINING CONTROL LIFECYCLE
;
; Context:
; +0  magic
; +8  state: 0 idle, 1 running, 2 paused, 3 stopped, 4 complete
; +16 current epoch
; +24 maximum epochs
; +32 samples per epoch
; +40 processed samples
; +48 accumulated loss (Q16.16)
; +56 last epoch average loss (Q16.16)
; +64 best epoch loss (Q16.16)
; +72 stale epochs
; +80 early-stop patience
;
; Init: RDI=context, RSI=max_epochs, RDX=patience
; ============================================================

aegis_ai_train_ctl_init_v10:
    test rdi, rdi
    jz aegis_ai_train_ctl_init_v10_bad
    test rsi, rsi
    jz aegis_ai_train_ctl_init_v10_bad
    test rdx, rdx
    jz aegis_ai_train_ctl_init_v10_bad
    mov rax, 0x4145475452563130
    mov [rdi], rax
    mov qword [rdi+8], 0
    mov qword [rdi+16], 0
    mov [rdi+24], rsi
    mov qword [rdi+32], 0
    mov qword [rdi+40], 0
    mov qword [rdi+48], 0
    mov qword [rdi+56], 0
    mov qword [rdi+64], 0
    mov qword [rdi+72], 0
    mov [rdi+80], rdx
    mov eax, 1
    ret
aegis_ai_train_ctl_init_v10_bad:
    xor eax, eax
    ret

aegis_ai_train_ctl_validate_v10:
    test rdi, rdi
    jz aegis_ai_train_ctl_validate_v10_bad
    mov rax, 0x4145475452563130
    cmp [rdi], rax
    jne aegis_ai_train_ctl_validate_v10_bad
    cmp qword [rdi+24], 0
    je aegis_ai_train_ctl_validate_v10_bad
    cmp qword [rdi+80], 0
    je aegis_ai_train_ctl_validate_v10_bad
    cmp qword [rdi+8], 4
    ja aegis_ai_train_ctl_validate_v10_bad
    mov eax, 1
    ret
aegis_ai_train_ctl_validate_v10_bad:
    xor eax, eax
    ret

aegis_ai_train_ctl_start_v10:
    push rbx
    mov rbx, rdi
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_start_v10_bad
    cmp qword [rbx+8], 0
    jne aegis_ai_train_ctl_start_v10_bad
    mov qword [rbx+8], 1
    mov eax, 1
    pop rbx
    ret
aegis_ai_train_ctl_start_v10_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_train_ctl_pause_v10:
    push rbx
    mov rbx, rdi
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_pause_v10_bad
    cmp qword [rbx+8], 1
    jne aegis_ai_train_ctl_pause_v10_bad
    mov qword [rbx+8], 2
    mov eax, 1
    pop rbx
    ret
aegis_ai_train_ctl_pause_v10_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_train_ctl_resume_v10:
    push rbx
    mov rbx, rdi
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_resume_v10_bad
    cmp qword [rbx+8], 2
    jne aegis_ai_train_ctl_resume_v10_bad
    mov qword [rbx+8], 1
    mov eax, 1
    pop rbx
    ret
aegis_ai_train_ctl_resume_v10_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_train_ctl_stop_v10:
    push rbx
    mov rbx, rdi
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_stop_v10_bad
    cmp qword [rbx+8], 4
    je aegis_ai_train_ctl_stop_v10_bad
    mov qword [rbx+8], 3
    mov eax, 1
    pop rbx
    ret
aegis_ai_train_ctl_stop_v10_bad:
    xor eax, eax
    pop rbx
    ret

; RDI=context, RSI=sample count.
aegis_ai_train_ctl_set_samples_v10:
    push rbx
    mov rbx, rdi
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_set_samples_v10_bad
    test rsi, rsi
    jz aegis_ai_train_ctl_set_samples_v10_bad
    cmp qword [rbx+8], 1
    jne aegis_ai_train_ctl_set_samples_v10_bad
    mov [rbx+32], rsi
    mov eax, 1
    pop rbx
    ret
aegis_ai_train_ctl_set_samples_v10_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_train_ctl_epoch_begin_v10:
    push rbx
    mov rbx, rdi
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_epoch_begin_v10_bad
    cmp qword [rbx+8], 1
    jne aegis_ai_train_ctl_epoch_begin_v10_bad
    mov rax, [rbx+16]
    cmp rax, [rbx+24]
    jae aegis_ai_train_ctl_epoch_begin_v10_bad
    inc qword [rbx+16]
    mov qword [rbx+40], 0
    mov qword [rbx+48], 0
    mov eax, 1
    pop rbx
    ret
aegis_ai_train_ctl_epoch_begin_v10_bad:
    xor eax, eax
    pop rbx
    ret

; RDI=context, RSI=one sample loss in Q16.16.
aegis_ai_train_ctl_record_sample_v10:
    push rbx
    mov rbx, rdi
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_record_sample_v10_bad
    cmp qword [rbx+8], 1
    jne aegis_ai_train_ctl_record_sample_v10_bad
    mov rax, [rbx+40]
    cmp rax, [rbx+32]
    jae aegis_ai_train_ctl_record_sample_v10_bad
    add [rbx+48], rsi
    inc qword [rbx+40]
    mov eax, 1
    pop rbx
    ret
aegis_ai_train_ctl_record_sample_v10_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_train_ctl_epoch_finish_v10:
    push rbx
    mov rbx, rdi
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_epoch_finish_v10_bad
    cmp qword [rbx+8], 1
    jne aegis_ai_train_ctl_epoch_finish_v10_bad
    mov rcx, [rbx+40]
    test rcx, rcx
    jz aegis_ai_train_ctl_epoch_finish_v10_bad
    cmp rcx, [rbx+32]
    jne aegis_ai_train_ctl_epoch_finish_v10_bad
    mov rax, [rbx+48]
    xor edx, edx
    div rcx
    mov [rbx+56], rax
    mov rdx, [rbx+64]
    test rdx, rdx
    jz aegis_ai_train_ctl_epoch_finish_v10_first
    cmp rax, rdx
    jae aegis_ai_train_ctl_epoch_finish_v10_done
aegis_ai_train_ctl_epoch_finish_v10_first:
    mov [rbx+64], rax
    mov qword [rbx+72], 0
aegis_ai_train_ctl_epoch_finish_v10_done:
    mov eax, 1
    pop rbx
    ret
aegis_ai_train_ctl_epoch_finish_v10_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_train_ctl_early_stop_v10:
    push rbx
    mov rbx, rdi
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_early_stop_v10_bad
    mov rax, [rbx+72]
    cmp rax, [rbx+80]
    jb aegis_ai_train_ctl_early_stop_v10_continue
    mov qword [rbx+8], 3
    xor eax, eax
    pop rbx
    ret
aegis_ai_train_ctl_early_stop_v10_continue:
    mov eax, 1
    pop rbx
    ret
aegis_ai_train_ctl_early_stop_v10_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_train_ctl_progress_v10:
    push rbx
    mov rbx, rdi
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_progress_v10_bad
    mov rax, [rbx+40]
    mov rcx, [rbx+32]
    test rcx, rcx
    jz aegis_ai_train_ctl_progress_v10_bad
    imul rax, 100
    xor edx, edx
    div rcx
    cmp rax, 100
    jbe aegis_ai_train_ctl_progress_v10_done
    mov eax, 100
aegis_ai_train_ctl_progress_v10_done:
    pop rbx
    ret
aegis_ai_train_ctl_progress_v10_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_train_ctl_get_epoch_v10:
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_get_epoch_v10_bad
    mov rax, [rdi+16]
    ret
aegis_ai_train_ctl_get_epoch_v10_bad:
    xor eax, eax
    ret

aegis_ai_train_ctl_get_processed_v10:
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_get_processed_v10_bad
    mov rax, [rdi+40]
    ret
aegis_ai_train_ctl_get_processed_v10_bad:
    xor eax, eax
    ret

aegis_ai_train_ctl_get_last_loss_v10:
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_get_last_loss_v10_bad
    mov rax, [rdi+56]
    ret
aegis_ai_train_ctl_get_last_loss_v10_bad:
    xor eax, eax
    ret

aegis_ai_train_ctl_get_best_loss_v10:
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_get_best_loss_v10_bad
    mov rax, [rdi+64]
    ret
aegis_ai_train_ctl_get_best_loss_v10_bad:
    xor eax, eax
    ret

aegis_ai_train_ctl_get_state_v10:
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_get_state_v10_bad
    mov rax, [rdi+8]
    ret
aegis_ai_train_ctl_get_state_v10_bad:
    xor eax, eax
    ret

aegis_ai_train_ctl_reset_v10:
    push rbx
    mov rbx, rdi
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_reset_v10_bad
    mov qword [rbx+8], 0
    mov qword [rbx+16], 0
    mov qword [rbx+32], 0
    mov qword [rbx+40], 0
    mov qword [rbx+48], 0
    mov qword [rbx+56], 0
    mov qword [rbx+64], 0
    mov qword [rbx+72], 0
    mov eax, 1
    pop rbx
    ret
aegis_ai_train_ctl_reset_v10_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_train_ctl_can_continue_v10:
    push rbx
    mov rbx, rdi
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_can_continue_v10_bad
    cmp qword [rbx+8], 1
    jne aegis_ai_train_ctl_can_continue_v10_bad
    mov rax, [rbx+16]
    cmp rax, [rbx+24]
    jae aegis_ai_train_ctl_can_continue_v10_bad
    mov eax, 1
    pop rbx
    ret
aegis_ai_train_ctl_can_continue_v10_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_train_ctl_complete_v10:
    push rbx
    mov rbx, rdi
    call aegis_ai_train_ctl_validate_v10
    test eax, eax
    jz aegis_ai_train_ctl_complete_v10_bad
    cmp qword [rbx+8], 1
    jne aegis_ai_train_ctl_complete_v10_bad
    mov qword [rbx+8], 4
    mov eax, 1
    pop rbx
    ret
aegis_ai_train_ctl_complete_v10_bad:
    xor eax, eax
    pop rbx
    ret


; ============================================================
; AEGIS AI V11 - DATASET / TRAINING PIPELINE
;
; Dataset descriptor (existing AEGIS dataset layout):
; +0  magic 0x4145474953445331
; +8  dword sample_count
; +12 dword input_count
; +16 dword target_count
; +24 qword input pointer
; +32 qword target pointer
;
; Pipeline context:
; +0   magic
; +8   dataset pointer
; +16  state: 0 idle, 1 running, 2 paused, 3 stopped, 4 complete
; +24  sample_count
; +32  input_count
; +40  target_count
; +48  cursor
; +56  processed samples
; +64  current epoch
; +72  maximum epochs
; +80  current input pointer
; +88  current target pointer
; +96  batch size
; +104 batch processed
; +112 last sample index
;
; Init:
; RDI=context, RSI=dataset, RDX=max_epochs, RCX=batch_size
; Dataset input/target arrays are qword Q16.16 values.
; ============================================================

aegis_ai_dataset_validate_v11:
    test rdi, rdi
    jz aegis_ai_dataset_validate_v11_bad
    mov rax, 0x4145474953445331
    cmp [rdi], rax
    jne aegis_ai_dataset_validate_v11_bad
    cmp dword [rdi+8], 0
    je aegis_ai_dataset_validate_v11_bad
    cmp dword [rdi+12], 0
    je aegis_ai_dataset_validate_v11_bad
    cmp dword [rdi+16], 0
    je aegis_ai_dataset_validate_v11_bad
    cmp qword [rdi+24], 0
    je aegis_ai_dataset_validate_v11_bad
    cmp qword [rdi+32], 0
    je aegis_ai_dataset_validate_v11_bad
    mov eax, 1
    ret
aegis_ai_dataset_validate_v11_bad:
    xor eax, eax
    ret

aegis_ai_pipeline_init_v11:
    test rdi, rdi
    jz aegis_ai_pipeline_init_v11_bad
    test rdx, rdx
    jz aegis_ai_pipeline_init_v11_bad
    test rcx, rcx
    jz aegis_ai_pipeline_init_v11_bad
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    mov rdi, r12
    call aegis_ai_dataset_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_init_v11_bad_saved
    mov rax, 0x4145475049505631
    mov [rbx], rax
    mov [rbx+8], r12
    mov qword [rbx+16], 0
    mov eax, [r12+8]
    mov [rbx+24], rax
    mov eax, [r12+12]
    mov [rbx+32], rax
    mov eax, [r12+16]
    mov [rbx+40], rax
    mov qword [rbx+48], 0
    mov qword [rbx+56], 0
    mov qword [rbx+64], 0
    mov [rbx+72], rdx
    mov qword [rbx+80], 0
    mov qword [rbx+88], 0
    mov [rbx+96], rcx
    mov qword [rbx+104], 0
    mov qword [rbx+112], 0
    mov eax, 1
    pop r12
    pop rbx
    ret
aegis_ai_pipeline_init_v11_bad_saved:
    xor eax, eax
    pop r12
    pop rbx
    ret
aegis_ai_pipeline_init_v11_bad:
    xor eax, eax
    ret

aegis_ai_pipeline_validate_v11:
    test rdi, rdi
    jz aegis_ai_pipeline_validate_v11_bad
    mov rax, 0x4145475049505631
    cmp [rdi], rax
    jne aegis_ai_pipeline_validate_v11_bad
    cmp qword [rdi+8], 0
    je aegis_ai_pipeline_validate_v11_bad
    cmp qword [rdi+24], 0
    je aegis_ai_pipeline_validate_v11_bad
    cmp qword [rdi+32], 0
    je aegis_ai_pipeline_validate_v11_bad
    cmp qword [rdi+40], 0
    je aegis_ai_pipeline_validate_v11_bad
    cmp qword [rdi+72], 0
    je aegis_ai_pipeline_validate_v11_bad
    cmp qword [rdi+96], 0
    je aegis_ai_pipeline_validate_v11_bad
    cmp qword [rdi+48], 0
    jb aegis_ai_pipeline_validate_v11_bad
    mov rax, [rdi+48]
    cmp rax, [rdi+24]
    ja aegis_ai_pipeline_validate_v11_bad
    cmp qword [rdi+16], 4
    ja aegis_ai_pipeline_validate_v11_bad
    mov eax, 1
    ret
aegis_ai_pipeline_validate_v11_bad:
    xor eax, eax
    ret

aegis_ai_pipeline_start_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_start_v11_bad
    cmp qword [rbx+16], 0
    jne aegis_ai_pipeline_start_v11_bad
    mov qword [rbx+16], 1
    mov eax, 1
    pop rbx
    ret
aegis_ai_pipeline_start_v11_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_pipeline_pause_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_pause_v11_bad
    cmp qword [rbx+16], 1
    jne aegis_ai_pipeline_pause_v11_bad
    mov qword [rbx+16], 2
    mov eax, 1
    pop rbx
    ret
aegis_ai_pipeline_pause_v11_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_pipeline_resume_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_resume_v11_bad
    cmp qword [rbx+16], 2
    jne aegis_ai_pipeline_resume_v11_bad
    mov qword [rbx+16], 1
    mov eax, 1
    pop rbx
    ret
aegis_ai_pipeline_resume_v11_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_pipeline_stop_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_stop_v11_bad
    cmp qword [rbx+16], 4
    je aegis_ai_pipeline_stop_v11_bad
    mov qword [rbx+16], 3
    mov eax, 1
    pop rbx
    ret
aegis_ai_pipeline_stop_v11_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_pipeline_epoch_begin_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_epoch_begin_v11_bad
    cmp qword [rbx+16], 1
    jne aegis_ai_pipeline_epoch_begin_v11_bad
    mov rax, [rbx+64]
    cmp rax, [rbx+72]
    jae aegis_ai_pipeline_epoch_begin_v11_bad
    inc qword [rbx+64]
    mov qword [rbx+48], 0
    mov qword [rbx+80], 0
    mov qword [rbx+88], 0
    mov qword [rbx+104], 0
    mov eax, 1
    pop rbx
    ret
aegis_ai_pipeline_epoch_begin_v11_bad:
    xor eax, eax
    pop rbx
    ret

; Returns 1 when a sample is prepared, 0 at end, -1 on error.
aegis_ai_pipeline_next_sample_v11:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_next_sample_v11_bad
    cmp qword [rbx+16], 1
    jne aegis_ai_pipeline_next_sample_v11_bad
    mov r12, [rbx+48]
    cmp r12, [rbx+24]
    jae aegis_ai_pipeline_next_sample_v11_done

    ; Input offset = cursor * input_count * 8.
    mov rax, r12
    mul qword [rbx+32]
    test rdx, rdx
    jnz aegis_ai_pipeline_next_sample_v11_bad
    shl rax, 3
    jc aegis_ai_pipeline_next_sample_v11_bad
    mov r13, [rbx+8]
    mov r14, [r13+24]
    add r14, rax
    jc aegis_ai_pipeline_next_sample_v11_bad
    mov [rbx+80], r14

    ; Target offset = cursor * target_count * 8.
    mov rax, r12
    mul qword [rbx+40]
    test rdx, rdx
    jnz aegis_ai_pipeline_next_sample_v11_bad
    shl rax, 3
    jc aegis_ai_pipeline_next_sample_v11_bad
    mov r14, [r13+32]
    add r14, rax
    jc aegis_ai_pipeline_next_sample_v11_bad
    mov [rbx+88], r14
    mov [rbx+112], r12
    mov eax, 1
    jmp aegis_ai_pipeline_next_sample_v11_exit
aegis_ai_pipeline_next_sample_v11_done:
    xor eax, eax
    jmp aegis_ai_pipeline_next_sample_v11_exit
aegis_ai_pipeline_next_sample_v11_bad:
    mov rax, -1
aegis_ai_pipeline_next_sample_v11_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

aegis_ai_pipeline_input_ptr_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_input_ptr_v11_bad
    mov rax, [rbx+80]
    pop rbx
    ret
aegis_ai_pipeline_input_ptr_v11_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_pipeline_target_ptr_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_target_ptr_v11_bad
    mov rax, [rbx+88]
    pop rbx
    ret
aegis_ai_pipeline_target_ptr_v11_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_pipeline_record_sample_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_record_sample_v11_bad
    cmp qword [rbx+16], 1
    jne aegis_ai_pipeline_record_sample_v11_bad
    cmp qword [rbx+80], 0
    je aegis_ai_pipeline_record_sample_v11_bad
    cmp qword [rbx+88], 0
    je aegis_ai_pipeline_record_sample_v11_bad
    mov rax, [rbx+48]
    cmp rax, [rbx+24]
    jae aegis_ai_pipeline_record_sample_v11_bad
    inc qword [rbx+48]
    inc qword [rbx+56]
    inc qword [rbx+104]
    mov qword [rbx+80], 0
    mov qword [rbx+88], 0
    mov eax, 1
    pop rbx
    ret
aegis_ai_pipeline_record_sample_v11_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_pipeline_epoch_complete_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_epoch_complete_v11_bad
    mov rax, [rbx+48]
    cmp rax, [rbx+24]
    jne aegis_ai_pipeline_epoch_complete_v11_bad
    mov eax, 1
    pop rbx
    ret
aegis_ai_pipeline_epoch_complete_v11_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_pipeline_epoch_finish_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_epoch_finish_v11_bad
    cmp qword [rbx+16], 1
    jne aegis_ai_pipeline_epoch_finish_v11_bad
    mov rax, [rbx+48]
    cmp rax, [rbx+24]
    jne aegis_ai_pipeline_epoch_finish_v11_bad
    mov rax, [rbx+64]
    cmp rax, [rbx+72]
    jb aegis_ai_pipeline_epoch_finish_v11_continue
    mov qword [rbx+16], 4
    mov eax, 1
    pop rbx
    ret
aegis_ai_pipeline_epoch_finish_v11_continue:
    mov eax, 1
    pop rbx
    ret
aegis_ai_pipeline_epoch_finish_v11_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_pipeline_batch_ready_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_batch_ready_v11_bad
    mov rax, [rbx+104]
    cmp rax, [rbx+96]
    jae aegis_ai_pipeline_batch_ready_v11_yes
    mov rax, [rbx+48]
    cmp rax, [rbx+24]
    jae aegis_ai_pipeline_batch_ready_v11_yes
    xor eax, eax
    pop rbx
    ret
aegis_ai_pipeline_batch_ready_v11_yes:
    mov eax, 1
    pop rbx
    ret
aegis_ai_pipeline_batch_ready_v11_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_pipeline_batch_reset_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_batch_reset_v11_bad
    cmp qword [rbx+16], 1
    jne aegis_ai_pipeline_batch_reset_v11_bad
    mov qword [rbx+104], 0
    mov eax, 1
    pop rbx
    ret
aegis_ai_pipeline_batch_reset_v11_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_pipeline_progress_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_progress_v11_bad
    mov rax, [rbx+48]
    imul rax, 100
    xor edx, edx
    div qword [rbx+24]
    cmp rax, 100
    jbe aegis_ai_pipeline_progress_v11_done
    mov eax, 100
aegis_ai_pipeline_progress_v11_done:
    pop rbx
    ret
aegis_ai_pipeline_progress_v11_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_pipeline_remaining_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_remaining_v11_bad
    mov rax, [rbx+24]
    sub rax, [rbx+48]
    pop rbx
    ret
aegis_ai_pipeline_remaining_v11_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_pipeline_state_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_state_v11_bad
    mov rax, [rbx+16]
    pop rbx
    ret
aegis_ai_pipeline_state_v11_bad:
    xor eax, eax
    pop rbx
    ret

aegis_ai_pipeline_reset_v11:
    push rbx
    mov rbx, rdi
    call aegis_ai_pipeline_validate_v11
    test eax, eax
    jz aegis_ai_pipeline_reset_v11_bad
    mov qword [rbx+16], 0
    mov qword [rbx+48], 0
    mov qword [rbx+56], 0
    mov qword [rbx+64], 0
    mov qword [rbx+80], 0
    mov qword [rbx+88], 0
    mov qword [rbx+104], 0
    mov qword [rbx+112], 0
    mov eax, 1
    pop rbx
    ret
aegis_ai_pipeline_reset_v11_bad:
    xor eax, eax
    pop rbx
    ret


; ============================================================
; AEGIS OS V12 - KERNEL MEMORY ARENA
;
; Descriptor (64 bytes):
; +0  magic
; +8  base address
; +16 capacity bytes
; +24 current offset
; +32 cumulative allocation count
; +40 high-water offset
; +48 failed allocation count
; +56 last returned pointer
;
; Allocation is monotonic. Individual free is not supported.
; Rewind/reset recover arena space.
; ============================================================

aegis_mem_arena_init_v12:
    test rdi, rdi
    jz aegis_mem_arena_init_v12_bad
    test rsi, rsi
    jz aegis_mem_arena_init_v12_bad
    test rdx, rdx
    jz aegis_mem_arena_init_v12_bad
    mov rax, rsi
    add rax, rdx
    jc aegis_mem_arena_init_v12_bad
    mov rax, 0x4145474D454D5632
    mov [rdi], rax
    mov [rdi+8], rsi
    mov [rdi+16], rdx
    mov qword [rdi+24], 0
    mov qword [rdi+32], 0
    mov qword [rdi+40], 0
    mov qword [rdi+48], 0
    mov qword [rdi+56], 0
    mov eax, 1
    ret
aegis_mem_arena_init_v12_bad:
    xor eax, eax
    ret

aegis_mem_arena_validate_v12:
    test rdi, rdi
    jz aegis_mem_arena_validate_v12_bad
    mov rax, 0x4145474D454D5632
    cmp [rdi], rax
    jne aegis_mem_arena_validate_v12_bad
    cmp qword [rdi+8], 0
    je aegis_mem_arena_validate_v12_bad
    cmp qword [rdi+16], 0
    je aegis_mem_arena_validate_v12_bad
    mov rax, [rdi+8]
    add rax, [rdi+16]
    jc aegis_mem_arena_validate_v12_bad
    mov rax, [rdi+24]
    cmp rax, [rdi+16]
    ja aegis_mem_arena_validate_v12_bad
    mov eax, 1
    ret
aegis_mem_arena_validate_v12_bad:
    xor eax, eax
    ret

; RDI=value. Returns 1 if nonzero power of two.
aegis_mem_is_power2_v12:
    test rdi, rdi
    jz aegis_mem_is_power2_v12_bad
    lea rax, [rdi-1]
    test rax, rdi
    jnz aegis_mem_is_power2_v12_bad
    mov eax, 1
    ret
aegis_mem_is_power2_v12_bad:
    xor eax, eax
    ret

; RDI=value, RSI=power-of-two alignment.
; Returns aligned value or zero on overflow/invalid alignment.
aegis_mem_align_up_v12:
    test rsi, rsi
    jz aegis_mem_align_up_v12_bad
    lea rax, [rsi-1]
    test rax, rsi
    jnz aegis_mem_align_up_v12_bad
    mov rax, rdi
    add rax, rsi
    jc aegis_mem_align_up_v12_bad
    dec rax
    neg rsi
    and rax, rsi
    ret
aegis_mem_align_up_v12_bad:
    xor eax, eax
    ret

; RDI=context, RSI=size, RDX=alignment.
; Returns pointer or zero.
aegis_mem_arena_alloc_aligned_v12:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov rbx, rdi
    mov r12, rsi
    mov r15, rdx

    test r12, r12
    jz aegis_mem_arena_alloc_aligned_v12_bad
    mov rdi, rbx
    call aegis_mem_arena_validate_v12
    test eax, eax
    jz aegis_mem_arena_alloc_aligned_v12_bad

    mov rdi, r15
    call aegis_mem_is_power2_v12
    test eax, eax
    jz aegis_mem_arena_alloc_aligned_v12_fail_valid

    mov r13, [rbx+8]
    mov r14, [rbx+24]

    mov rax, r13
    add rax, r14
    jc aegis_mem_arena_alloc_aligned_v12_fail_valid

    add rax, r15
    jc aegis_mem_arena_alloc_aligned_v12_fail_valid
    dec rax
    mov rdx, r15
    neg rdx
    and rax, rdx

    cmp rax, r13
    jb aegis_mem_arena_alloc_aligned_v12_fail_valid

    mov rdx, rax
    sub rdx, r13
    jc aegis_mem_arena_alloc_aligned_v12_fail_valid
    add rdx, r12
    jc aegis_mem_arena_alloc_aligned_v12_fail_valid

    cmp rdx, [rbx+16]
    ja aegis_mem_arena_alloc_aligned_v12_fail_valid

    mov [rbx+24], rdx
    inc qword [rbx+32]
    cmp rdx, [rbx+40]
    jbe aegis_mem_arena_alloc_aligned_v12_high_done
    mov [rbx+40], rdx
aegis_mem_arena_alloc_aligned_v12_high_done:
    mov [rbx+56], rax
    jmp aegis_mem_arena_alloc_aligned_v12_exit

aegis_mem_arena_alloc_aligned_v12_fail_valid:
    inc qword [rbx+48]
aegis_mem_arena_alloc_aligned_v12_bad:
    xor eax, eax

aegis_mem_arena_alloc_aligned_v12_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=context, RSI=size. Default alignment = 8.
aegis_mem_arena_alloc_v12:
    mov rdx, 8
    jmp aegis_mem_arena_alloc_aligned_v12

; RDI=context, RSI=size. Returns zero-filled memory.
aegis_mem_arena_alloc_zero_v12:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    call aegis_mem_arena_alloc_v12
    test rax, rax
    jz aegis_mem_arena_alloc_zero_v12_bad
    mov rdi, rax
    xor eax, eax
    mov rcx, r12
    rep stosb
    mov rax, [rbx+56]
    pop r12
    pop rbx
    ret
aegis_mem_arena_alloc_zero_v12_bad:
    xor eax, eax
    pop r12
    pop rbx
    ret

; Returns current offset as a rewind marker.
aegis_mem_arena_mark_v12:
    call aegis_mem_arena_validate_v12
    test eax, eax
    jz aegis_mem_arena_mark_v12_bad
    mov rax, [rdi+24]
    ret
aegis_mem_arena_mark_v12_bad:
    xor eax, eax
    ret

; RDI=context, RSI=marker.
aegis_mem_arena_rewind_v12:
    push rbx
    mov rbx, rdi
    call aegis_mem_arena_validate_v12
    test eax, eax
    jz aegis_mem_arena_rewind_v12_bad
    cmp rsi, [rbx+24]
    ja aegis_mem_arena_rewind_v12_bad
    mov [rbx+24], rsi
    mov qword [rbx+56], 0
    mov eax, 1
    pop rbx
    ret
aegis_mem_arena_rewind_v12_bad:
    xor eax, eax
    pop rbx
    ret

aegis_mem_arena_reset_v12:
    push rbx
    mov rbx, rdi
    call aegis_mem_arena_validate_v12
    test eax, eax
    jz aegis_mem_arena_reset_v12_bad
    mov qword [rbx+24], 0
    mov qword [rbx+32], 0
    mov qword [rbx+56], 0
    mov eax, 1
    pop rbx
    ret
aegis_mem_arena_reset_v12_bad:
    xor eax, eax
    pop rbx
    ret

; RDI=context, RSI=pointer, RDX=byte count.
; Checks whether the complete range lies within used arena space.
aegis_mem_arena_contains_v12:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    call aegis_mem_arena_validate_v12
    test eax, eax
    jz aegis_mem_arena_contains_v12_bad
    test r13, r13
    jz aegis_mem_arena_contains_v12_bad
    mov rax, [rbx+8]
    add rax, [rbx+24]
    jc aegis_mem_arena_contains_v12_bad
    cmp r12, [rbx+8]
    jb aegis_mem_arena_contains_v12_bad
    mov rdx, r12
    add rdx, r13
    jc aegis_mem_arena_contains_v12_bad
    cmp rdx, rax
    ja aegis_mem_arena_contains_v12_bad
    mov eax, 1
    pop r13
    pop r12
    pop rbx
    ret
aegis_mem_arena_contains_v12_bad:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; RDI=context, RSI=pointer. Returns byte offset or -1.
aegis_mem_arena_ptr_offset_v12:
    push rbx
    mov rbx, rdi
    call aegis_mem_arena_validate_v12
    test eax, eax
    jz aegis_mem_arena_ptr_offset_v12_bad
    cmp rsi, [rbx+8]
    jb aegis_mem_arena_ptr_offset_v12_bad
    mov rax, [rbx+8]
    add rax, [rbx+24]
    cmp rsi, rax
    jae aegis_mem_arena_ptr_offset_v12_bad
    mov rax, rsi
    sub rax, [rbx+8]
    pop rbx
    ret
aegis_mem_arena_ptr_offset_v12_bad:
    mov rax, -1
    pop rbx
    ret

aegis_mem_arena_used_v12:
    call aegis_mem_arena_validate_v12
    test eax, eax
    jz aegis_mem_arena_used_v12_bad
    mov rax, [rdi+24]
    ret
aegis_mem_arena_used_v12_bad:
    xor eax, eax
    ret

aegis_mem_arena_remaining_v12:
    call aegis_mem_arena_validate_v12
    test eax, eax
    jz aegis_mem_arena_remaining_v12_bad
    mov rax, [rdi+16]
    sub rax, [rdi+24]
    ret
aegis_mem_arena_remaining_v12_bad:
    xor eax, eax
    ret

aegis_mem_arena_capacity_v12:
    call aegis_mem_arena_validate_v12
    test eax, eax
    jz aegis_mem_arena_capacity_v12_bad
    mov rax, [rdi+16]
    ret
aegis_mem_arena_capacity_v12_bad:
    xor eax, eax
    ret

aegis_mem_arena_alloc_count_v12:
    call aegis_mem_arena_validate_v12
    test eax, eax
    jz aegis_mem_arena_alloc_count_v12_bad
    mov rax, [rdi+32]
    ret
aegis_mem_arena_alloc_count_v12_bad:
    xor eax, eax
    ret

aegis_mem_arena_highwater_v12:
    call aegis_mem_arena_validate_v12
    test eax, eax
    jz aegis_mem_arena_highwater_v12_bad
    mov rax, [rdi+40]
    ret
aegis_mem_arena_highwater_v12_bad:
    xor eax, eax
    ret

aegis_mem_arena_failure_count_v12:
    call aegis_mem_arena_validate_v12
    test eax, eax
    jz aegis_mem_arena_failure_count_v12_bad
    mov rax, [rdi+48]
    ret
aegis_mem_arena_failure_count_v12_bad:
    xor eax, eax
    ret

aegis_mem_arena_last_ptr_v12:
    call aegis_mem_arena_validate_v12
    test eax, eax
    jz aegis_mem_arena_last_ptr_v12_bad
    mov rax, [rdi+56]
    ret
aegis_mem_arena_last_ptr_v12_bad:
    xor eax, eax
    ret

; RDI=pointer, RSI=power-of-two alignment.
aegis_mem_is_aligned_v12:
    test rsi, rsi
    jz aegis_mem_is_aligned_v12_bad
    lea rax, [rsi-1]
    test rax, rsi
    jnz aegis_mem_is_aligned_v12_bad
    mov rax, rdi
    and rax, rsi
    dec rsi
    test rdi, rsi
    jnz aegis_mem_is_aligned_v12_bad
    mov eax, 1
    ret
aegis_mem_is_aligned_v12_bad:
    xor eax, eax
    ret


; ============================================================
; AEGIS OS V13 - PHYSICAL FRAME BITMAP MANAGER
;
; Descriptor: 80 bytes
; +0  magic
; +8  bitmap pointer
; +16 frame count
; +24 physical base
; +32 frame size
; +40 free count
; +48 allocated count
; +56 allocation search hint
; +64 failed allocation count
; +72 bitmap byte count
;
; Bitmap: 1 = reserved/allocated, 0 = free.
; Caller must provide at least ceil(frame_count / 8) bytes.
; ============================================================

aegis_frame_init_v13:
    push rbx
    push r12
    push r13
    push r14
    push r15

    test rdi, rdi
    jz aegis_frame_init_v13_bad
    test rsi, rsi
    jz aegis_frame_init_v13_bad
    test rdx, rdx
    jz aegis_frame_init_v13_bad
    test rcx, rcx
    jz aegis_frame_init_v13_bad
    test r8, r8
    jz aegis_frame_init_v13_bad

    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    mov r15, r8

    mov rax, r15
    dec rax
    test rax, r15
    jnz aegis_frame_init_v13_bad

    mov rax, r13
    mul r15
    test rdx, rdx
    jnz aegis_frame_init_v13_bad
    add rax, r14
    jc aegis_frame_init_v13_bad

    mov rax, r13
    add rax, 7
    jc aegis_frame_init_v13_bad
    shr rax, 3

    mov rdi, r12
    xor ecx, ecx
    mov rcx, rax
    xor eax, eax
    rep stosb

    mov rax, 0x4145474652414D31
    mov [rbx], rax
    mov [rbx+8], r12
    mov [rbx+16], r13
    mov [rbx+24], r14
    mov [rbx+32], r15
    mov [rbx+40], r13
    mov qword [rbx+48], 0
    mov qword [rbx+56], 0
    mov qword [rbx+64], 0

    mov rax, r13
    add rax, 7
    shr rax, 3
    mov [rbx+72], rax

    ; Bits beyond frame_count are reserved.
    mov rax, r13
    and eax, 7
    jz aegis_frame_init_v13_done

    ; Account reserved tail bits in frame counters.
    mov rdx, 8
    sub rdx, rax
    sub [rbx+40], rdx
    add [rbx+48], rdx

    mov ecx, eax
    mov eax, 0xFF
    mov edx, 0xFF
    shr edx, cl
    not dl

    mov rdi, r12
    mov rax, r13
    shr rax, 3
    add rdi, rax
    or byte [rdi], dl

aegis_frame_init_v13_done:
    mov eax, 1
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

aegis_frame_init_v13_bad:
    xor eax, eax
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
aegis_frame_validate_v13:
    test rdi, rdi
    jz aegis_frame_validate_v13_bad
    mov rax, 0x4145474652414D31
    cmp [rdi], rax
    jne aegis_frame_validate_v13_bad
    cmp qword [rdi+8], 0
    je aegis_frame_validate_v13_bad
    cmp qword [rdi+16], 0
    je aegis_frame_validate_v13_bad
    cmp qword [rdi+32], 0
    je aegis_frame_validate_v13_bad
    mov rax, [rdi+16]
    mov rcx, [rdi+32]
    mul rcx
    test rdx, rdx
    jnz aegis_frame_validate_v13_bad
    add rax, [rdi+24]
    jc aegis_frame_validate_v13_bad
    mov rax, [rdi+40]
    add rax, [rdi+48]
    jc aegis_frame_validate_v13_bad
    cmp rax, [rdi+16]
    jne aegis_frame_validate_v13_bad
    mov eax, 1
    ret
aegis_frame_validate_v13_bad:
    xor eax, eax
    ret

; RDI=frame count, returns ceil(count/8).
aegis_frame_bitmap_bytes_v13:
    test rdi, rdi
    jz aegis_frame_bitmap_bytes_v13_bad
    mov rax, rdi
    add rax, 7
    jc aegis_frame_bitmap_bytes_v13_bad
    shr rax, 3
    ret
aegis_frame_bitmap_bytes_v13_bad:
    xor eax, eax
    ret

; RDI=descriptor, RSI=index. Returns EAX=0/1, -1 invalid.
aegis_frame_get_bit_v13:
    push rbx
    mov rbx, rdi
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_get_bit_v13_bad
    cmp rsi, [rbx+16]
    jae aegis_frame_get_bit_v13_bad
    mov rax, rsi
    mov rcx, rsi
    and ecx, 7
    shr rax, 3
    mov rdx, [rbx+8]
    movzx eax, byte [rdx+rax]
    shr eax, cl
    and eax, 1
    pop rbx
    ret
aegis_frame_get_bit_v13_bad:
    mov eax, -1
    pop rbx
    ret

; RDI=descriptor, RSI=index. Marks frame used.
aegis_frame_set_bit_v13:
    push rbx
    mov rbx, rdi
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_set_bit_v13_bad
    cmp rsi, [rbx+16]
    jae aegis_frame_set_bit_v13_bad
    mov rax, rsi
    mov rcx, rsi
    and ecx, 7
    shr rax, 3
    mov rdx, [rbx+8]
    movzx r8d, byte [rdx+rax]
    bt r8d, ecx
    jc aegis_frame_set_bit_v13_already
    bts r8d, ecx
    mov [rdx+rax], r8b
    dec qword [rbx+40]
    inc qword [rbx+48]
aegis_frame_set_bit_v13_already:
    mov eax, 1
    pop rbx
    ret
aegis_frame_set_bit_v13_bad:
    xor eax, eax
    pop rbx
    ret

; RDI=descriptor, RSI=index. Marks frame free.
aegis_frame_clear_bit_v13:
    push rbx
    mov rbx, rdi
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_clear_bit_v13_bad
    cmp rsi, [rbx+16]
    jae aegis_frame_clear_bit_v13_bad
    mov rax, rsi
    mov rcx, rsi
    and ecx, 7
    shr rax, 3
    mov rdx, [rbx+8]
    movzx r8d, byte [rdx+rax]
    bt r8d, ecx
    jnc aegis_frame_clear_bit_v13_already
    btr r8d, ecx
    mov [rdx+rax], r8b
    inc qword [rbx+40]
    dec qword [rbx+48]
aegis_frame_clear_bit_v13_already:
    mov eax, 1
    pop rbx
    ret
aegis_frame_clear_bit_v13_bad:
    xor eax, eax
    pop rbx
    ret

; Returns physical address of first free frame, or zero.
aegis_frame_alloc_v13:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_alloc_v13_bad
    cmp qword [rbx+40], 0
    je aegis_frame_alloc_v13_fail

    mov r12, [rbx+56]
    xor r13d, r13d
aegis_frame_alloc_v13_scan:
    cmp r13, [rbx+16]
    jae aegis_frame_alloc_v13_wrap
    mov rax, r12
    add rax, r13
    cmp rax, [rbx+16]
    jb aegis_frame_alloc_v13_index_ok
    sub rax, [rbx+16]
aegis_frame_alloc_v13_index_ok:
    mov rsi, rax
    mov rdi, rbx
    call aegis_frame_get_bit_v13
    cmp eax, 0
    je aegis_frame_alloc_v13_found
    inc r13
    jmp aegis_frame_alloc_v13_scan

aegis_frame_alloc_v13_wrap:
    jmp aegis_frame_alloc_v13_fail

aegis_frame_alloc_v13_found:
    mov r12, rsi
    mov rdi, rbx
    mov rsi, r12
    call aegis_frame_set_bit_v13
    test eax, eax
    jz aegis_frame_alloc_v13_fail
    mov rax, r12
    inc rax
    cmp rax, [rbx+16]
    jb aegis_frame_alloc_v13_hint_ok
    xor eax, eax
aegis_frame_alloc_v13_hint_ok:
    mov [rbx+56], rax
    mov rax, r12
    mul qword [rbx+32]
    test rdx, rdx
    jnz aegis_frame_alloc_v13_bad
    add rax, [rbx+24]
    jc aegis_frame_alloc_v13_bad
    jmp aegis_frame_alloc_v13_exit

aegis_frame_alloc_v13_fail:
    inc qword [rbx+64]
aegis_frame_alloc_v13_bad:
    xor eax, eax
aegis_frame_alloc_v13_exit:
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=physical address. Returns 1/0.
aegis_frame_free_v13:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_free_v13_bad
    mov rax, r12
    sub rax, [rbx+24]
    jc aegis_frame_free_v13_bad
    xor edx, edx
    div qword [rbx+32]
    test rdx, rdx
    jnz aegis_frame_free_v13_bad
    cmp rax, [rbx+16]
    jae aegis_frame_free_v13_bad
    mov rsi, rax
    mov rdi, rbx
    call aegis_frame_get_bit_v13
    cmp eax, 1
    jne aegis_frame_free_v13_bad
    mov rdi, rbx
    mov rsi, rax
    ; Recalculate index: get_bit result is not the index.
    mov rax, r12
    sub rax, [rbx+24]
    xor edx, edx
    div qword [rbx+32]
    mov rsi, rax
    call aegis_frame_clear_bit_v13
    pop r12
    pop rbx
    ret
aegis_frame_free_v13_bad:
    xor eax, eax
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=index. Reserve one frame.
aegis_frame_reserve_v13:
    jmp aegis_frame_set_bit_v13

; RDI=descriptor, RSI=index. Release one frame.
aegis_frame_release_v13:
    jmp aegis_frame_clear_bit_v13

; RDI=descriptor, RSI=start index, RDX=count.
aegis_frame_reserve_range_v13:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_reserve_range_v13_bad
    test r13, r13
    jz aegis_frame_reserve_range_v13_bad
    mov rax, r12
    add rax, r13
    jc aegis_frame_reserve_range_v13_bad
    cmp rax, [rbx+16]
    ja aegis_frame_reserve_range_v13_bad
aegis_frame_reserve_range_v13_loop:
    mov rdi, rbx
    mov rsi, r12
    call aegis_frame_set_bit_v13
    test eax, eax
    jz aegis_frame_reserve_range_v13_bad
    inc r12
    dec r13
    jnz aegis_frame_reserve_range_v13_loop
    mov eax, 1
    pop r13
    pop r12
    pop rbx
    ret
aegis_frame_reserve_range_v13_bad:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=start index, RDX=count.
aegis_frame_release_range_v13:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_release_range_v13_bad
    test r13, r13
    jz aegis_frame_release_range_v13_bad
    mov rax, r12
    add rax, r13
    jc aegis_frame_release_range_v13_bad
    cmp rax, [rbx+16]
    ja aegis_frame_release_range_v13_bad
aegis_frame_release_range_v13_loop:
    mov rdi, rbx
    mov rsi, r12
    call aegis_frame_clear_bit_v13
    test eax, eax
    jz aegis_frame_release_range_v13_bad
    inc r12
    dec r13
    jnz aegis_frame_release_range_v13_loop
    mov eax, 1
    pop r13
    pop r12
    pop rbx
    ret
aegis_frame_release_range_v13_bad:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor. Returns first free frame index or -1.
aegis_frame_find_free_v13:
    push rbx
    push r12
    mov rbx, rdi
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_find_free_v13_bad
    xor r12d, r12d
aegis_frame_find_free_v13_loop:
    cmp r12, [rbx+16]
    jae aegis_frame_find_free_v13_bad
    mov rdi, rbx
    mov rsi, r12
    call aegis_frame_get_bit_v13
    test eax, eax
    jz aegis_frame_find_free_v13_found
    inc r12
    jmp aegis_frame_find_free_v13_loop
aegis_frame_find_free_v13_found:
    mov rax, r12
    pop r12
    pop rbx
    ret
aegis_frame_find_free_v13_bad:
    mov rax, -1
    pop r12
    pop rbx
    ret

aegis_frame_free_count_v13:
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_free_count_v13_bad
    mov rax, [rdi+40]
    ret
aegis_frame_free_count_v13_bad:
    xor eax, eax
    ret

aegis_frame_used_count_v13:
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_used_count_v13_bad
    mov rax, [rdi+48]
    ret
aegis_frame_used_count_v13_bad:
    xor eax, eax
    ret

aegis_frame_total_count_v13:
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_total_count_v13_bad
    mov rax, [rdi+16]
    ret
aegis_frame_total_count_v13_bad:
    xor eax, eax
    ret

; RDI=descriptor, RSI=physical address. Returns index or -1.
aegis_frame_phys_to_index_v13:
    push rbx
    mov rbx, rdi
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_phys_to_index_v13_bad
    mov rax, rsi
    sub rax, [rbx+24]
    jc aegis_frame_phys_to_index_v13_bad
    xor edx, edx
    div qword [rbx+32]
    test rdx, rdx
    jnz aegis_frame_phys_to_index_v13_bad
    cmp rax, [rbx+16]
    jae aegis_frame_phys_to_index_v13_bad
    pop rbx
    ret
aegis_frame_phys_to_index_v13_bad:
    mov rax, -1
    pop rbx
    ret

; RDI=descriptor, RSI=index. Returns physical address or zero.
aegis_frame_index_to_phys_v13:
    push rbx
    mov rbx, rdi
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_index_to_phys_v13_bad
    cmp rsi, [rbx+16]
    jae aegis_frame_index_to_phys_v13_bad
    mov rax, rsi
    mul qword [rbx+32]
    test rdx, rdx
    jnz aegis_frame_index_to_phys_v13_bad
    add rax, [rbx+24]
    jc aegis_frame_index_to_phys_v13_bad
    pop rbx
    ret
aegis_frame_index_to_phys_v13_bad:
    xor eax, eax
    pop rbx
    ret

aegis_frame_reset_hint_v13:
    push rbx
    mov rbx, rdi
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_reset_hint_v13_bad
    mov qword [rbx+56], 0
    mov eax, 1
    pop rbx
    ret
aegis_frame_reset_hint_v13_bad:
    xor eax, eax
    pop rbx
    ret

; RDI=descriptor, RSI=output buffer (5 qwords).
; Output: total, free, used, hint, failures.
aegis_frame_stats_v13:
    push rbx
    mov rbx, rdi
    call aegis_frame_validate_v13
    test eax, eax
    jz aegis_frame_stats_v13_bad
    test rsi, rsi
    jz aegis_frame_stats_v13_bad
    mov rax, [rbx+16]
    mov [rsi], rax
    mov rax, [rbx+40]
    mov [rsi+8], rax
    mov rax, [rbx+48]
    mov [rsi+16], rax
    mov rax, [rbx+56]
    mov [rsi+24], rax
    mov rax, [rbx+64]
    mov [rsi+32], rax
    mov eax, 1
    pop rbx
    ret
aegis_frame_stats_v13_bad:
    xor eax, eax
    pop rbx
    ret


; ============================================================
; AEGIS OS - V14 VIRTUAL MEMORY CORE
; Existing huge-page mappings are preserved.
; RDI=virtual address, RSI=optional PML4 root.
; ============================================================

BITS 64

; RDI=address. EAX=1 canonical, 0 invalid.
aegis_vm_canonical_v14:
    mov rax,rdi
    shl rax,16
    sar rax,16
    cmp rax,rdi
    jne aegis_vm_canonical_v14_bad
    mov eax,1
    ret
aegis_vm_canonical_v14_bad:
    xor eax,eax
    ret

; RDI=virtual address, RSI=output array (4 qwords).
; Stores PML4, PDPT, PD, PT indices.
aegis_vm_indices_v14:
    test rsi,rsi
    jz aegis_vm_indices_v14_bad
    push rbx
    mov rbx,rsi
    call aegis_vm_canonical_v14
    test eax,eax
    jz aegis_vm_indices_v14_bad_pop
    mov rax,rdi
    shr rax,39
    and eax,511
    mov [rbx],rax
    mov rax,rdi
    shr rax,30
    and eax,511
    mov [rbx+8],rax
    mov rax,rdi
    shr rax,21
    and eax,511
    mov [rbx+16],rax
    mov rax,rdi
    shr rax,12
    and eax,511
    mov [rbx+24],rax
    mov eax,1
    pop rbx
    ret
aegis_vm_indices_v14_bad_pop:
    pop rbx
aegis_vm_indices_v14_bad:
    xor eax,eax
    ret

; RDI=virtual address, RSI=optional PML4 root (0=current CR3).
; Returns RAX=entry pointer, RDX=status:
; 0=4KiB PTE, 1=noncanonical, 2=not present,
; 3=1GiB page, 4=2MiB page, 5=invalid root.
; Page-table physical addresses must be identity accessible.
aegis_vm_walk_v14:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12,rdi
    call aegis_vm_canonical_v14
    test eax,eax
    jz aegis_vm_walk_v14_noncanonical

    mov rbx,rsi
    test rbx,rbx
    jnz aegis_vm_walk_v14_root_given
    mov rbx,cr3
    mov r10,0x000FFFFFFFFFF000
    and rbx,r10
aegis_vm_walk_v14_root_given:
    test rbx,0xfff
    jnz aegis_vm_walk_v14_badroot
    test rbx,rbx
    jz aegis_vm_walk_v14_badroot

    mov rax,r12
    shr rax,39
    and eax,511
    lea r14,[rbx+rax*8]
    mov r15,[r14]
    test r15,1
    jz aegis_vm_walk_v14_missing

    mov rax,r15
    mov r10,0x000FFFFFFFFFF000
    and rax,r10
    mov r13,r12
    shr r13,30
    and r13d,511
    lea r14,[rax+r13*8]
    mov r15,[r14]
    test r15,1
    jz aegis_vm_walk_v14_missing
    test r15,0x80
    jnz aegis_vm_walk_v14_huge1g

    mov rax,r15
    mov r10,0x000FFFFFFFFFF000
    and rax,r10
    mov r13,r12
    shr r13,21
    and r13d,511
    lea r14,[rax+r13*8]
    mov r15,[r14]
    test r15,1
    jz aegis_vm_walk_v14_missing
    test r15,0x80
    jnz aegis_vm_walk_v14_huge2m

    mov rax,r15
    mov r10,0x000FFFFFFFFFF000
    and rax,r10
    mov r13,r12
    shr r13,12
    and r13d,511
    lea r14,[rax+r13*8]
    mov r15,[r14]
    test r15,1
    jz aegis_vm_walk_v14_missing

    mov rax,r14
    xor edx,edx
    jmp aegis_vm_walk_v14_exit

aegis_vm_walk_v14_huge1g:
    mov rax,r14
    mov edx,3
    jmp aegis_vm_walk_v14_exit

aegis_vm_walk_v14_huge2m:
    mov rax,r14
    mov edx,4
    jmp aegis_vm_walk_v14_exit

aegis_vm_walk_v14_noncanonical:
    xor eax,eax
    mov edx,1
    jmp aegis_vm_walk_v14_exit

aegis_vm_walk_v14_missing:
    xor eax,eax
    mov edx,2
    jmp aegis_vm_walk_v14_exit

aegis_vm_walk_v14_badroot:
    xor eax,eax
    mov edx,5

aegis_vm_walk_v14_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=virtual address, RSI=optional root.
; RAX=physical address, RDX=status.
; Supports 4KiB, 2MiB and 1GiB leaf mappings.
aegis_vm_translate_v14:
    push r12
    mov r12,rdi
    call aegis_vm_walk_v14
    test edx,edx
    jz aegis_vm_translate_v14_4k
    cmp edx,3
    je aegis_vm_translate_v14_1g
    cmp edx,4
    je aegis_vm_translate_v14_2m
    xor eax,eax
    jmp aegis_vm_translate_v14_exit
aegis_vm_translate_v14_4k:
    mov rax,[rax]
    mov r10,0x000FFFFFFFFFF000
    and rax,r10
    mov rdx,r12
    and rdx,0xfff
    add rax,rdx
    xor edx,edx
    jmp aegis_vm_translate_v14_exit
aegis_vm_translate_v14_2m:
    mov rax,[rax]
    mov r10,0x000FFFFFFFE00000
    and rax,r10
    mov rdx,r12
    and rdx,0x1fffff
    add rax,rdx
    mov edx,4
    jmp aegis_vm_translate_v14_exit
aegis_vm_translate_v14_1g:
    mov rax,[rax]
    mov r10,0x000FFFFFC0000000
    and rax,r10
    mov rdx,r12
    and rdx,0x3fffffff
    add rax,rdx
    mov edx,3
aegis_vm_translate_v14_exit:
    pop r12
    ret

; RDI=virtual page, RSI=physical page, RDX=flags, RCX=optional root.
; Requires an existing PT. Flags: low 12 bits + NX bit.
; Returns EAX=1 success, 0 failure.
aegis_vm_map4k_v14:
    push r12
    push r13
    push r14
    mov r12,rdi
    mov r13,rsi
    mov r14,rdx

    test r12,0xfff
    jnz aegis_vm_map4k_v14_bad
    test r13,0xfff
    jnz aegis_vm_map4k_v14_bad
    mov rax,r13
    mov r10,0x000FFFFFFFFFF000
    and rax,r10
    cmp rax,r13
    jne aegis_vm_map4k_v14_bad

    mov rax,r14
    mov r10,0x8000000000000fff
    and rax,r10
    cmp rax,r14
    jne aegis_vm_map4k_v14_bad
    test r14,1
    jz aegis_vm_map4k_v14_bad

    mov rdi,r12
    mov rsi,rcx
    call aegis_vm_walk_v14
    test edx,edx
    jnz aegis_vm_map4k_v14_bad
    cmp qword [rax],0
    jne aegis_vm_map4k_v14_bad

    mov rdx,r13
    or rdx,r14
    mov [rax],rdx
    invlpg [r12]
    mov eax,1
    jmp aegis_vm_map4k_v14_exit
aegis_vm_map4k_v14_bad:
    xor eax,eax
aegis_vm_map4k_v14_exit:
    pop r14
    pop r13
    pop r12
    ret

; RDI=virtual page, RSI=optional root. Clears existing 4KiB PTE.
aegis_vm_unmap4k_v14:
    push r12
    mov r12,rdi
    test r12,0xfff
    jnz aegis_vm_unmap4k_v14_bad
    mov rdi,r12
    call aegis_vm_walk_v14
    test edx,edx
    jnz aegis_vm_unmap4k_v14_bad
    mov qword [rax],0
    invlpg [r12]
    mov eax,1
    pop r12
    ret
aegis_vm_unmap4k_v14_bad:
    xor eax,eax
    pop r12
    ret

; RDI=virtual page, RSI=new flags, RDX=optional root.
aegis_vm_protect4k_v14:
    push r12
    push r13
    push r14
    mov r12,rdi
    mov r13,rsi
    mov r14,rdx
    test r12,0xfff
    jnz aegis_vm_protect4k_v14_bad
    mov rax,r13
    mov r10,0x8000000000000fff
    and rax,r10
    cmp rax,r13
    jne aegis_vm_protect4k_v14_bad
    test r13,1
    jz aegis_vm_protect4k_v14_bad

    mov rdi,r12
    mov rsi,r14
    call aegis_vm_walk_v14
    test edx,edx
    jnz aegis_vm_protect4k_v14_bad

    mov rdx,[rax]
    mov r10,0x000FFFFFFFFFF060
    and rdx,r10
    or rdx,r13
    mov [rax],rdx
    invlpg [r12]
    mov eax,1
    jmp aegis_vm_protect4k_v14_exit
aegis_vm_protect4k_v14_bad:
    xor eax,eax
aegis_vm_protect4k_v14_exit:
    pop r14
    pop r13
    pop r12
    ret

; RDI=virtual address, RSI=optional root.
; RAX=raw leaf entry, RDX=walk status.
aegis_vm_query_v14:
    call aegis_vm_walk_v14
    test edx,edx
    jnz aegis_vm_query_v14_exit
    mov rax,[rax]
aegis_vm_query_v14_exit:
    ret

; RDI=virtual address. EAX=1 if canonical and present.
aegis_vm_is_present_v14:
    xor esi,esi
    call aegis_vm_walk_v14
    test edx,edx
    jz aegis_vm_is_present_v14_yes
    cmp edx,3
    je aegis_vm_is_present_v14_yes
    cmp edx,4
    je aegis_vm_is_present_v14_yes
    xor eax,eax
    ret
aegis_vm_is_present_v14_yes:
    mov eax,1
    ret

; RDI=virtual address. Invalidates local TLB entry.
aegis_vm_invalidate_v14:
    call aegis_vm_canonical_v14
    test eax,eax
    jz aegis_vm_invalidate_v14_bad
    invlpg [rdi]
    mov eax,1
    ret
aegis_vm_invalidate_v14_bad:
    xor eax,eax
    ret

; Returns current CR3 physical root in RAX.
aegis_vm_get_root_v14:
    mov rax,cr3
    mov r10,0x000FFFFFFFFFF000
    and rax,r10
    ret

; RDI=virtual address. Returns page offset in RAX.
aegis_vm_page_offset_v14:
    mov rax,rdi
    and eax,0xfff
    ret

; RDI=virtual address. Returns 4KiB page base in RAX.
aegis_vm_page_base_v14:
    mov rax,rdi
    mov r10,0xfffffffffffff000
    and rax,r10
    ret

; RDI=physical address. EAX=1 if 4KiB aligned.
aegis_vm_phys_aligned_v14:
    test rdi,0xfff
    jnz aegis_vm_phys_aligned_v14_bad
    mov eax,1
    ret
aegis_vm_phys_aligned_v14_bad:
    xor eax,eax
    ret

; RDI=virtual address. EAX=1 if 4KiB aligned.
aegis_vm_virt_aligned_v14:
    test rdi,0xfff
    jnz aegis_vm_virt_aligned_v14_bad
    call aegis_vm_canonical_v14
    ret
aegis_vm_virt_aligned_v14_bad:
    xor eax,eax
    ret

; RDI=entry. EAX=1 if present.
aegis_vm_entry_present_v14:
    test rdi,1
    jz aegis_vm_entry_present_v14_bad
    mov eax,1
    ret
aegis_vm_entry_present_v14_bad:
    xor eax,eax
    ret

; RDI=entry. EAX=1 if huge-page bit is set.
aegis_vm_entry_huge_v14:
    test rdi,0x80
    jz aegis_vm_entry_huge_v14_bad
    mov eax,1
    ret
aegis_vm_entry_huge_v14_bad:
    xor eax,eax
    ret

; RDI=entry. Returns physical page base in RAX.
aegis_vm_entry_phys_v14:
    mov rax,rdi
    mov r10,0x000FFFFFFFFFF000
    and rax,r10
    ret

; RDI=entry. Returns low 12 flag bits in RAX.
aegis_vm_entry_flags_v14:
    mov rax,rdi
    and eax,0xfff
    ret

; RDI=entry. EAX=1 if NX bit is set.
aegis_vm_entry_nx_v14:
    mov rax,rdi
    shr rax,63
    mov eax,eax
    ret


; ============================================================
; AEGIS OS V15 - KERNEL HEAP ARENA
; Descriptor: 80 bytes
; +0 magic, +8 base, +16 capacity, +24 offset
; +32 allocation count, +40 highwater, +48 failures
; +56 last pointer, +64 generation, +72 state
; ============================================================

; RDI=value, RSI=alignment. RAX=aligned value or zero.
aegis_heap_align_up_v15:
    test rsi,rsi
    jz aegis_heap_align_up_v15_bad
    mov rax,rsi
    dec rax
    test rax,rsi
    jnz aegis_heap_align_up_v15_bad
    mov rax,rdi
    mov rdx,rsi
    dec rdx
    add rax,rdx
    jc aegis_heap_align_up_v15_bad
    neg rsi
    and rax,rsi
    ret
aegis_heap_align_up_v15_bad:
    xor eax,eax
    ret

; RDI=value. EAX=1 if power of two.
aegis_heap_is_power2_v15:
    test rdi,rdi
    jz aegis_heap_is_power2_v15_bad
    lea rax,[rdi-1]
    test rax,rdi
    jnz aegis_heap_is_power2_v15_bad
    mov eax,1
    ret
aegis_heap_is_power2_v15_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=base, RDX=capacity.
aegis_heap_init_v15:
    test rdi,rdi
    jz aegis_heap_init_v15_bad
    test rsi,rsi
    jz aegis_heap_init_v15_bad
    test rdx,rdx
    jz aegis_heap_init_v15_bad
    mov rax,rsi
    add rax,rdx
    jc aegis_heap_init_v15_bad
    push rdi
    push rsi
    push rdx
    mov rdi,rdi
    xor eax,eax
    mov ecx,10
    rep stosq
    pop rdx
    pop rsi
    pop rdi
    mov rax,0x4145474845415031
    mov [rdi],rax
    mov [rdi+8],rsi
    mov [rdi+16],rdx
    mov qword [rdi+64],1
    mov qword [rdi+72],1
    mov eax,1
    ret
aegis_heap_init_v15_bad:
    xor eax,eax
    ret

; RDI=descriptor. EAX=1 valid.
aegis_heap_validate_v15:
    test rdi,rdi
    jz aegis_heap_validate_v15_bad
    mov rax,0x4145474845415031
    cmp [rdi],rax
    jne aegis_heap_validate_v15_bad
    cmp qword [rdi+8],0
    je aegis_heap_validate_v15_bad
    cmp qword [rdi+16],0
    je aegis_heap_validate_v15_bad
    cmp qword [rdi+72],1
    jne aegis_heap_validate_v15_bad
    mov rax,[rdi+24]
    cmp rax,[rdi+16]
    ja aegis_heap_validate_v15_bad
    mov rax,[rdi+8]
    add rax,[rdi+16]
    jc aegis_heap_validate_v15_bad
    mov eax,1
    ret
aegis_heap_validate_v15_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=size, RDX=alignment. RAX=pointer or zero.
aegis_heap_alloc_v15:
    push rbx
    push r12
    push r13
    push r14
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    test r12,r12
    jz aegis_heap_alloc_v15_bad
    mov rdi,rbx
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_alloc_v15_bad
    mov rdi,r13
    call aegis_heap_is_power2_v15
    test eax,eax
    jz aegis_heap_alloc_v15_bad
    mov rax,[rbx+24]
    add rax,[rbx+8]
    jc aegis_heap_alloc_v15_bad
    mov rdi,rax
    mov rsi,r13
    call aegis_heap_align_up_v15
    test rax,rax
    jz aegis_heap_alloc_v15_bad
    sub rax,[rbx+8]
    jc aegis_heap_alloc_v15_bad
    mov r14,rax
    add rax,r12
    jc aegis_heap_alloc_v15_bad
    cmp rax,[rbx+16]
    ja aegis_heap_alloc_v15_bad
    mov [rbx+24],rax
    inc qword [rbx+32]
    cmp rax,[rbx+40]
    jbe aegis_heap_alloc_v15_highwater_done
    mov [rbx+40],rax
aegis_heap_alloc_v15_highwater_done:
    mov rax,[rbx+8]
    add rax,r14
    mov [rbx+56],rax
    jmp aegis_heap_alloc_v15_exit
aegis_heap_alloc_v15_bad:
    test rbx,rbx
    jz aegis_heap_alloc_v15_zero
    inc qword [rbx+48]
aegis_heap_alloc_v15_zero:
    xor eax,eax
aegis_heap_alloc_v15_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=count, RDX=item size, RCX=alignment.
; Allocates and zeroes count*item_size bytes.
aegis_heap_calloc_v15:
    push rbx
    push r12
    push r13
    push r14
    mov rbx,rdi
    mov rax,rsi
    mul rdx
    test rdx,rdx
    jnz aegis_heap_calloc_v15_bad
    test rax,rax
    jz aegis_heap_calloc_v15_bad
    mov r12,rax
    mov rdi,rbx
    mov rsi,r12
    mov rdx,rcx
    call aegis_heap_alloc_v15
    test rax,rax
    jz aegis_heap_calloc_v15_bad
    mov r14,rax
    mov rdi,rax
    mov rcx,r12
    xor eax,eax
    rep stosb
    mov rax,r14
    jmp aegis_heap_calloc_v15_exit
aegis_heap_calloc_v15_bad:
    xor eax,eax
aegis_heap_calloc_v15_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor. RAX=current allocation offset.
aegis_heap_mark_v15:
    push rbx
    mov rbx,rdi
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_mark_v15_bad
    mov rax,[rbx+24]
    pop rbx
    ret
aegis_heap_mark_v15_bad:
    xor eax,eax
    pop rbx
    ret

; RDI=descriptor, RSI=previous mark. Rewinds arena.
aegis_heap_rewind_v15:
    push rbx
    mov rbx,rdi
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_rewind_v15_bad
    cmp rsi,[rbx+24]
    ja aegis_heap_rewind_v15_bad
    mov [rbx+24],rsi
    mov qword [rbx+56],0
    mov eax,1
    pop rbx
    ret
aegis_heap_rewind_v15_bad:
    xor eax,eax
    pop rbx
    ret

; RDI=descriptor. Resets arena without clearing RAM.
aegis_heap_reset_v15:
    push rbx
    mov rbx,rdi
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_reset_v15_bad
    mov qword [rbx+24],0
    mov qword [rbx+32],0
    mov qword [rbx+40],0
    mov qword [rbx+48],0
    mov qword [rbx+56],0
    inc qword [rbx+64]
    mov eax,1
    pop rbx
    ret
aegis_heap_reset_v15_bad:
    xor eax,eax
    pop rbx
    ret

; RDI=descriptor, RSI=pointer, RDX=length. EAX=1 if in arena.
aegis_heap_contains_v15:
    push rbx
    mov rbx,rdi
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_contains_v15_bad
    test rdx,rdx
    jz aegis_heap_contains_v15_bad
    mov rax,rsi
    cmp rax,[rbx+8]
    jb aegis_heap_contains_v15_bad
    add rax,rdx
    jc aegis_heap_contains_v15_bad
    mov rcx,[rbx+8]
    add rcx,[rbx+24]
    jc aegis_heap_contains_v15_bad
    cmp rax,rcx
    ja aegis_heap_contains_v15_bad
    mov eax,1
    pop rbx
    ret
aegis_heap_contains_v15_bad:
    xor eax,eax
    pop rbx
    ret

; RDI=descriptor, RSI=pointer. RAX=offset or -1.
aegis_heap_ptr_offset_v15:
    push rbx
    mov rbx,rdi
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_ptr_offset_v15_bad
    mov rax,rsi
    sub rax,[rbx+8]
    jc aegis_heap_ptr_offset_v15_bad
    cmp rax,[rbx+24]
    jae aegis_heap_ptr_offset_v15_bad
    pop rbx
    ret
aegis_heap_ptr_offset_v15_bad:
    mov rax,-1
    pop rbx
    ret

; RDI=descriptor. Returns used bytes in RAX.
aegis_heap_used_v15:
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_used_v15_bad
    mov rax,[rdi+24]
    ret
aegis_heap_used_v15_bad:
    xor eax,eax
    ret

; RDI=descriptor. Returns remaining bytes in RAX.
aegis_heap_remaining_v15:
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_remaining_v15_bad
    mov rax,[rdi+16]
    sub rax,[rdi+24]
    ret
aegis_heap_remaining_v15_bad:
    xor eax,eax
    ret

; RDI=descriptor. Returns capacity in RAX.
aegis_heap_capacity_v15:
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_capacity_v15_bad
    mov rax,[rdi+16]
    ret
aegis_heap_capacity_v15_bad:
    xor eax,eax
    ret

; RDI=descriptor. Returns allocation count.
aegis_heap_alloc_count_v15:
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_alloc_count_v15_bad
    mov rax,[rdi+32]
    ret
aegis_heap_alloc_count_v15_bad:
    xor eax,eax
    ret

; RDI=descriptor. Returns high-water mark.
aegis_heap_highwater_v15:
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_highwater_v15_bad
    mov rax,[rdi+40]
    ret
aegis_heap_highwater_v15_bad:
    xor eax,eax
    ret

; RDI=descriptor. Returns failure count.
aegis_heap_failure_count_v15:
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_failure_count_v15_bad
    mov rax,[rdi+48]
    ret
aegis_heap_failure_count_v15_bad:
    xor eax,eax
    ret

; RDI=descriptor. Returns last allocated pointer.
aegis_heap_last_ptr_v15:
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_last_ptr_v15_bad
    mov rax,[rdi+56]
    ret
aegis_heap_last_ptr_v15_bad:
    xor eax,eax
    ret

; RDI=pointer, RSI=alignment. EAX=1 if aligned.
aegis_heap_is_aligned_v15:
    test rsi,rsi
    jz aegis_heap_is_aligned_v15_bad
    mov rax,rsi
    dec rax
    test rdi,rax
    jnz aegis_heap_is_aligned_v15_bad
    mov eax,1
    ret
aegis_heap_is_aligned_v15_bad:
    xor eax,eax
    ret

; RDI=descriptor. EAX=1 if initialized and active.
aegis_heap_is_ready_v15:
    call aegis_heap_validate_v15
    ret

; RDI=descriptor. Returns generation.
aegis_heap_generation_v15:
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_generation_v15_bad
    mov rax,[rdi+64]
    ret
aegis_heap_generation_v15_bad:
    xor eax,eax
    ret

; RDI=descriptor. Returns base address.
aegis_heap_base_v15:
    call aegis_heap_validate_v15
    test eax,eax
    jz aegis_heap_base_v15_bad
    mov rax,[rdi+8]
    ret
aegis_heap_base_v15_bad:
    xor eax,eax
    ret


; ============================================================
; AEGIS OS V16 - KERNEL SERVICE MANAGER
; Descriptor: 64 bytes
; +0 magic, +8 entries, +16 capacity, +24 active count
; +32 running count, +40 failures, +48 generation, +56 state
; Entry: 32 bytes
; +0 service ID, +8 state, +16 callback, +24 flags
; States: 0 empty, 1 registered, 2 running, 3 stopped, 4 failed
; ============================================================

; RDI=descriptor, RSI=entry table, RDX=capacity
aegis_service_init_v16:
    test rdi,rdi
    jz aegis_service_init_v16_bad
    test rsi,rsi
    jz aegis_service_init_v16_bad
    test rdx,rdx
    jz aegis_service_init_v16_bad
    cmp rdx,256
    ja aegis_service_init_v16_bad
    mov rax,rdx
    shl rax,5
    jc aegis_service_init_v16_bad
    push rdi
    push rsi
    push rdx
    mov rdi,rsi
    mov rcx,rax
    shr rcx,3
    xor eax,eax
    rep stosq
    pop rdx
    pop rsi
    pop rdi
    push rdi
    xor eax,eax
    mov ecx,8
    rep stosq
    pop rdi
    mov rax,0x4145475352563136
    mov [rdi],rax
    mov [rdi+8],rsi
    mov [rdi+16],rdx
    mov qword [rdi+48],1
    mov qword [rdi+56],1
    mov eax,1
    ret
aegis_service_init_v16_bad:
    xor eax,eax
    ret

; RDI=descriptor. EAX=1 valid.
aegis_service_validate_v16:
    test rdi,rdi
    jz aegis_service_validate_v16_bad
    mov rax,0x4145475352563136
    cmp [rdi],rax
    jne aegis_service_validate_v16_bad
    cmp qword [rdi+8],0
    je aegis_service_validate_v16_bad
    cmp qword [rdi+16],0
    je aegis_service_validate_v16_bad
    cmp qword [rdi+56],1
    jne aegis_service_validate_v16_bad
    mov rax,[rdi+24]
    cmp rax,[rdi+16]
    ja aegis_service_validate_v16_bad
    mov rax,[rdi+32]
    cmp rax,[rdi+24]
    ja aegis_service_validate_v16_bad
    mov eax,1
    ret
aegis_service_validate_v16_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=service ID.
; RAX=entry pointer or zero, RDX=slot index or -1.
aegis_service_find_v16:
    push rbx
    push r12
    push r13
    mov rbx,rdi
    mov r12,rsi
    call aegis_service_validate_v16
    test eax,eax
    jz aegis_service_find_v16_bad
    mov r13,[rbx+16]
    mov rdx,[rbx+8]
    xor ecx,ecx
aegis_service_find_v16_loop:
    cmp rcx,r13
    jae aegis_service_find_v16_bad
    cmp [rdx],r12
    je aegis_service_find_v16_found
    add rdx,32
    inc rcx
    jmp aegis_service_find_v16_loop
aegis_service_find_v16_found:
    mov rax,rdx
    mov rdx,rcx
    jmp aegis_service_find_v16_exit
aegis_service_find_v16_bad:
    xor eax,eax
    mov rdx,-1
aegis_service_find_v16_exit:
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=ID, RDX=callback, RCX=flags.
aegis_service_register_v16:
    push rbx
    push r12
    push r13
    push r14
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    test r12,r12
    jz aegis_service_register_v16_bad
    test r13,r13
    jz aegis_service_register_v16_bad
    call aegis_service_validate_v16
    test eax,eax
    jz aegis_service_register_v16_bad
    mov rdi,rbx
    mov rsi,r12
    call aegis_service_find_v16
    test rax,rax
    jnz aegis_service_register_v16_bad
    mov rdx,[rbx+8]
    mov rcx,[rbx+16]
    xor r8d,r8d
aegis_service_register_v16_scan:
    cmp r8,rcx
    jae aegis_service_register_v16_bad
    cmp qword [rdx],0
    je aegis_service_register_v16_slot
    add rdx,32
    inc r8
    jmp aegis_service_register_v16_scan
aegis_service_register_v16_slot:
    mov [rdx],r12
    mov qword [rdx+8],1
    mov [rdx+16],r13
    mov [rdx+24],r14
    inc qword [rbx+24]
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_service_register_v16_exit
aegis_service_register_v16_bad:
    xor eax,eax
aegis_service_register_v16_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=ID, RDX=context pointer.
; Callback ABI: RDI=context, RSI=entry pointer; EAX=0 failure, nonzero success.
aegis_service_start_v16:
    push rbx
    push r12
    push r13
    mov rbx,rdi
    mov r12,rdx
    mov rdi,rbx
    call aegis_service_validate_v16
    test eax,eax
    jz aegis_service_start_v16_bad
    mov rdi,rbx
    mov rsi,rsi
    call aegis_service_find_v16
    test rax,rax
    jz aegis_service_start_v16_bad
    mov r13,rax
    cmp qword [r13+8],2
    je aegis_service_start_v16_bad
    cmp qword [r13+8],4
    je aegis_service_start_v16_bad
    mov rax,[r13+16]
    test rax,rax
    jz aegis_service_start_v16_bad
    mov rdi,r12
    mov rsi,r13
    call rax
    test eax,eax
    jz aegis_service_start_v16_failed
    mov qword [r13+8],2
    inc qword [rbx+32]
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_service_start_v16_exit
aegis_service_start_v16_failed:
    mov qword [r13+8],4
    inc qword [rbx+40]
    inc qword [rbx+48]
    xor eax,eax
    jmp aegis_service_start_v16_exit
aegis_service_start_v16_bad:
    xor eax,eax
aegis_service_start_v16_exit:
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=service ID.
; Changes RUNNING to STOPPED. Does not invoke a driver shutdown callback.
aegis_service_stop_v16:
    push rbx
    push r12
    mov rbx,rdi
    mov r12,rsi
    call aegis_service_validate_v16
    test eax,eax
    jz aegis_service_stop_v16_bad
    mov rdi,rbx
    mov rsi,r12
    call aegis_service_find_v16
    test rax,rax
    jz aegis_service_stop_v16_bad
    cmp qword [rax+8],2
    jne aegis_service_stop_v16_bad
    mov qword [rax+8],3
    dec qword [rbx+32]
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_service_stop_v16_exit
aegis_service_stop_v16_bad:
    xor eax,eax
aegis_service_stop_v16_exit:
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=ID. Cannot remove a running service.
aegis_service_unregister_v16:
    push rbx
    push r12
    mov rbx,rdi
    mov r12,rsi
    call aegis_service_validate_v16
    test eax,eax
    jz aegis_service_unregister_v16_bad
    mov rdi,rbx
    mov rsi,r12
    call aegis_service_find_v16
    test rax,rax
    jz aegis_service_unregister_v16_bad
    cmp qword [rax+8],2
    je aegis_service_unregister_v16_bad
    mov qword [rax],0
    mov qword [rax+8],0
    mov qword [rax+16],0
    mov qword [rax+24],0
    dec qword [rbx+24]
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_service_unregister_v16_exit
aegis_service_unregister_v16_bad:
    xor eax,eax
aegis_service_unregister_v16_exit:
    pop r12
    pop rbx
    ret

; RDI=descriptor. RAX=active service count.
aegis_service_count_v16:
    call aegis_service_validate_v16
    test eax,eax
    jz aegis_service_count_v16_bad
    mov rax,[rdi+24]
    ret
aegis_service_count_v16_bad:
    xor eax,eax
    ret

; RDI=descriptor. RAX=capacity.
aegis_service_capacity_v16:
    call aegis_service_validate_v16
    test eax,eax
    jz aegis_service_capacity_v16_bad
    mov rax,[rdi+16]
    ret
aegis_service_capacity_v16_bad:
    xor eax,eax
    ret

; RDI=descriptor. RAX=running count.
aegis_service_running_v16:
    call aegis_service_validate_v16
    test eax,eax
    jz aegis_service_running_v16_bad
    mov rax,[rdi+32]
    ret
aegis_service_running_v16_bad:
    xor eax,eax
    ret

; RDI=descriptor. RAX=failed-start count.
aegis_service_failures_v16:
    call aegis_service_validate_v16
    test eax,eax
    jz aegis_service_failures_v16_bad
    mov rax,[rdi+40]
    ret
aegis_service_failures_v16_bad:
    xor eax,eax
    ret

; RDI=descriptor. RAX=generation.
aegis_service_generation_v16:
    call aegis_service_validate_v16
    test eax,eax
    jz aegis_service_generation_v16_bad
    mov rax,[rdi+48]
    ret
aegis_service_generation_v16_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=ID. RAX=ID or zero.
aegis_service_get_id_v16:
    call aegis_service_find_v16
    test rax,rax
    jz aegis_service_get_id_v16_bad
    mov rax,[rax]
    ret
aegis_service_get_id_v16_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=ID. RAX=state or -1.
aegis_service_get_state_v16:
    call aegis_service_find_v16
    test rax,rax
    jz aegis_service_get_state_v16_bad
    mov rax,[rax+8]
    ret
aegis_service_get_state_v16_bad:
    mov rax,-1
    ret

; RDI=descriptor, RSI=ID. RAX=callback or zero.
aegis_service_get_callback_v16:
    call aegis_service_find_v16
    test rax,rax
    jz aegis_service_get_callback_v16_bad
    mov rax,[rax+16]
    ret
aegis_service_get_callback_v16_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=ID. RAX=flags or zero.
aegis_service_get_flags_v16:
    call aegis_service_find_v16
    test rax,rax
    jz aegis_service_get_flags_v16_bad
    mov rax,[rax+24]
    ret
aegis_service_get_flags_v16_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=ID, RDX=new flags.
aegis_service_set_flags_v16:
    push rbx
    push r12
    mov rbx,rdi
    mov r12,rdx
    call aegis_service_find_v16
    test rax,rax
    jz aegis_service_set_flags_v16_bad
    mov [rax+24],r12
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_service_set_flags_v16_exit
aegis_service_set_flags_v16_bad:
    xor eax,eax
aegis_service_set_flags_v16_exit:
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=ID, RDX=bits to clear.
aegis_service_clear_flags_v16:
    push rbx
    push r12
    mov rbx,rdi
    mov r12,rdx
    call aegis_service_find_v16
    test rax,rax
    jz aegis_service_clear_flags_v16_bad
    mov rdx,r12
    not rdx
    and [rax+24],rdx
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_service_clear_flags_v16_exit
aegis_service_clear_flags_v16_bad:
    xor eax,eax
aegis_service_clear_flags_v16_exit:
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=ID. EAX=1 if running.
aegis_service_is_running_v16:
    call aegis_service_get_state_v16
    cmp rax,2
    jne aegis_service_is_running_v16_bad
    mov eax,1
    ret
aegis_service_is_running_v16_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=ID. EAX=1 if registered.
aegis_service_is_registered_v16:
    call aegis_service_find_v16
    test rax,rax
    jz aegis_service_is_registered_v16_bad
    mov eax,1
    ret
aegis_service_is_registered_v16_bad:
    xor eax,eax
    ret


; ============================================================
; AEGIS OS V17 - HARDWARE DRIVER MANAGER
; Descriptor: 64 bytes
; +0 magic, +8 entries, +16 capacity, +24 registered count
; +32 running count, +40 failures, +48 generation, +56 state
;
; Driver entry: 48 bytes
; +0 driver ID, +8 state, +16 init callback
; +24 shutdown callback, +32 device ID, +40 flags
;
; States: 0 empty, 1 registered, 2 running, 3 stopped, 4 failed
; Init/shutdown callback ABI: RDI=device ID, RSI=entry pointer.
; Callback returns EAX=nonzero success, zero failure.
; ============================================================

; RDI=descriptor, RSI=entry table, RDX=capacity
aegis_driver_init_v17:
    test rdi,rdi
    jz aegis_driver_init_v17_bad
    test rsi,rsi
    jz aegis_driver_init_v17_bad
    test rdx,rdx
    jz aegis_driver_init_v17_bad
    cmp rdx,128
    ja aegis_driver_init_v17_bad
    mov rax,rdx
    imul rax,48
    jo aegis_driver_init_v17_bad
    push rdi
    push rsi
    push rdx
    mov rdi,rsi
    mov rcx,rax
    shr rcx,3
    xor eax,eax
    rep stosq
    pop rdx
    pop rsi
    pop rdi
    push rdi
    xor eax,eax
    mov ecx,8
    rep stosq
    pop rdi
    mov rax,0x4145474452563137
    mov [rdi],rax
    mov [rdi+8],rsi
    mov [rdi+16],rdx
    mov qword [rdi+48],1
    mov qword [rdi+56],1
    mov eax,1
    ret
aegis_driver_init_v17_bad:
    xor eax,eax
    ret

; RDI=descriptor. EAX=1 valid.
aegis_driver_validate_v17:
    test rdi,rdi
    jz aegis_driver_validate_v17_bad
    mov rax,0x4145474452563137
    cmp [rdi],rax
    jne aegis_driver_validate_v17_bad
    cmp qword [rdi+8],0
    je aegis_driver_validate_v17_bad
    cmp qword [rdi+16],0
    je aegis_driver_validate_v17_bad
    cmp qword [rdi+56],1
    jne aegis_driver_validate_v17_bad
    mov rax,[rdi+24]
    cmp rax,[rdi+16]
    ja aegis_driver_validate_v17_bad
    mov rax,[rdi+32]
    cmp rax,[rdi+24]
    ja aegis_driver_validate_v17_bad
    mov eax,1
    ret
aegis_driver_validate_v17_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=driver ID.
; RAX=entry pointer or zero, RDX=index or -1.
aegis_driver_find_v17:
    push rbx
    push r12
    push r13
    mov rbx,rdi
    mov r12,rsi
    call aegis_driver_validate_v17
    test eax,eax
    jz aegis_driver_find_v17_bad
    mov r13,[rbx+16]
    mov rdx,[rbx+8]
    xor ecx,ecx
aegis_driver_find_v17_loop:
    cmp rcx,r13
    jae aegis_driver_find_v17_bad
    cmp [rdx],r12
    je aegis_driver_find_v17_found
    add rdx,48
    inc rcx
    jmp aegis_driver_find_v17_loop
aegis_driver_find_v17_found:
    mov rax,rdx
    mov rdx,rcx
    jmp aegis_driver_find_v17_exit
aegis_driver_find_v17_bad:
    xor eax,eax
    mov rdx,-1
aegis_driver_find_v17_exit:
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=ID, RDX=init callback,
; RCX=shutdown callback, R8=flags.
aegis_driver_register_v17:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    mov r15,r8
    test r12,r12
    jz aegis_driver_register_v17_bad
    test r13,r13
    jz aegis_driver_register_v17_bad
    mov rdi,rbx
    call aegis_driver_validate_v17
    test eax,eax
    jz aegis_driver_register_v17_bad
    mov rdi,rbx
    mov rsi,r12
    call aegis_driver_find_v17
    test rax,rax
    jnz aegis_driver_register_v17_bad
    mov rdx,[rbx+8]
    mov rcx,[rbx+16]
    xor r8d,r8d
aegis_driver_register_v17_scan:
    cmp r8,rcx
    jae aegis_driver_register_v17_bad
    cmp qword [rdx],0
    je aegis_driver_register_v17_slot
    add rdx,48
    inc r8
    jmp aegis_driver_register_v17_scan
aegis_driver_register_v17_slot:
    mov [rdx],r12
    mov qword [rdx+8],1
    mov [rdx+16],r13
    mov [rdx+24],r14
    mov qword [rdx+32],0
    mov [rdx+40],r15
    inc qword [rbx+24]
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_driver_register_v17_exit
aegis_driver_register_v17_bad:
    xor eax,eax
aegis_driver_register_v17_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=driver ID, RDX=device ID.
aegis_driver_bind_v17:
    push rbx
    push r12
    push r13
    push r14
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    test r13,r13
    jz aegis_driver_bind_v17_bad
    mov rdi,rbx
    call aegis_driver_validate_v17
    test eax,eax
    jz aegis_driver_bind_v17_bad
    mov rdi,rbx
    mov rsi,r12
    call aegis_driver_find_v17
    test rax,rax
    jz aegis_driver_bind_v17_bad
    mov r14,rax
    cmp qword [r14+32],0
    jne aegis_driver_bind_v17_bad
    mov rdx,[rbx+8]
    mov rcx,[rbx+16]
    xor r8d,r8d
aegis_driver_bind_v17_scan:
    cmp r8,rcx
    jae aegis_driver_bind_v17_store
    cmp [rdx],r12
    je aegis_driver_bind_v17_next
    cmp [rdx+32],r13
    je aegis_driver_bind_v17_bad
aegis_driver_bind_v17_next:
    add rdx,48
    inc r8
    jmp aegis_driver_bind_v17_scan
aegis_driver_bind_v17_store:
    mov [r14+32],r13
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_driver_bind_v17_exit
aegis_driver_bind_v17_bad:
    xor eax,eax
aegis_driver_bind_v17_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=driver ID.
; Calls init callback after device binding.
aegis_driver_start_v17:
    push rbx
    push r12
    push r13
    push r14
    mov rbx,rdi
    mov r12,rsi
    mov rdi,rbx
    call aegis_driver_validate_v17
    test eax,eax
    jz aegis_driver_start_v17_bad
    mov rdi,rbx
    mov rsi,r12
    call aegis_driver_find_v17
    test rax,rax
    jz aegis_driver_start_v17_bad
    mov r13,rax
    cmp qword [r13+8],1
    je aegis_driver_start_v17_ready
    cmp qword [r13+8],3
    jne aegis_driver_start_v17_bad
aegis_driver_start_v17_ready:
    mov rdi,[r13+32]
    test rdi,rdi
    jz aegis_driver_start_v17_bad
    mov r14,[r13+16]
    test r14,r14
    jz aegis_driver_start_v17_bad
    mov rsi,r13
    call r14
    test eax,eax
    jz aegis_driver_start_v17_failed
    mov qword [r13+8],2
    inc qword [rbx+32]
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_driver_start_v17_exit
aegis_driver_start_v17_failed:
    mov qword [r13+8],4
    inc qword [rbx+40]
    inc qword [rbx+48]
    xor eax,eax
    jmp aegis_driver_start_v17_exit
aegis_driver_start_v17_bad:
    xor eax,eax
aegis_driver_start_v17_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=driver ID.
; Calls shutdown callback if present.
aegis_driver_stop_v17:
    push rbx
    push r12
    push r13
    push r14
    mov rbx,rdi
    mov r12,rsi
    mov rdi,rbx
    call aegis_driver_validate_v17
    test eax,eax
    jz aegis_driver_stop_v17_bad
    mov rdi,rbx
    mov rsi,r12
    call aegis_driver_find_v17
    test rax,rax
    jz aegis_driver_stop_v17_bad
    mov r13,rax
    cmp qword [r13+8],2
    jne aegis_driver_stop_v17_bad
    mov r14,[r13+24]
    test r14,r14
    jz aegis_driver_stop_v17_commit
    mov rdi,[r13+32]
    mov rsi,r13
    call r14
    test eax,eax
    jz aegis_driver_stop_v17_bad
aegis_driver_stop_v17_commit:
    mov qword [r13+8],3
    dec qword [rbx+32]
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_driver_stop_v17_exit
aegis_driver_stop_v17_bad:
    xor eax,eax
aegis_driver_stop_v17_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=driver ID.
; Running drivers cannot be unregistered.
aegis_driver_unregister_v17:
    push rbx
    push r12
    mov rbx,rdi
    mov r12,rsi
    mov rdi,rbx
    call aegis_driver_validate_v17
    test eax,eax
    jz aegis_driver_unregister_v17_bad
    mov rdi,rbx
    mov rsi,r12
    call aegis_driver_find_v17
    test rax,rax
    jz aegis_driver_unregister_v17_bad
    cmp qword [rax+8],2
    je aegis_driver_unregister_v17_bad
    mov qword [rax],0
    mov qword [rax+8],0
    mov qword [rax+16],0
    mov qword [rax+24],0
    mov qword [rax+32],0
    mov qword [rax+40],0
    dec qword [rbx+24]
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_driver_unregister_v17_exit
aegis_driver_unregister_v17_bad:
    xor eax,eax
aegis_driver_unregister_v17_exit:
    pop r12
    pop rbx
    ret

; RDI=descriptor. RAX=registered count.
aegis_driver_count_v17:
    call aegis_driver_validate_v17
    test eax,eax
    jz aegis_driver_count_v17_bad
    mov rax,[rdi+24]
    ret
aegis_driver_count_v17_bad:
    xor eax,eax
    ret

; RDI=descriptor. RAX=capacity.
aegis_driver_capacity_v17:
    call aegis_driver_validate_v17
    test eax,eax
    jz aegis_driver_capacity_v17_bad
    mov rax,[rdi+16]
    ret
aegis_driver_capacity_v17_bad:
    xor eax,eax
    ret

; RDI=descriptor. RAX=running count.
aegis_driver_running_v17:
    call aegis_driver_validate_v17
    test eax,eax
    jz aegis_driver_running_v17_bad
    mov rax,[rdi+32]
    ret
aegis_driver_running_v17_bad:
    xor eax,eax
    ret

; RDI=descriptor. RAX=failed initialization count.
aegis_driver_failures_v17:
    call aegis_driver_validate_v17
    test eax,eax
    jz aegis_driver_failures_v17_bad
    mov rax,[rdi+40]
    ret
aegis_driver_failures_v17_bad:
    xor eax,eax
    ret

; RDI=descriptor. RAX=generation.
aegis_driver_generation_v17:
    call aegis_driver_validate_v17
    test eax,eax
    jz aegis_driver_generation_v17_bad
    mov rax,[rdi+48]
    ret
aegis_driver_generation_v17_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=driver ID. RAX=device ID.
aegis_driver_get_device_v17:
    call aegis_driver_find_v17
    test rax,rax
    jz aegis_driver_get_device_v17_bad
    mov rax,[rax+32]
    ret
aegis_driver_get_device_v17_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=driver ID. RAX=state or -1.
aegis_driver_get_state_v17:
    call aegis_driver_find_v17
    test rax,rax
    jz aegis_driver_get_state_v17_bad
    mov rax,[rax+8]
    ret
aegis_driver_get_state_v17_bad:
    mov rax,-1
    ret

; RDI=descriptor, RSI=driver ID. RAX=init callback.
aegis_driver_get_init_v17:
    call aegis_driver_find_v17
    test rax,rax
    jz aegis_driver_get_init_v17_bad
    mov rax,[rax+16]
    ret
aegis_driver_get_init_v17_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=driver ID. RAX=shutdown callback.
aegis_driver_get_shutdown_v17:
    call aegis_driver_find_v17
    test rax,rax
    jz aegis_driver_get_shutdown_v17_bad
    mov rax,[rax+24]
    ret
aegis_driver_get_shutdown_v17_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=driver ID. RAX=flags.
aegis_driver_get_flags_v17:
    call aegis_driver_find_v17
    test rax,rax
    jz aegis_driver_get_flags_v17_bad
    mov rax,[rax+40]
    ret
aegis_driver_get_flags_v17_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=driver ID, RDX=new flags.
aegis_driver_set_flags_v17:
    push rbx
    push r12
    push r13
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov rdi,rbx
    call aegis_driver_find_v17
    test rax,rax
    jz aegis_driver_set_flags_v17_bad
    mov [rax+40],r13
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_driver_set_flags_v17_exit
aegis_driver_set_flags_v17_bad:
    xor eax,eax
aegis_driver_set_flags_v17_exit:
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=driver ID. EAX=1 if running.
aegis_driver_is_running_v17:
    call aegis_driver_get_state_v17
    cmp rax,2
    jne aegis_driver_is_running_v17_bad
    mov eax,1
    ret
aegis_driver_is_running_v17_bad:
    xor eax,eax
    ret


; ============================================================
; AEGIS OS V18 - BLOCK DEVICE MANAGER
;
; Descriptor: 64 bytes
; +0 magic, +8 entries, +16 capacity, +24 registered
; +32 online, +40 IO failures, +48 generation, +56 state
;
; Entry: 64 bytes
; +0 device ID, +8 state, +16 sector count, +24 sector size
; +32 read callback, +40 write callback, +48 flags
; +56 flush callback
;
; State: 0 empty, 1 registered, 2 online, 3 offline, 4 failed
;
; Read/write callback:
; RDI=device ID, RSI=LBA, RDX=count, RCX=buffer, R8=entry
; EAX=1 success, 0 failure.
;
; Flush callback:
; RDI=device ID, RSI=entry
; EAX=1 success, 0 failure.
; ============================================================

; RDI=descriptor, RSI=entry table, RDX=capacity
aegis_block_init_v18:
    test rdi,rdi
    jz aegis_block_init_v18_bad
    test rsi,rsi
    jz aegis_block_init_v18_bad
    test rdx,rdx
    jz aegis_block_init_v18_bad
    cmp rdx,128
    ja aegis_block_init_v18_bad
    mov rax,rdx
    shl rax,6
    push rdi
    push rsi
    push rdx
    mov rdi,rsi
    mov rcx,rax
    shr rcx,3
    xor eax,eax
    rep stosq
    pop rdx
    pop rsi
    pop rdi
    push rdi
    xor eax,eax
    mov ecx,8
    rep stosq
    pop rdi
    mov rax,0x414547424C4B3138
    mov [rdi],rax
    mov [rdi+8],rsi
    mov [rdi+16],rdx
    mov qword [rdi+48],1
    mov qword [rdi+56],1
    mov eax,1
    ret
aegis_block_init_v18_bad:
    xor eax,eax
    ret

; RDI=descriptor. EAX=1 valid.
aegis_block_validate_v18:
    test rdi,rdi
    jz aegis_block_validate_v18_bad
    mov rax,0x414547424C4B3138
    cmp [rdi],rax
    jne aegis_block_validate_v18_bad
    cmp qword [rdi+8],0
    je aegis_block_validate_v18_bad
    cmp qword [rdi+16],0
    je aegis_block_validate_v18_bad
    cmp qword [rdi+56],1
    jne aegis_block_validate_v18_bad
    mov rax,[rdi+24]
    cmp rax,[rdi+16]
    ja aegis_block_validate_v18_bad
    mov rax,[rdi+32]
    cmp rax,[rdi+24]
    ja aegis_block_validate_v18_bad
    mov eax,1
    ret
aegis_block_validate_v18_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=device ID.
; RAX=entry pointer or zero, RDX=index or -1.
aegis_block_find_v18:
    push rbx
    push r12
    push r13
    mov rbx,rdi
    mov r12,rsi
    call aegis_block_validate_v18
    test eax,eax
    jz aegis_block_find_v18_bad
    mov r13,[rbx+16]
    mov rdx,[rbx+8]
    xor ecx,ecx
aegis_block_find_v18_loop:
    cmp rcx,r13
    jae aegis_block_find_v18_bad
    cmp [rdx],r12
    je aegis_block_find_v18_found
    add rdx,64
    inc rcx
    jmp aegis_block_find_v18_loop
aegis_block_find_v18_found:
    mov rax,rdx
    mov rdx,rcx
    jmp aegis_block_find_v18_exit
aegis_block_find_v18_bad:
    xor eax,eax
    mov rdx,-1
aegis_block_find_v18_exit:
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=ID, RDX=sectors, RCX=sector size,
; R8=read callback, R9=write callback.
aegis_block_register_v18:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    mov r15,r8
    test r12,r12
    jz aegis_block_register_v18_bad
    test r13,r13
    jz aegis_block_register_v18_bad
    cmp r14,512
    je aegis_block_register_v18_size_ok
    cmp r14,1024
    je aegis_block_register_v18_size_ok
    cmp r14,2048
    je aegis_block_register_v18_size_ok
    cmp r14,4096
    jne aegis_block_register_v18_bad
aegis_block_register_v18_size_ok:
    test r15,r15
    jz aegis_block_register_v18_bad
    mov rdi,rbx
    call aegis_block_validate_v18
    test eax,eax
    jz aegis_block_register_v18_bad
    mov rdi,rbx
    mov rsi,r12
    call aegis_block_find_v18
    test rax,rax
    jnz aegis_block_register_v18_bad
    mov rdx,[rbx+8]
    mov rcx,[rbx+16]
    xor r8d,r8d
aegis_block_register_v18_scan:
    cmp r8,rcx
    jae aegis_block_register_v18_bad
    cmp qword [rdx],0
    je aegis_block_register_v18_slot
    add rdx,64
    inc r8
    jmp aegis_block_register_v18_scan
aegis_block_register_v18_slot:
    mov [rdx],r12
    mov qword [rdx+8],1
    mov [rdx+16],r13
    mov [rdx+24],r14
    mov [rdx+32],r15
    mov [rdx+40],r9
    mov qword [rdx+48],0
    mov qword [rdx+56],0
    inc qword [rbx+24]
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_block_register_v18_exit
aegis_block_register_v18_bad:
    xor eax,eax
aegis_block_register_v18_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=device ID, RDX=flush callback.
aegis_block_set_flush_v18:
    push rbx
    push r12
    push r13
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov rdi,rbx
    call aegis_block_find_v18
    test rax,rax
    jz aegis_block_set_flush_v18_bad
    mov [rax+56],r13
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_block_set_flush_v18_exit
aegis_block_set_flush_v18_bad:
    xor eax,eax
aegis_block_set_flush_v18_exit:
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=device ID.
aegis_block_online_v18:
    push rbx
    push r12
    mov rbx,rdi
    mov r12,rsi
    mov rdi,rbx
    call aegis_block_find_v18
    test rax,rax
    jz aegis_block_online_v18_bad
    cmp qword [rax+8],1
    je aegis_block_online_v18_commit
    cmp qword [rax+8],3
    jne aegis_block_online_v18_bad
aegis_block_online_v18_commit:
    mov qword [rax+8],2
    inc qword [rbx+32]
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_block_online_v18_exit
aegis_block_online_v18_bad:
    xor eax,eax
aegis_block_online_v18_exit:
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=device ID.
aegis_block_offline_v18:
    push rbx
    push r12
    mov rbx,rdi
    mov r12,rsi
    mov rdi,rbx
    call aegis_block_find_v18
    test rax,rax
    jz aegis_block_offline_v18_bad
    cmp qword [rax+8],2
    jne aegis_block_offline_v18_bad
    mov qword [rax+8],3
    dec qword [rbx+32]
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_block_offline_v18_exit
aegis_block_offline_v18_bad:
    xor eax,eax
aegis_block_offline_v18_exit:
    pop r12
    pop rbx
    ret

; RDI=entry, RSI=LBA, RDX=sector count.
; EAX=1 when the entire range is valid.
aegis_block_bounds_v18:
    test rdi,rdi
    jz aegis_block_bounds_v18_bad
    test rdx,rdx
    jz aegis_block_bounds_v18_bad
    mov rax,rsi
    add rax,rdx
    jc aegis_block_bounds_v18_bad
    cmp rax,[rdi+16]
    ja aegis_block_bounds_v18_bad
    mov eax,1
    ret
aegis_block_bounds_v18_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=ID, RDX=LBA, RCX=count, R8=buffer.
aegis_block_read_v18:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    mov r15,r8
    mov rdi,rbx
    call aegis_block_find_v18
    test rax,rax
    jz aegis_block_read_v18_bad
    mov rbx,rax
    cmp qword [rbx+8],2
    jne aegis_block_read_v18_bad
    mov rdi,rbx
    mov rsi,r13
    mov rdx,r14
    call aegis_block_bounds_v18
    test eax,eax
    jz aegis_block_read_v18_bad
    test r15,r15
    jz aegis_block_read_v18_bad
    mov rax,[rbx+32]
    test rax,rax
    jz aegis_block_read_v18_bad
    mov rdi,[rbx]
    mov rsi,r13
    mov rdx,r14
    mov rcx,r15
    mov r8,rbx
    call rax
    test eax,eax
    jz aegis_block_read_v18_failed
    mov eax,1
    jmp aegis_block_read_v18_exit
aegis_block_read_v18_failed:
    inc qword [rbx+40]
    xor eax,eax
    jmp aegis_block_read_v18_exit
aegis_block_read_v18_bad:
    xor eax,eax
aegis_block_read_v18_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=ID, RDX=LBA, RCX=count, R8=buffer.
aegis_block_write_v18:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    mov r15,r8
    mov rdi,rbx
    call aegis_block_find_v18
    test rax,rax
    jz aegis_block_write_v18_bad
    mov rbx,rax
    cmp qword [rbx+8],2
    jne aegis_block_write_v18_bad
    mov rdi,rbx
    mov rsi,r13
    mov rdx,r14
    call aegis_block_bounds_v18
    test eax,eax
    jz aegis_block_write_v18_bad
    test r15,r15
    jz aegis_block_write_v18_bad
    mov rax,[rbx+40]
    test rax,rax
    jz aegis_block_write_v18_bad
    mov rdi,[rbx]
    mov rsi,r13
    mov rdx,r14
    mov rcx,r15
    mov r8,rbx
    call rax
    test eax,eax
    jz aegis_block_write_v18_failed
    mov eax,1
    jmp aegis_block_write_v18_exit
aegis_block_write_v18_failed:
    inc qword [rbx+40]
    xor eax,eax
    jmp aegis_block_write_v18_exit
aegis_block_write_v18_bad:
    xor eax,eax
aegis_block_write_v18_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=device ID.
aegis_block_flush_v18:
    push rbx
    push r12
    mov rbx,rdi
    mov r12,rsi
    mov rdi,rbx
    call aegis_block_find_v18
    test rax,rax
    jz aegis_block_flush_v18_bad
    mov rbx,rax
    cmp qword [rbx+8],2
    jne aegis_block_flush_v18_bad
    mov rax,[rbx+56]
    test rax,rax
    jz aegis_block_flush_v18_bad
    mov rdi,[rbx]
    mov rsi,rbx
    call rax
    test eax,eax
    jz aegis_block_flush_v18_failed
    mov eax,1
    jmp aegis_block_flush_v18_exit
aegis_block_flush_v18_failed:
    inc qword [rbx+40]
    xor eax,eax
    jmp aegis_block_flush_v18_exit
aegis_block_flush_v18_bad:
    xor eax,eax
aegis_block_flush_v18_exit:
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=device ID.
aegis_block_unregister_v18:
    push rbx
    push r12
    mov rbx,rdi
    mov r12,rsi
    mov rdi,rbx
    call aegis_block_find_v18
    test rax,rax
    jz aegis_block_unregister_v18_bad
    cmp qword [rax+8],2
    je aegis_block_unregister_v18_bad
    mov qword [rax],0
    mov qword [rax+8],0
    mov qword [rax+16],0
    mov qword [rax+24],0
    mov qword [rax+32],0
    mov qword [rax+40],0
    mov qword [rax+48],0
    mov qword [rax+56],0
    dec qword [rbx+24]
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_block_unregister_v18_exit
aegis_block_unregister_v18_bad:
    xor eax,eax
aegis_block_unregister_v18_exit:
    pop r12
    pop rbx
    ret

; RDI=descriptor. RAX=registered count.
aegis_block_count_v18:
    call aegis_block_validate_v18
    test eax,eax
    jz aegis_block_count_v18_bad
    mov rax,[rdi+24]
    ret
aegis_block_count_v18_bad:
    xor eax,eax
    ret

; RDI=descriptor. RAX=capacity.
aegis_block_capacity_v18:
    call aegis_block_validate_v18
    test eax,eax
    jz aegis_block_capacity_v18_bad
    mov rax,[rdi+16]
    ret
aegis_block_capacity_v18_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=device ID. RAX=sector count.
aegis_block_sector_count_v18:
    call aegis_block_find_v18
    test rax,rax
    jz aegis_block_sector_count_v18_bad
    mov rax,[rax+16]
    ret
aegis_block_sector_count_v18_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=device ID. RAX=sector size.
aegis_block_sector_size_v18:
    call aegis_block_find_v18
    test rax,rax
    jz aegis_block_sector_size_v18_bad
    mov rax,[rax+24]
    ret
aegis_block_sector_size_v18_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=device ID. RAX=state or -1.
aegis_block_state_v18:
    call aegis_block_find_v18
    test rax,rax
    jz aegis_block_state_v18_bad
    mov rax,[rax+8]
    ret
aegis_block_state_v18_bad:
    mov rax,-1
    ret

; RDI=descriptor, RSI=device ID. RAX=flags.
aegis_block_get_flags_v18:
    call aegis_block_find_v18
    test rax,rax
    jz aegis_block_get_flags_v18_bad
    mov rax,[rax+48]
    ret
aegis_block_get_flags_v18_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=device ID, RDX=new flags.
aegis_block_set_flags_v18:
    push rbx
    push r12
    push r13
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov rdi,rbx
    call aegis_block_find_v18
    test rax,rax
    jz aegis_block_set_flags_v18_bad
    mov [rax+48],r13
    inc qword [rbx+48]
    mov eax,1
    jmp aegis_block_set_flags_v18_exit
aegis_block_set_flags_v18_bad:
    xor eax,eax
aegis_block_set_flags_v18_exit:
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor. RAX=generation.
aegis_block_generation_v18:
    call aegis_block_validate_v18
    test eax,eax
    jz aegis_block_generation_v18_bad
    mov rax,[rdi+48]
    ret
aegis_block_generation_v18_bad:
    xor eax,eax
    ret


; ============================================================
; AEGIS OS V19 - VIRTUAL FILE SYSTEM CORE
;
; Descriptor: 80 bytes
; +0 magic, +8 nodes, +16 capacity, +24 active count
; +32 root ID, +40 generation, +48 errors, +56 state
; +64 high-water slot count, +72 reserved
;
; Node: 80 bytes
; +0 ID, +8 parent ID, +16 type, +24 flags
; +32 name pointer, +40 data pointer, +48 file size
; +56 data capacity, +64 mounted device ID, +72 reserved
;
; Types: 1 directory, 2 file, 3 mount point
; IDs must be nonzero and unique.
; Caller supplies valid pointers and writable memory.
; ============================================================

; RDI=descriptor, RSI=node table, RDX=capacity (1..128)
aegis_vfs_init_v19:
    test rdi,rdi
    jz aegis_vfs_init_v19_bad
    test rsi,rsi
    jz aegis_vfs_init_v19_bad
    test rdx,rdx
    jz aegis_vfs_init_v19_bad
    cmp rdx,128
    ja aegis_vfs_init_v19_bad
    mov rax,rdx
    imul rax,80
    jo aegis_vfs_init_v19_bad
    push rdi
    push rsi
    push rdx
    mov rdi,rsi
    mov rcx,rax
    shr rcx,3
    xor eax,eax
    rep stosq
    pop rdx
    pop rsi
    pop rdi
    push rdi
    xor eax,eax
    mov ecx,10
    rep stosq
    pop rdi
    mov rax,0x4145475646533139
    mov [rdi],rax
    mov [rdi+8],rsi
    mov [rdi+16],rdx
    mov qword [rdi+24],1
    mov qword [rdi+32],1
    mov qword [rdi+40],1
    mov qword [rdi+56],1
    mov qword [rdi+64],1
    mov qword [rsi],1
    mov qword [rsi+8],0
    mov qword [rsi+16],1
    mov eax,1
    ret
aegis_vfs_init_v19_bad:
    xor eax,eax
    ret

; RDI=descriptor. EAX=1 valid.
aegis_vfs_validate_v19:
    test rdi,rdi
    jz aegis_vfs_validate_v19_bad
    mov rax,0x4145475646533139
    cmp [rdi],rax
    jne aegis_vfs_validate_v19_bad
    cmp qword [rdi+8],0
    je aegis_vfs_validate_v19_bad
    cmp qword [rdi+16],0
    je aegis_vfs_validate_v19_bad
    cmp qword [rdi+32],0
    je aegis_vfs_validate_v19_bad
    cmp qword [rdi+56],1
    jne aegis_vfs_validate_v19_bad
    mov rax,[rdi+24]
    cmp rax,[rdi+16]
    ja aegis_vfs_validate_v19_bad
    mov rax,[rdi+64]
    cmp rax,[rdi+16]
    ja aegis_vfs_validate_v19_bad
    mov eax,1
    ret
aegis_vfs_validate_v19_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=node ID. RAX=node pointer or zero.
aegis_vfs_find_id_v19:
    push rbx
    push r12
    mov rbx,rdi
    mov r12,rsi
    call aegis_vfs_validate_v19
    test eax,eax
    jz aegis_vfs_find_id_v19_bad
    mov rdx,[rbx+8]
    mov rcx,[rbx+64]
    xor r8d,r8d
aegis_vfs_find_id_v19_loop:
    cmp r8,rcx
    jae aegis_vfs_find_id_v19_bad
    cmp [rdx],r12
    je aegis_vfs_find_id_v19_found
    add rdx,80
    inc r8
    jmp aegis_vfs_find_id_v19_loop
aegis_vfs_find_id_v19_found:
    mov rax,rdx
    jmp aegis_vfs_find_id_v19_exit
aegis_vfs_find_id_v19_bad:
    xor eax,eax
aegis_vfs_find_id_v19_exit:
    pop r12
    pop rbx
    ret

; RDI=null-terminated name, RSI=path segment, RDX=segment length.
; EAX=1 exact match.
aegis_vfs_segment_equal_v19:
    test rdi,rdi
    jz aegis_vfs_segment_equal_v19_bad
    test rsi,rsi
    jz aegis_vfs_segment_equal_v19_bad
    xor ecx,ecx
aegis_vfs_segment_equal_v19_loop:
    cmp rcx,rdx
    jae aegis_vfs_segment_equal_v19_end
    mov al,[rdi+rcx]
    cmp al,[rsi+rcx]
    jne aegis_vfs_segment_equal_v19_bad
    inc rcx
    jmp aegis_vfs_segment_equal_v19_loop
aegis_vfs_segment_equal_v19_end:
    cmp byte [rdi+rcx],0
    jne aegis_vfs_segment_equal_v19_bad
    mov eax,1
    ret
aegis_vfs_segment_equal_v19_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=parent ID, RDX=segment pointer, RCX=length.
; RAX=child node pointer or zero.
aegis_vfs_find_child_segment_v19:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    call aegis_vfs_validate_v19
    test eax,eax
    jz aegis_vfs_find_child_segment_v19_bad
    xor r15d,r15d
aegis_vfs_find_child_segment_v19_loop:
    cmp r15,[rbx+64]
    jae aegis_vfs_find_child_segment_v19_bad
    mov rax,r15
    imul rax,80
    add rax,[rbx+8]
    cmp qword [rax],0
    je aegis_vfs_find_child_segment_v19_next
    cmp [rax+8],r12
    jne aegis_vfs_find_child_segment_v19_next
    mov rdi,[rax+32]
    mov rsi,r13
    mov rdx,r14
    call aegis_vfs_segment_equal_v19
    test eax,eax
    jnz aegis_vfs_find_child_segment_v19_found
aegis_vfs_find_child_segment_v19_next:
    inc r15
    jmp aegis_vfs_find_child_segment_v19_loop
aegis_vfs_find_child_segment_v19_found:
    mov rax,r15
    imul rax,80
    add rax,[rbx+8]
    jmp aegis_vfs_find_child_segment_v19_exit
aegis_vfs_find_child_segment_v19_bad:
    xor eax,eax
aegis_vfs_find_child_segment_v19_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
aegis_vfs_register_v19:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push r9
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    mov r15,r8
    test r13,r13
    jz aegis_vfs_register_v19_bad
    test r15,r15
    jz aegis_vfs_register_v19_bad
    cmp r14,1
    jb aegis_vfs_register_v19_bad
    cmp r14,3
    ja aegis_vfs_register_v19_bad
    mov rdi,rbx
    call aegis_vfs_validate_v19
    test eax,eax
    jz aegis_vfs_register_v19_bad
    mov rdi,rbx
    mov rsi,r13
    call aegis_vfs_find_id_v19
    test rax,rax
    jnz aegis_vfs_register_v19_bad
    mov rdi,rbx
    mov rsi,r12
    call aegis_vfs_find_id_v19
    test rax,rax
    jz aegis_vfs_register_v19_bad
    cmp qword [rax+16],1
    je aegis_vfs_register_v19_parent_ok
    cmp qword [rax+16],3
    jne aegis_vfs_register_v19_bad
aegis_vfs_register_v19_parent_ok:
    mov rdx,[rbx+8]
    mov rcx,[rbx+16]
    xor r8d,r8d
aegis_vfs_register_v19_scan:
    cmp r8,rcx
    jae aegis_vfs_register_v19_bad
    cmp qword [rdx],0
    je aegis_vfs_register_v19_slot
    add rdx,80
    inc r8
    jmp aegis_vfs_register_v19_scan
aegis_vfs_register_v19_slot:
    mov [rdx],r13
    mov [rdx+8],r12
    mov [rdx+16],r14
    mov rax,[rsp]
    mov [rdx+24],rax
    mov [rdx+32],r15
    mov qword [rdx+40],0
    mov qword [rdx+48],0
    mov qword [rdx+56],0
    mov qword [rdx+64],0
    mov qword [rdx+72],0
    inc qword [rbx+24]
    mov rax,r8
    inc rax
    cmp rax,[rbx+64]
    jbe aegis_vfs_register_v19_generation
    mov [rbx+64],rax
aegis_vfs_register_v19_generation:
    inc qword [rbx+40]
    mov eax,1
    jmp aegis_vfs_register_v19_exit
aegis_vfs_register_v19_bad:
    xor eax,eax
aegis_vfs_register_v19_exit:
    add rsp,8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=parent ID, RDX=new ID, RCX=name pointer.
aegis_vfs_mkdir_v19:
    mov r8,rcx
    mov rcx,1
    xor r9d,r9d
    jmp aegis_vfs_register_v19

; RDI=descriptor, RSI=parent ID, RDX=new ID, RCX=name pointer.
aegis_vfs_create_file_v19:
    mov r8,rcx
    mov rcx,2
    xor r9d,r9d
    jmp aegis_vfs_register_v19

; RDI=descriptor, RSI=node ID. Root cannot be removed.
; Fails if the node has children.
aegis_vfs_remove_v19:
    push rbx
    push r12
    push r13
    mov rbx,rdi
    mov r12,rsi
    cmp r12,[rbx+32]
    je aegis_vfs_remove_v19_bad
    mov rdi,rbx
    mov rsi,r12
    call aegis_vfs_find_id_v19
    test rax,rax
    jz aegis_vfs_remove_v19_bad
    mov r13,rax
    mov rdx,[rbx+8]
    mov rcx,[rbx+64]
    xor r8d,r8d
aegis_vfs_remove_v19_scan:
    cmp r8,rcx
    jae aegis_vfs_remove_v19_clear
    cmp qword [rdx],0
    je aegis_vfs_remove_v19_next
    cmp [rdx+8],r12
    je aegis_vfs_remove_v19_bad
aegis_vfs_remove_v19_next:
    add rdx,80
    inc r8
    jmp aegis_vfs_remove_v19_scan
aegis_vfs_remove_v19_clear:
    mov rdi,r13
    xor eax,eax
    mov ecx,10
    rep stosq
    dec qword [rbx+24]
    inc qword [rbx+40]
    mov eax,1
    jmp aegis_vfs_remove_v19_exit
aegis_vfs_remove_v19_bad:
    xor eax,eax
aegis_vfs_remove_v19_exit:
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=mount-point node ID, RDX=device ID.
aegis_vfs_mount_v19:
    push rbx
    push r12
    push r13
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    test r13,r13
    jz aegis_vfs_mount_v19_bad
    mov rdi,rbx
    mov rsi,r12
    call aegis_vfs_find_id_v19
    test rax,rax
    jz aegis_vfs_mount_v19_bad
    cmp qword [rax+16],1
    jne aegis_vfs_mount_v19_bad
    mov qword [rax+16],3
    mov [rax+64],r13
    inc qword [rbx+40]
    mov eax,1
    jmp aegis_vfs_mount_v19_exit
aegis_vfs_mount_v19_bad:
    xor eax,eax
aegis_vfs_mount_v19_exit:
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=mount-point node ID.
aegis_vfs_unmount_v19:
    push rbx
    push r12
    mov rbx,rdi
    mov r12,rsi
    mov rdi,rbx
    mov rsi,r12
    call aegis_vfs_find_id_v19
    test rax,rax
    jz aegis_vfs_unmount_v19_bad
    cmp qword [rax+16],3
    jne aegis_vfs_unmount_v19_bad
    mov qword [rax+16],1
    mov qword [rax+64],0
    inc qword [rbx+40]
    mov eax,1
    jmp aegis_vfs_unmount_v19_exit
aegis_vfs_unmount_v19_bad:
    xor eax,eax
aegis_vfs_unmount_v19_exit:
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=file ID, RDX=data pointer,
; RCX=size, R8=capacity.
aegis_vfs_set_data_v19:
    push rbx
    push r12
    push r13
    push r14
    mov rbx,rdi
    mov r12,rdx
    mov r13,rcx
    mov r14,r8
    cmp r13,r14
    ja aegis_vfs_set_data_v19_bad
    test r14,r14
    jz aegis_vfs_set_data_v19_empty
    test r12,r12
    jz aegis_vfs_set_data_v19_bad
aegis_vfs_set_data_v19_empty:
    mov rdi,rbx
    mov rsi,rsi
    call aegis_vfs_find_id_v19
    test rax,rax
    jz aegis_vfs_set_data_v19_bad
    cmp qword [rax+16],2
    jne aegis_vfs_set_data_v19_bad
    mov [rax+40],r12
    mov [rax+48],r13
    mov [rax+56],r14
    inc qword [rbx+40]
    mov eax,1
    jmp aegis_vfs_set_data_v19_exit
aegis_vfs_set_data_v19_bad:
    xor eax,eax
aegis_vfs_set_data_v19_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=file ID, RDX=offset, RCX=length,
; R8=destination buffer. EAX=1 success.
aegis_vfs_read_v19:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx,rdi
    mov r12,rdx
    mov r13,rcx
    mov r14,r8
    mov rdi,rbx
    call aegis_vfs_find_id_v19
    test rax,rax
    jz aegis_vfs_read_v19_bad
    cmp qword [rax+16],2
    jne aegis_vfs_read_v19_bad
    mov r15,rax
    mov rax,r12
    add rax,r13
    jc aegis_vfs_read_v19_bad
    cmp rax,[r15+48]
    ja aegis_vfs_read_v19_bad
    test r13,r13
    jz aegis_vfs_read_v19_ok
    test r14,r14
    jz aegis_vfs_read_v19_bad
    mov rsi,[r15+40]
    test rsi,rsi
    jz aegis_vfs_read_v19_bad
    add rsi,r12
    jc aegis_vfs_read_v19_bad
    mov rdi,r14
    mov rcx,r13
    rep movsb
aegis_vfs_read_v19_ok:
    mov eax,1
    jmp aegis_vfs_read_v19_exit
aegis_vfs_read_v19_bad:
    xor eax,eax
aegis_vfs_read_v19_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=file ID, RDX=offset, RCX=length,
; R8=source buffer. EAX=1 success.
aegis_vfs_write_v19:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx,rdi
    mov r12,rdx
    mov r13,rcx
    mov r14,r8
    mov rdi,rbx
    call aegis_vfs_find_id_v19
    test rax,rax
    jz aegis_vfs_write_v19_bad
    cmp qword [rax+16],2
    jne aegis_vfs_write_v19_bad
    mov r15,rax
    mov rax,r12
    add rax,r13
    jc aegis_vfs_write_v19_bad
    cmp rax,[r15+56]
    ja aegis_vfs_write_v19_bad
    test r13,r13
    jz aegis_vfs_write_v19_ok
    test r14,r14
    jz aegis_vfs_write_v19_bad
    mov rdi,[r15+40]
    test rdi,rdi
    jz aegis_vfs_write_v19_bad
    add rdi,r12
    jc aegis_vfs_write_v19_bad
    mov rsi,r14
    mov rcx,r13
    rep movsb
    mov rax,r12
    add rax,r13
    cmp rax,[r15+48]
    jbe aegis_vfs_write_v19_ok
    mov [r15+48],rax
aegis_vfs_write_v19_ok:
    inc qword [rbx+40]
    mov eax,1
    jmp aegis_vfs_write_v19_exit
aegis_vfs_write_v19_bad:
    xor eax,eax
aegis_vfs_write_v19_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=absolute path. RAX=node pointer.
; Path uses slash-separated, null-terminated components.
aegis_vfs_resolve_path_v19:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx,rdi
    mov r12,rsi
    test r12,r12
    jz aegis_vfs_resolve_path_v19_bad
    mov rdi,rbx
    call aegis_vfs_validate_v19
    test eax,eax
    jz aegis_vfs_resolve_path_v19_bad
    mov r13,[rbx+32]
aegis_vfs_resolve_path_v19_skip:
    cmp byte [r12],'/'
    jne aegis_vfs_resolve_path_v19_component
    inc r12
    jmp aegis_vfs_resolve_path_v19_skip
aegis_vfs_resolve_path_v19_component:
    cmp byte [r12],0
    je aegis_vfs_resolve_path_v19_root
    mov r14,r12
    xor r15d,r15d
aegis_vfs_resolve_path_v19_length:
    cmp byte [r14+r15],0
    je aegis_vfs_resolve_path_v19_lookup
    cmp byte [r14+r15],'/'
    je aegis_vfs_resolve_path_v19_lookup
    inc r15
    jmp aegis_vfs_resolve_path_v19_length
aegis_vfs_resolve_path_v19_lookup:
    test r15,r15
    jz aegis_vfs_resolve_path_v19_bad
    mov rdi,rbx
    mov rsi,r13
    mov rdx,r14
    mov rcx,r15
    call aegis_vfs_find_child_segment_v19
    test rax,rax
    jz aegis_vfs_resolve_path_v19_bad
    mov r13,[rax]
    lea r12,[r14+r15]
    jmp aegis_vfs_resolve_path_v19_skip
aegis_vfs_resolve_path_v19_root:
    mov rdi,rbx
    mov rsi,r13
    call aegis_vfs_find_id_v19
    jmp aegis_vfs_resolve_path_v19_exit
aegis_vfs_resolve_path_v19_bad:
    xor eax,eax
aegis_vfs_resolve_path_v19_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
aegis_vfs_get_parent_v19:
    call aegis_vfs_find_id_v19
    test rax,rax
    jz aegis_vfs_get_parent_v19_bad
    mov rax,[rax+8]
    ret
aegis_vfs_get_parent_v19_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=node ID. RAX=name pointer.
aegis_vfs_get_name_v19:
    call aegis_vfs_find_id_v19
    test rax,rax
    jz aegis_vfs_get_name_v19_bad
    mov rax,[rax+32]
    ret
aegis_vfs_get_name_v19_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=node ID. RAX=type or -1.
aegis_vfs_get_type_v19:
    call aegis_vfs_find_id_v19
    test rax,rax
    jz aegis_vfs_get_type_v19_bad
    mov rax,[rax+16]
    ret
aegis_vfs_get_type_v19_bad:
    mov rax,-1
    ret

; RDI=descriptor, RSI=node ID. RAX=file size.
aegis_vfs_get_size_v19:
    call aegis_vfs_find_id_v19
    test rax,rax
    jz aegis_vfs_get_size_v19_bad
    mov rax,[rax+48]
    ret
aegis_vfs_get_size_v19_bad:
    xor eax,eax
    ret

; RDI=descriptor. RAX=active node count.
aegis_vfs_count_v19:
    call aegis_vfs_validate_v19
    test eax,eax
    jz aegis_vfs_count_v19_bad
    mov rax,[rdi+24]
    ret
aegis_vfs_count_v19_bad:
    xor eax,eax
    ret

; RDI=descriptor. RAX=generation.
aegis_vfs_generation_v19:
    call aegis_vfs_validate_v19
    test eax,eax
    jz aegis_vfs_generation_v19_bad
    mov rax,[rdi+40]
    ret
aegis_vfs_generation_v19_bad:
    xor eax,eax
    ret


; ============================================================
; AEGIS OS V20 - ACL PERMISSION MANAGER
;
; Descriptor: 64 bytes
; +0 magic, +8 ACL table, +16 capacity, +24 active count
; +32 high-water index, +40 generation, +48 state, +56 reserved
;
; ACL entry: 40 bytes
; +0 node ID, +8 user ID, +16 group ID
; +24 allow mask, +32 deny mask
;
; Permission bits:
; READ=1, WRITE=2, EXECUTE=4, DELETE=8, ADMIN=16
;
; Matching policy: exact node + user + group.
; Deny overrides allow. Default is deny.
; ============================================================

; RDI=descriptor, RSI=ACL table, RDX=capacity (1..256)
aegis_acl_init_v20:
    test rdi,rdi
    jz aegis_acl_init_v20_bad
    test rsi,rsi
    jz aegis_acl_init_v20_bad
    test rdx,rdx
    jz aegis_acl_init_v20_bad
    cmp rdx,256
    ja aegis_acl_init_v20_bad
    mov rax,rdx
    imul rax,40
    jo aegis_acl_init_v20_bad
    push rdi
    push rsi
    push rdx
    mov rdi,rsi
    mov rcx,rax
    shr rcx,3
    xor eax,eax
    rep stosq
    pop rdx
    pop rsi
    pop rdi
    push rdi
    xor eax,eax
    mov ecx,8
    rep stosq
    pop rdi
    mov rax,0x41454741434C3230
    mov [rdi],rax
    mov [rdi+8],rsi
    mov [rdi+16],rdx
    mov qword [rdi+48],1
    mov eax,1
    ret
aegis_acl_init_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor. EAX=1 valid.
aegis_acl_validate_v20:
    test rdi,rdi
    jz aegis_acl_validate_v20_bad
    mov rax,0x41454741434C3230
    cmp [rdi],rax
    jne aegis_acl_validate_v20_bad
    cmp qword [rdi+8],0
    je aegis_acl_validate_v20_bad
    cmp qword [rdi+16],0
    je aegis_acl_validate_v20_bad
    cmp qword [rdi+48],1
    jne aegis_acl_validate_v20_bad
    mov rax,[rdi+24]
    cmp rax,[rdi+16]
    ja aegis_acl_validate_v20_bad
    mov rax,[rdi+32]
    cmp rax,[rdi+16]
    ja aegis_acl_validate_v20_bad
    mov eax,1
    ret
aegis_acl_validate_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=node ID, RDX=UID, RCX=GID.
; RAX=entry pointer or zero.
aegis_acl_find_v20:
    push rbx
    push r12
    push r13
    push r14
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    call aegis_acl_validate_v20
    test eax,eax
    jz aegis_acl_find_v20_bad
    mov rdx,[rbx+8]
    mov rcx,[rbx+32]
    xor r8d,r8d
aegis_acl_find_v20_loop:
    cmp r8,rcx
    jae aegis_acl_find_v20_bad
    cmp qword [rdx],0
    je aegis_acl_find_v20_next
    cmp [rdx],r12
    jne aegis_acl_find_v20_next
    cmp [rdx+8],r13
    jne aegis_acl_find_v20_next
    cmp [rdx+16],r14
    je aegis_acl_find_v20_found
aegis_acl_find_v20_next:
    add rdx,40
    inc r8
    jmp aegis_acl_find_v20_loop
aegis_acl_find_v20_found:
    mov rax,rdx
    jmp aegis_acl_find_v20_exit
aegis_acl_find_v20_bad:
    xor eax,eax
aegis_acl_find_v20_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=node, RDX=UID, RCX=GID,
; R8=allow mask, R9=deny mask.
aegis_acl_add_v20:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push r9
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    mov r15,r8
    mov rdi,rbx
    call aegis_acl_validate_v20
    test eax,eax
    jz aegis_acl_add_v20_bad
    test r12,r12
    jz aegis_acl_add_v20_bad
    mov rdi,rbx
    mov rsi,r12
    mov rdx,r13
    mov rcx,r14
    call aegis_acl_find_v20
    test rax,rax
    jnz aegis_acl_add_v20_bad
    mov rdx,[rbx+8]
    mov rcx,[rbx+32]
    xor r8d,r8d
aegis_acl_add_v20_scan:
    cmp r8,rcx
    jae aegis_acl_add_v20_append
    cmp qword [rdx],0
    je aegis_acl_add_v20_slot
    add rdx,40
    inc r8
    jmp aegis_acl_add_v20_scan
aegis_acl_add_v20_append:
    cmp rcx,[rbx+16]
    jae aegis_acl_add_v20_bad
    mov r8,rcx
    imul rdx,rcx,40
    add rdx,[rbx+8]
    inc rcx
    mov [rbx+32],rcx
aegis_acl_add_v20_slot:
    mov [rdx],r12
    mov [rdx+8],r13
    mov [rdx+16],r14
    mov [rdx+24],r15
    mov rax,[rsp]
    mov [rdx+32],rax
    inc qword [rbx+24]
    inc qword [rbx+40]
    mov eax,1
    jmp aegis_acl_add_v20_exit
aegis_acl_add_v20_bad:
    xor eax,eax
aegis_acl_add_v20_exit:
    add rsp,8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=node, RDX=UID, RCX=GID, R8=mask.
aegis_acl_grant_v20:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    mov r15,r8
    mov rdi,rbx
    call aegis_acl_find_v20
    test rax,rax
    jz aegis_acl_grant_v20_bad
    or [rax+24],r15
    mov rdx,r15
    not rdx
    and [rax+32],rdx
    inc qword [rbx+40]
    mov eax,1
    jmp aegis_acl_grant_v20_exit
aegis_acl_grant_v20_bad:
    xor eax,eax
aegis_acl_grant_v20_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=node, RDX=UID, RCX=GID, R8=mask.
aegis_acl_deny_v20:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    mov r15,r8
    mov rdi,rbx
    call aegis_acl_find_v20
    test rax,rax
    jz aegis_acl_deny_v20_bad
    or [rax+32],r15
    mov rdx,r15
    not rdx
    and [rax+24],rdx
    inc qword [rbx+40]
    mov eax,1
    jmp aegis_acl_deny_v20_exit
aegis_acl_deny_v20_bad:
    xor eax,eax
aegis_acl_deny_v20_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=node, RDX=UID, RCX=GID, R8=mask.
aegis_acl_revoke_v20:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    mov r15,r8
    mov rdi,rbx
    call aegis_acl_find_v20
    test rax,rax
    jz aegis_acl_revoke_v20_bad
    mov rdx,r15
    not rdx
    and [rax+24],rdx
    and [rax+32],rdx
    inc qword [rbx+40]
    mov eax,1
    jmp aegis_acl_revoke_v20_exit
aegis_acl_revoke_v20_bad:
    xor eax,eax
aegis_acl_revoke_v20_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=node, RDX=UID, RCX=GID.
aegis_acl_remove_v20:
    push rbx
    push r12
    push r13
    push r14
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    mov rdi,rbx
    call aegis_acl_find_v20
    test rax,rax
    jz aegis_acl_remove_v20_bad
    mov rdi,rax
    xor eax,eax
    mov ecx,5
    rep stosq
    dec qword [rbx+24]
    inc qword [rbx+40]
    mov eax,1
    jmp aegis_acl_remove_v20_exit
aegis_acl_remove_v20_bad:
    xor eax,eax
aegis_acl_remove_v20_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=node, RDX=UID, RCX=GID, R8=requested.
; EAX=1 allowed, 0 denied.
aegis_acl_check_v20:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    mov r15,r8
    test r15,r15
    jz aegis_acl_check_v20_bad
    mov rdi,rbx
    mov rsi,r12
    mov rdx,r13
    mov rcx,r14
    call aegis_acl_find_v20
    test rax,rax
    jz aegis_acl_check_v20_bad
    mov rdx,[rax+32]
    test rdx,r15
    jnz aegis_acl_check_v20_bad
    mov rdx,[rax+24]
    and rdx,r15
    cmp rdx,r15
    jne aegis_acl_check_v20_bad
    mov eax,1
    jmp aegis_acl_check_v20_exit
aegis_acl_check_v20_bad:
    xor eax,eax
aegis_acl_check_v20_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Permission-specific checks:
; RDI=descriptor, RSI=node, RDX=UID, RCX=GID.
aegis_acl_can_read_v20:
    mov r8,1
    jmp aegis_acl_check_v20

aegis_acl_can_write_v20:
    mov r8,2
    jmp aegis_acl_check_v20

aegis_acl_can_execute_v20:
    mov r8,4
    jmp aegis_acl_check_v20

aegis_acl_can_delete_v20:
    mov r8,8
    jmp aegis_acl_check_v20

; RDI=descriptor, RSI=node, RDX=UID, RCX=GID.
; RAX=allow mask or zero.
aegis_acl_get_allow_v20:
    call aegis_acl_find_v20
    test rax,rax
    jz aegis_acl_get_allow_v20_bad
    mov rax,[rax+24]
    ret
aegis_acl_get_allow_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=node, RDX=UID, RCX=GID.
; RAX=deny mask or zero.
aegis_acl_get_deny_v20:
    call aegis_acl_find_v20
    test rax,rax
    jz aegis_acl_get_deny_v20_bad
    mov rax,[rax+32]
    ret
aegis_acl_get_deny_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor. RAX=active ACL count.
aegis_acl_count_v20:
    call aegis_acl_validate_v20
    test eax,eax
    jz aegis_acl_count_v20_bad
    mov rax,[rdi+24]
    ret
aegis_acl_count_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor. RAX=capacity.
aegis_acl_capacity_v20:
    call aegis_acl_validate_v20
    test eax,eax
    jz aegis_acl_capacity_v20_bad
    mov rax,[rdi+16]
    ret
aegis_acl_capacity_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor. RAX=generation.
aegis_acl_generation_v20:
    call aegis_acl_validate_v20
    test eax,eax
    jz aegis_acl_generation_v20_bad
    mov rax,[rdi+40]
    ret
aegis_acl_generation_v20_bad:
    xor eax,eax
    ret


; ============================================================
; AEGIS V20 - SYSTEM CALL AND KERNEL INTERFACE
; Descriptor: 80 bytes
; Entry:      32 bytes
; Handler ABI: RDI, RSI, RDX, RCX = four arguments
; Dispatch ABI:
; RDI=descriptor, RSI=syscall number,
; RDX=arg1, RCX=arg2, R8=arg3, R9=arg4
; ============================================================

; RDI=descriptor, RSI=entry array, RDX=capacity
; RAX=1 success, 0 failure
aegis_syscall_init_v20:
    test rdi,rdi
    jz aegis_syscall_init_v20_bad
    test rsi,rsi
    jz aegis_syscall_init_v20_bad
    test rdx,rdx
    jz aegis_syscall_init_v20_bad
    cmp rdx,4096
    ja aegis_syscall_init_v20_bad
    push rdi
    push rsi
    push rdx
    mov rcx,10
    xor eax,eax
    rep stosq
    pop rdx
    pop rsi
    pop rdi
    mov rax,0x4145475359433031
    mov [rdi],rax
    mov [rdi+8],rsi
    mov [rdi+16],rdx
    mov qword [rdi+72],1
    mov qword [rdi+64],1
    mov rdi,rsi
    mov rcx,rdx
    shl rcx,2
    xor eax,eax
    rep stosq
    mov eax,1
    ret
aegis_syscall_init_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor, EAX=1 valid
aegis_syscall_validate_v20:
    test rdi,rdi
    jz aegis_syscall_validate_v20_bad
    mov rax,0x4145475359433031
    cmp [rdi],rax
    jne aegis_syscall_validate_v20_bad
    cmp qword [rdi+8],0
    je aegis_syscall_validate_v20_bad
    cmp qword [rdi+16],0
    je aegis_syscall_validate_v20_bad
    cmp qword [rdi+16],4096
    ja aegis_syscall_validate_v20_bad
    cmp qword [rdi+72],1
    jne aegis_syscall_validate_v20_bad
    mov eax,1
    ret
aegis_syscall_validate_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=number, RAX=entry pointer or zero
aegis_syscall_find_v20:
    push rbx
    push r12
    push r13
    mov rbx,rdi
    mov r12,rsi
    call aegis_syscall_validate_v20
    test eax,eax
    jz aegis_syscall_find_v20_bad
    xor r13d,r13d
aegis_syscall_find_v20_loop:
    cmp r13,[rbx+16]
    jae aegis_syscall_find_v20_bad
    mov rax,r13
    shl rax,5
    add rax,[rbx+8]
    test qword [rax+16],1
    jz aegis_syscall_find_v20_next
    cmp [rax],r12
    je aegis_syscall_find_v20_exit
aegis_syscall_find_v20_next:
    inc r13
    jmp aegis_syscall_find_v20_loop
aegis_syscall_find_v20_bad:
    xor eax,eax
aegis_syscall_find_v20_exit:
    pop r13
    pop r12
    pop rbx
    ret

; RDI=entry, EAX=1 valid
aegis_syscall_entry_validate_v20:
    test rdi,rdi
    jz aegis_syscall_entry_validate_v20_bad
    test qword [rdi+16],1
    jz aegis_syscall_entry_validate_v20_bad
    cmp qword [rdi+8],0
    je aegis_syscall_entry_validate_v20_bad
    mov eax,1
    ret
aegis_syscall_entry_validate_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=number, RDX=handler, RCX=flags
; EAX=1 success, 0 failure
aegis_syscall_register_v20:
    test rdx,rdx
    jz aegis_syscall_register_v20_bad
    push rbx
    push r12
    push r13
    push r14
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    call aegis_syscall_validate_v20
    test eax,eax
    jz aegis_syscall_register_v20_bad_pop
    mov rdi,rbx
    mov rsi,r12
    call aegis_syscall_find_v20
    test rax,rax
    jnz aegis_syscall_register_v20_bad_pop
    xor r15d,r15d
aegis_syscall_register_v20_loop:
    cmp r15,[rbx+16]
    jae aegis_syscall_register_v20_bad_pop
    mov rax,r15
    shl rax,5
    add rax,[rbx+8]
    test qword [rax+16],1
    jz aegis_syscall_register_v20_slot
    inc r15
    jmp aegis_syscall_register_v20_loop
aegis_syscall_register_v20_slot:
    mov [rax],r12
    mov [rax+8],r13
    mov rdx,r14
    or rdx,1
    mov [rax+16],rdx
    mov qword [rax+24],0
    inc qword [rbx+24]
    inc qword [rbx+64]
    mov eax,1
    jmp aegis_syscall_register_v20_exit
aegis_syscall_register_v20_bad_pop:
    xor eax,eax
aegis_syscall_register_v20_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
aegis_syscall_register_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=number
aegis_syscall_unregister_v20:
    push rbx
    mov rbx,rdi
    call aegis_syscall_find_v20
    test rax,rax
    jz aegis_syscall_unregister_v20_bad
    push rax
    mov rcx,4
    xor eax,eax
    mov rdi,[rsp]
    rep stosq
    pop rax
    dec qword [rbx+24]
    inc qword [rbx+64]
    mov eax,1
    pop rbx
    ret
aegis_syscall_unregister_v20_bad:
    xor eax,eax
    pop rbx
    ret

; RDI=descriptor, RSI=number,
; RDX=arg1, RCX=arg2, R8=arg3, R9=arg4
; RAX=handler result; -1 invalid descriptor, -2 missing handler
aegis_syscall_dispatch_v20:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push r10
    mov rbx,rdi
    mov r10,rsi
    mov r12,rdx
    mov r13,rcx
    mov r14,r8
    mov r15,r9
    call aegis_syscall_validate_v20
    test eax,eax
    jz aegis_syscall_dispatch_v20_invalid
    mov rdi,rbx
    mov rsi,r10
    call aegis_syscall_find_v20
    test rax,rax
    jz aegis_syscall_dispatch_v20_missing
    mov r11,rax
    inc qword [rbx+32]
    inc qword [r11+24]
    mov [rbx+48],r10
    mov rdi,r12
    mov rsi,r13
    mov rdx,r14
    mov rcx,r15
    call qword [r11+8]
    mov [rbx+56],rax
    jmp aegis_syscall_dispatch_v20_exit
aegis_syscall_dispatch_v20_invalid:
    mov rax,-1
    jmp aegis_syscall_dispatch_v20_exit
aegis_syscall_dispatch_v20_missing:
    inc qword [rbx+40]
    mov rax,-2
aegis_syscall_dispatch_v20_exit:
    pop r10
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
; RDI=descriptor, RSI=number, RDX=new flags
aegis_syscall_set_flags_v20:
    push rbx
    mov rbx,rdi
    call aegis_syscall_find_v20
    test rax,rax
    jz aegis_syscall_set_flags_v20_bad
    or rdx,1
    mov [rax+16],rdx
    inc qword [rbx+64]
    mov eax,1
    pop rbx
    ret
aegis_syscall_set_flags_v20_bad:
    xor eax,eax
    pop rbx
    ret

; RDI=descriptor, RSI=number, EAX=flags or zero
aegis_syscall_get_flags_v20:
    call aegis_syscall_find_v20
    test rax,rax
    jz aegis_syscall_get_flags_v20_bad
    mov eax,[rax+16]
    ret
aegis_syscall_get_flags_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=number, RAX=entry pointer
aegis_syscall_query_v20:
    jmp aegis_syscall_find_v20

; RDI=descriptor, RSI=state (0 or 1)
aegis_syscall_set_state_v20:
    cmp rsi,1
    ja aegis_syscall_set_state_v20_bad
    push rbx
    mov rbx,rdi
    call aegis_syscall_validate_v20
    test eax,eax
    jz aegis_syscall_set_state_v20_bad_pop
    mov [rbx+72],rsi
    inc qword [rbx+64]
    mov eax,1
    pop rbx
    ret
aegis_syscall_set_state_v20_bad_pop:
    xor eax,eax
    pop rbx
    ret
aegis_syscall_set_state_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor, RAX=state or zero
aegis_syscall_get_state_v20:
    call aegis_syscall_validate_v20
    test eax,eax
    jz aegis_syscall_get_state_v20_bad
    mov rax,[rdi+72]
    ret
aegis_syscall_get_state_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor, clears counters and per-entry call counts
aegis_syscall_reset_stats_v20:
    push rbx
    push r12
    mov rbx,rdi
    call aegis_syscall_validate_v20
    test eax,eax
    jz aegis_syscall_reset_stats_v20_bad
    mov qword [rbx+32],0
    mov qword [rbx+40],0
    mov qword [rbx+48],0
    mov qword [rbx+56],0
    xor r12d,r12d
aegis_syscall_reset_stats_v20_loop:
    cmp r12,[rbx+16]
    jae aegis_syscall_reset_stats_v20_done
    mov rax,r12
    shl rax,5
    add rax,[rbx+8]
    mov qword [rax+24],0
    inc r12
    jmp aegis_syscall_reset_stats_v20_loop
aegis_syscall_reset_stats_v20_done:
    mov eax,1
    pop r12
    pop rbx
    ret
aegis_syscall_reset_stats_v20_bad:
    xor eax,eax
    pop r12
    pop rbx
    ret

; RDI=descriptor, RAX=total calls
aegis_syscall_get_calls_v20:
    call aegis_syscall_validate_v20
    test eax,eax
    jz aegis_syscall_get_calls_v20_bad
    mov rax,[rdi+32]
    ret
aegis_syscall_get_calls_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor, RAX=rejected calls
aegis_syscall_get_rejected_v20:
    call aegis_syscall_validate_v20
    test eax,eax
    jz aegis_syscall_get_rejected_v20_bad
    mov rax,[rdi+40]
    ret
aegis_syscall_get_rejected_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor, RAX=last syscall number
aegis_syscall_get_last_number_v20:
    call aegis_syscall_validate_v20
    test eax,eax
    jz aegis_syscall_get_last_number_v20_bad
    mov rax,[rdi+48]
    ret
aegis_syscall_get_last_number_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor, RAX=last result
aegis_syscall_get_last_result_v20:
    call aegis_syscall_validate_v20
    test eax,eax
    jz aegis_syscall_get_last_result_v20_bad
    mov rax,[rdi+56]
    ret
aegis_syscall_get_last_result_v20_bad:
    xor eax,eax
    ret

; RDI=descriptor, RAX=generation
aegis_syscall_get_generation_v20:
    call aegis_syscall_validate_v20
    test eax,eax
    jz aegis_syscall_get_generation_v20_bad
    mov rax,[rdi+64]
    ret
aegis_syscall_get_generation_v20_bad:
    xor eax,eax
    ret

; RDI=error code, RAX=negative error value
aegis_syscall_error_v20:
    mov rax,rdi
    neg rax
    ret

; RDI=descriptor, RAX=capacity
aegis_syscall_capacity_v20:
    call aegis_syscall_validate_v20
    test eax,eax
    jz aegis_syscall_capacity_v20_bad
    mov rax,[rdi+16]
    ret
aegis_syscall_capacity_v20_bad:
    xor eax,eax
    ret


; ============================================================
; AEGIS V21 - AI KERNEL RUNTIME BRIDGE
;
; Descriptor: 144 bytes
; +0   magic
; +8   state
; +16  flags
; +24  alloc callback
; +32  free callback
; +40  inference callback
; +48  training callback
; +56  model validation callback
; +64  model pointer
; +72  model bytes
; +80  call count
; +88  failure count
; +96  last result
; +104 generation
; +112 input pointer
; +120 output pointer
; +128 input bytes
; +136 output bytes
;
; Callback ABI:
; alloc: RDI=size -> RAX=pointer
; free:  RDI=pointer -> EAX=1/0
; model validate: RDI=model, RSI=bytes -> EAX=1/0
; infer: RDI=model, RSI=input, RDX=input bytes,
;        RCX=output, R8=output bytes, R9=flags -> EAX=1/0
; train: RDI=model, RSI=input, RDX=input bytes,
;        RCX=target/output, R8=output bytes, R9=flags -> EAX=1/0
; ============================================================

; RDI=descriptor, EAX=1 success
aegis_ai_runtime_init_v21:
    test rdi,rdi
    jz aegis_ai_runtime_init_v21_bad
    push rdi
    mov rcx,18
    xor eax,eax
    rep stosq
    pop rdi
    mov rax,0x4145474149525431
    mov [rdi],rax
    mov qword [rdi+8],1
    mov qword [rdi+104],1
    mov eax,1
    ret
aegis_ai_runtime_init_v21_bad:
    xor eax,eax
    ret

; RDI=descriptor, EAX=1 valid
aegis_ai_runtime_validate_v21:
    test rdi,rdi
    jz aegis_ai_runtime_validate_v21_bad
    mov rax,0x4145474149525431
    cmp [rdi],rax
    jne aegis_ai_runtime_validate_v21_bad
    cmp qword [rdi+8],2
    ja aegis_ai_runtime_validate_v21_bad
    cmp qword [rdi+104],0
    je aegis_ai_runtime_validate_v21_bad
    mov eax,1
    ret
aegis_ai_runtime_validate_v21_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=alloc callback, RDX=free callback
aegis_ai_runtime_bind_memory_v21:
    test rsi,rsi
    jz aegis_ai_runtime_bind_memory_v21_bad
    test rdx,rdx
    jz aegis_ai_runtime_bind_memory_v21_bad
    push rbx
    mov rbx,rdi
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_bind_memory_v21_bad_pop
    mov [rbx+24],rsi
    mov [rbx+32],rdx
    inc qword [rbx+104]
    mov eax,1
    pop rbx
    ret
aegis_ai_runtime_bind_memory_v21_bad_pop:
    xor eax,eax
    pop rbx
    ret
aegis_ai_runtime_bind_memory_v21_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=inference callback
aegis_ai_runtime_bind_infer_v21:
    test rsi,rsi
    jz aegis_ai_runtime_bind_infer_v21_bad
    push rbx
    mov rbx,rdi
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_bind_infer_v21_bad_pop
    mov [rbx+40],rsi
    inc qword [rbx+104]
    mov eax,1
    pop rbx
    ret
aegis_ai_runtime_bind_infer_v21_bad_pop:
    xor eax,eax
    pop rbx
    ret
aegis_ai_runtime_bind_infer_v21_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=training callback
aegis_ai_runtime_bind_train_v21:
    test rsi,rsi
    jz aegis_ai_runtime_bind_train_v21_bad
    push rbx
    mov rbx,rdi
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_bind_train_v21_bad_pop
    mov [rbx+48],rsi
    inc qword [rbx+104]
    mov eax,1
    pop rbx
    ret
aegis_ai_runtime_bind_train_v21_bad_pop:
    xor eax,eax
    pop rbx
    ret
aegis_ai_runtime_bind_train_v21_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=model, RDX=model bytes,
; RCX=model validation callback
aegis_ai_runtime_bind_model_v21:
    test rsi,rsi
    jz aegis_ai_runtime_bind_model_v21_bad
    test rdx,rdx
    jz aegis_ai_runtime_bind_model_v21_bad
    test rcx,rcx
    jz aegis_ai_runtime_bind_model_v21_bad
    push rbx
    push r12
    push r13
    push r14
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    mov r14,rcx
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_bind_model_v21_bad_pop
    mov rdi,r12
    mov rsi,r13
    call r14
    test eax,eax
    jz aegis_ai_runtime_bind_model_v21_bad_pop
    mov [rbx+64],r12
    mov [rbx+72],r13
    mov [rbx+56],r14
    inc qword [rbx+104]
    mov eax,1
    jmp aegis_ai_runtime_bind_model_v21_exit
aegis_ai_runtime_bind_model_v21_bad_pop:
    xor eax,eax
aegis_ai_runtime_bind_model_v21_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
aegis_ai_runtime_bind_model_v21_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=input, RDX=input bytes,
; RCX=output, R8=output bytes
aegis_ai_runtime_set_buffers_v21:
    test rsi,rsi
    jz aegis_ai_runtime_set_buffers_v21_bad
    test rdx,rdx
    jz aegis_ai_runtime_set_buffers_v21_bad
    test rcx,rcx
    jz aegis_ai_runtime_set_buffers_v21_bad
    test r8,r8
    jz aegis_ai_runtime_set_buffers_v21_bad
    push rbx
    mov rbx,rdi
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_set_buffers_v21_bad_pop
    mov [rbx+112],rsi
    mov [rbx+128],rdx
    mov [rbx+120],rcx
    mov [rbx+136],r8
    inc qword [rbx+104]
    mov eax,1
    pop rbx
    ret
aegis_ai_runtime_set_buffers_v21_bad_pop:
    xor eax,eax
    pop rbx
    ret
aegis_ai_runtime_set_buffers_v21_bad:
    xor eax,eax
    ret

; RDI=descriptor, activates runtime after required bindings
aegis_ai_runtime_start_v21:
    push rbx
    mov rbx,rdi
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_start_v21_bad
    cmp qword [rbx+40],0
    je aegis_ai_runtime_start_v21_bad
    cmp qword [rbx+56],0
    je aegis_ai_runtime_start_v21_bad
    cmp qword [rbx+64],0
    je aegis_ai_runtime_start_v21_bad
    cmp qword [rbx+112],0
    je aegis_ai_runtime_start_v21_bad
    cmp qword [rbx+120],0
    je aegis_ai_runtime_start_v21_bad
    mov qword [rbx+8],2
    inc qword [rbx+104]
    mov eax,1
    pop rbx
    ret
aegis_ai_runtime_start_v21_bad:
    xor eax,eax
    pop rbx
    ret

; RDI=descriptor, moves runtime to initialized state
aegis_ai_runtime_stop_v21:
    push rbx
    mov rbx,rdi
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_stop_v21_bad
    mov qword [rbx+8],1
    inc qword [rbx+104]
    mov eax,1
    pop rbx
    ret
aegis_ai_runtime_stop_v21_bad:
    xor eax,eax
    pop rbx
    ret

; RDI=descriptor, performs inference using bound buffers
; RAX=callback result, -1 invalid, -2 inactive, -3 callback failure
aegis_ai_runtime_infer_v21:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx,rdi
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_infer_v21_invalid
    cmp qword [rbx+8],2
    jne aegis_ai_runtime_infer_v21_inactive
    mov r12,[rbx+40]
    test r12,r12
    jz aegis_ai_runtime_infer_v21_invalid
    mov r13,[rbx+64]
    mov r14,[rbx+112]
    mov r15,[rbx+120]
    mov rdi,r13
    mov rsi,r14
    mov rdx,[rbx+128]
    mov rcx,r15
    mov r8,[rbx+136]
    mov r9,[rbx+16]
    inc qword [rbx+80]
    call r12
    test eax,eax
    jz aegis_ai_runtime_infer_v21_failed
    mov [rbx+96],rax
    jmp aegis_ai_runtime_infer_v21_exit
aegis_ai_runtime_infer_v21_failed:
    inc qword [rbx+88]
    mov rax,-3
    jmp aegis_ai_runtime_infer_v21_exit
aegis_ai_runtime_infer_v21_invalid:
    mov rax,-1
    jmp aegis_ai_runtime_infer_v21_exit
aegis_ai_runtime_infer_v21_inactive:
    mov rax,-2
aegis_ai_runtime_infer_v21_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=target pointer, RDX=target bytes
aegis_ai_runtime_train_step_v21:
    push rbx
    push r12
    push r13
    push r14
    mov rbx,rdi
    mov r12,rsi
    mov r13,rdx
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_train_step_v21_invalid
    cmp qword [rbx+8],2
    jne aegis_ai_runtime_train_step_v21_inactive
    mov r14,[rbx+48]
    test r14,r14
    jz aegis_ai_runtime_train_step_v21_invalid
    test r12,r12
    jz aegis_ai_runtime_train_step_v21_invalid
    test r13,r13
    jz aegis_ai_runtime_train_step_v21_invalid
    mov rdi,[rbx+64]
    mov rsi,[rbx+112]
    mov rdx,[rbx+128]
    mov rcx,r12
    mov r8,r13
    mov r9,[rbx+16]
    inc qword [rbx+80]
    call r14
    test eax,eax
    jz aegis_ai_runtime_train_step_v21_failed
    mov [rbx+96],rax
    jmp aegis_ai_runtime_train_step_v21_exit
aegis_ai_runtime_train_step_v21_failed:
    inc qword [rbx+88]
    mov rax,-3
    jmp aegis_ai_runtime_train_step_v21_exit
aegis_ai_runtime_train_step_v21_invalid:
    mov rax,-1
    jmp aegis_ai_runtime_train_step_v21_exit
aegis_ai_runtime_train_step_v21_inactive:
    mov rax,-2
aegis_ai_runtime_train_step_v21_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=allocation size, RAX=memory pointer
aegis_ai_runtime_alloc_v21:
    test rsi,rsi
    jz aegis_ai_runtime_alloc_v21_bad
    push rbx
    mov rbx,rdi
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_alloc_v21_bad_pop
    mov rax,[rbx+24]
    test rax,rax
    jz aegis_ai_runtime_alloc_v21_bad_pop
    mov rdi,rsi
    call rax
    test rax,rax
    jz aegis_ai_runtime_alloc_v21_bad_pop
    pop rbx
    ret
aegis_ai_runtime_alloc_v21_bad_pop:
    xor eax,eax
    pop rbx
    ret
aegis_ai_runtime_alloc_v21_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=memory pointer, EAX=1/0
aegis_ai_runtime_free_v21:
    test rsi,rsi
    jz aegis_ai_runtime_free_v21_bad
    push rbx
    push r12
    mov rbx,rdi
    mov r12,rsi
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_free_v21_bad_pop
    mov rax,[rbx+32]
    test rax,rax
    jz aegis_ai_runtime_free_v21_bad_pop
    mov rdi,r12
    call rax
    jmp aegis_ai_runtime_free_v21_exit
aegis_ai_runtime_free_v21_bad_pop:
    xor eax,eax
aegis_ai_runtime_free_v21_exit:
    pop r12
    pop rbx
    ret
aegis_ai_runtime_free_v21_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=state (1 initialized / 2 active)
aegis_ai_runtime_set_state_v21:
    cmp rsi,2
    ja aegis_ai_runtime_set_state_v21_bad
    test rsi,rsi
    jz aegis_ai_runtime_set_state_v21_bad
    push rbx
    mov rbx,rdi
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_set_state_v21_bad_pop
    mov [rbx+8],rsi
    inc qword [rbx+104]
    mov eax,1
    pop rbx
    ret
aegis_ai_runtime_set_state_v21_bad_pop:
    xor eax,eax
    pop rbx
    ret
aegis_ai_runtime_set_state_v21_bad:
    xor eax,eax
    ret

; RDI=descriptor, RAX=state
aegis_ai_runtime_get_state_v21:
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_get_state_v21_bad
    mov rax,[rdi+8]
    ret
aegis_ai_runtime_get_state_v21_bad:
    xor eax,eax
    ret

; RDI=descriptor, RAX=call count
aegis_ai_runtime_get_calls_v21:
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_get_calls_v21_bad
    mov rax,[rdi+80]
    ret
aegis_ai_runtime_get_calls_v21_bad:
    xor eax,eax
    ret

; RDI=descriptor, RAX=failure count
aegis_ai_runtime_get_failures_v21:
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_get_failures_v21_bad
    mov rax,[rdi+88]
    ret
aegis_ai_runtime_get_failures_v21_bad:
    xor eax,eax
    ret

; RDI=descriptor, RAX=last result
aegis_ai_runtime_get_last_result_v21:
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_get_last_result_v21_bad
    mov rax,[rdi+96]
    ret
aegis_ai_runtime_get_last_result_v21_bad:
    xor eax,eax
    ret

; RDI=descriptor, resets runtime statistics
aegis_ai_runtime_reset_stats_v21:
    push rbx
    mov rbx,rdi
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_reset_stats_v21_bad
    mov qword [rbx+80],0
    mov qword [rbx+88],0
    mov qword [rbx+96],0
    inc qword [rbx+104]
    mov eax,1
    pop rbx
    ret
aegis_ai_runtime_reset_stats_v21_bad:
    xor eax,eax
    pop rbx
    ret

; RDI=descriptor, RAX=generation
aegis_ai_runtime_generation_v21:
    call aegis_ai_runtime_validate_v21
    test eax,eax
    jz aegis_ai_runtime_generation_v21_bad
    mov rax,[rdi+104]
    ret
aegis_ai_runtime_generation_v21_bad:
    xor eax,eax
    ret


; ============================================================
; AEGIS_AI_RUNTIME_V22_INTEGRATION
; V21 runtime + Q16.16 demo model adapter
; ============================================================

; RDI=model descriptor, RSI=model bytes
; EAX=1 valid, EAX=0 invalid
aegis_ai_runtime_model_validate_v22:
    cmp rsi, 32
    jb .invalid
    jmp aegis_ai_model_validate
.invalid:
    xor eax, eax
    ret

; V21 callback ABI:
; RDI=model, RSI=input, RDX=input bytes
; RCX=output, R8=output bytes, R9=flags
;
; Adapts to aegis_ai_forward_q16:
; RDI=input, RSI=weights, RDX=biases
; RCX=output, R8=neurons, R9=input count
aegis_ai_runtime_infer_adapter_v22:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    mov rbx, r8

    test r12, r12
    jz .infer_invalid
    test r13, r13
    jz .infer_invalid
    test r15, r15
    jz .infer_invalid

    ; Input byte length >= input_count * 8
    mov eax, [r12+8]
    test eax, eax
    jz .infer_invalid
    cmp eax, 256
    ja .infer_invalid
    shl rax, 3
    cmp r14, rax
    jb .infer_invalid

    ; Output byte length >= neuron_count * 8
    mov eax, [r12+12]
    test eax, eax
    jz .infer_invalid
    cmp eax, 256
    ja .infer_invalid
    shl rax, 3
    cmp rbx, rax
    jb .infer_invalid

    ; Existing Q16.16 forward propagation
    mov rdi, r13
    mov rsi, [r12+16]
    mov rdx, [r12+24]
    mov rcx, r15
    mov r8d, [r12+12]
    mov r9d, [r12+8]
    call aegis_ai_forward_q16

    jmp .infer_exit

.infer_invalid:
    xor eax, eax

.infer_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Initialize, bind and activate V21 runtime.
; Returns EAX=1 on success, EAX=0 on failure.
aegis_ai_runtime_bootstrap_v22:
    push rbx

    ; Initialize dedicated 16 KiB kernel heap.
    lea rdi, [rel aegis_ai_heap_descriptor_v23]
    lea rsi, [rel aegis_ai_heap_storage_v23]
    mov edx, 16384
    call aegis_heap_init_v15
    test eax, eax
    jz .bootstrap_failed

    ; Bind real heap allocation and explicit unsupported-free callback.
    lea rdi, [rel aegis_ai_runtime_descriptor_v22]
    lea rsi, [rel aegis_ai_heap_alloc_adapter_v23]
    lea rdx, [rel aegis_ai_heap_free_unsupported_v23]
    call aegis_ai_runtime_bind_memory_v21
    test eax, eax
    jz .bootstrap_failed

    lea rdi, [rel aegis_ai_runtime_descriptor_v22]
    call aegis_ai_runtime_init_v21
    test eax, eax
    jz .bootstrap_failed

    ; Bind inference adapter
    lea rdi, [rel aegis_ai_runtime_descriptor_v22]
    lea rsi, [rel aegis_ai_runtime_infer_adapter_v22]
    call aegis_ai_runtime_bind_infer_v21
    test eax, eax
    jz .bootstrap_failed

    ; Bind existing demonstration model (32-byte descriptor)
    lea rdi, [rel aegis_ai_runtime_descriptor_v22]
    lea rsi, [rel aegis_ai_model_descriptor]
    mov edx, 32
    lea rcx, [rel aegis_ai_runtime_model_validate_v22]
    call aegis_ai_runtime_bind_model_v21
    test eax, eax
    jz .bootstrap_failed

    ; Bind existing 4-element input/output buffers
    lea rdi, [rel aegis_ai_runtime_descriptor_v22]
    lea rsi, [rel aegis_ai_test_input]
    mov edx, 32
    lea rcx, [rel aegis_ai_test_output]
    mov r8d, 32
    call aegis_ai_runtime_set_buffers_v21
    test eax, eax
    jz .bootstrap_failed

    ; Activate runtime
    lea rdi, [rel aegis_ai_runtime_descriptor_v22]
    call aegis_ai_runtime_start_v21
    test eax, eax
    jz .bootstrap_failed

    ; Execute first inference through V21 runtime
    lea rdi, [rel aegis_ai_runtime_descriptor_v22]
    call aegis_ai_runtime_infer_v21
    cmp rax, 1
    jne .bootstrap_failed

    mov qword [rel aegis_ai_runtime_boot_status_v22], 1
    mov eax, 1
    pop rbx
    ret

.bootstrap_failed:
    mov qword [rel aegis_ai_runtime_boot_status_v22], 0
    xor eax, eax
    pop rbx
    ret

align 16
aegis_ai_runtime_descriptor_v22:
    times 18 dq 0

aegis_ai_runtime_boot_status_v22:
    dq 0

; ============================================================
; END AEGIS_AI_RUNTIME_V22_INTEGRATION
; ============================================================
; ============================================================
; AEGIS_HEAP_AI_RUNTIME_V23
; Dedicated 16 KiB heap inside the loaded kernel image.
; ============================================================

; Runtime alloc ABI: RDI=size, RAX=allocated pointer or zero.
aegis_ai_heap_alloc_adapter_v23:
    push rbx
    mov rbx,rdi
    test rbx,rbx
    jz .alloc_bad
    lea rdi,[rel aegis_ai_heap_descriptor_v23]
    mov rsi,rbx
    mov edx,16
    call aegis_heap_alloc_v15
    pop rbx
    ret
.alloc_bad:
    xor eax,eax
    pop rbx
    ret

; Individual free is not supported by the V15 monotonic allocator.
; Return EAX=0 so callers cannot mistake this for a successful free.
aegis_ai_heap_free_unsupported_v23:
    xor eax,eax
    ret

align 16
aegis_ai_heap_descriptor_v23:
    times 10 dq 0

align 16
aegis_ai_heap_storage_v23:
    times 16384 db 0

; END AEGIS_HEAP_AI_RUNTIME_V23

; ============================================================
; AEGIS_DYNAMIC_HEAP_V24
; First-fit allocator, block splitting, individual free,
; forward and backward coalescing.
;
; Descriptor: 4 qwords
; +0 magic, +8 base, +16 capacity, +24 state
;
; Block header: 16 bytes
; +0 total block size; bit 0 = allocated
; +8 header validation magic
; Returned pointer = header + 16
; ============================================================

%define AEGIS_DHEAP_MAGIC_V24  0x4145474450483234
%define AEGIS_DBLOCK_MAGIC_V24 0x414547424c4b3234

; RDI=descriptor, RSI=16-byte-aligned base, RDX=capacity
; EAX=1 success, 0 failure
aegis_dynamic_heap_init_v24:
    push rbx
    push r12
    mov rbx,rdi
    mov r12,rsi

    test rbx,rbx
    jz .init_bad
    test r12,15
    jnz .init_bad
    cmp rdx,32
    jb .init_bad
    and rdx,-16
    cmp rdx,32
    jb .init_bad
    mov rax,r12
    add rax,rdx
    jc .init_bad

    mov r11,AEGIS_DHEAP_MAGIC_V24

    mov qword [rbx+0],r11
    mov [rbx+8],r12
    mov [rbx+16],rdx
    mov qword [rbx+24],1

    mov [r12],rdx
    mov r11,AEGIS_DBLOCK_MAGIC_V24
    mov qword [r12+8],r11
    mov eax,1
    pop r12
    pop rbx
    ret

.init_bad:
    xor eax,eax
    pop r12
    pop rbx
    ret

; RDI=descriptor. EAX=1 if descriptor and first block are valid.
aegis_dynamic_heap_validate_v24:
    test rdi,rdi
    jz .validate_bad
    mov r11,AEGIS_DHEAP_MAGIC_V24
    cmp qword [rdi+0],r11
    jne .validate_bad
    cmp qword [rdi+24],1
    jne .validate_bad

    mov rax,[rdi+8]
    test rax,15
    jnz .validate_bad
    test rax,rax
    jz .validate_bad

    mov rcx,[rdi+16]
    cmp rcx,32
    jb .validate_bad
    test rcx,15
    jnz .validate_bad
    add rax,rcx
    jc .validate_bad

    mov rax,[rdi+8]
    mov r11,AEGIS_DBLOCK_MAGIC_V24
    cmp qword [rax+8],r11
    jne .validate_bad
    mov rcx,[rax]
    and rcx,-16
    cmp rcx,32
    jb .validate_bad
    cmp rcx,[rdi+16]
    ja .validate_bad

    mov eax,1
    ret

.validate_bad:
    xor eax,eax
    ret

; RDI=descriptor, RSI=requested bytes
; RAX=allocated pointer or zero
aegis_dynamic_heap_malloc_v24:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov rbx,rdi
    test rsi,rsi
    jz .malloc_bad

    mov rdi,rbx
    call aegis_dynamic_heap_validate_v24
    test eax,eax
    jz .malloc_bad

    ; Include header and round total size up to 16 bytes.
    mov rax,rsi
    add rax,31
    jc .malloc_bad
    and rax,-16
    cmp rax,32
    jb .malloc_bad
    mov r14,rax

    mov r12,[rbx+8]
    mov r13,r12
    add r13,[rbx+16]
    jc .malloc_bad

.malloc_scan:
    cmp r12,r13
    jae .malloc_bad

    mov rax,[r12]
    mov r15,rax
    and r15,-16
    cmp r15,32
    jb .malloc_bad
    mov rcx,r12
    add rcx,r15
    jc .malloc_bad
    cmp rcx,r13
    ja .malloc_bad
    mov r11,AEGIS_DBLOCK_MAGIC_V24
    cmp qword [r12+8],r11
    jne .malloc_bad

    test al,1
    jnz .malloc_next
    cmp r15,r14
    jb .malloc_next

    ; Split only when the remainder can hold a header and payload.
    mov rax,r15
    sub rax,r14
    cmp rax,32
    jb .malloc_whole

    lea rcx,[r12+r14]
    mov [rcx],rax
    mov r11,AEGIS_DBLOCK_MAGIC_V24
    mov qword [rcx+8],r11
    mov rax,r14
    or rax,1
    mov [r12],rax
    jmp .malloc_success

.malloc_whole:
    mov rax,r15
    or rax,1
    mov [r12],rax

.malloc_success:
    lea rax,[r12+16]
    jmp .malloc_done

.malloc_next:
    add r12,r15
    jmp .malloc_scan

.malloc_bad:
    xor eax,eax

.malloc_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=descriptor, RSI=allocated pointer
; EAX=1 success, 0 invalid pointer/double free
aegis_dynamic_heap_free_v24:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov rbx,rdi
    mov r14,rsi

    mov rdi,rbx
    call aegis_dynamic_heap_validate_v24
    test eax,eax
    jz .free_bad

    mov r12,[rbx+8]
    mov r13,r12
    add r13,[rbx+16]
    jc .free_bad

    cmp r14,r12
    jbe .free_bad
    cmp r14,r13
    jae .free_bad
    test r14,15
    jnz .free_bad

    lea r14,[r14-16]
    mov r11,AEGIS_DBLOCK_MAGIC_V24
    cmp qword [r14+8],r11
    jne .free_bad

    mov rax,[r14]
    test al,1
    jz .free_bad
    and rax,-16
    cmp rax,32
    jb .free_bad
    mov rcx,r14
    add rcx,rax
    jc .free_bad
    cmp rcx,r13
    ja .free_bad

    ; Mark current block free.
    mov [r14],rax
    mov r15,rax

    ; Coalesce with the next block if it is free.
    lea r12,[r14+r15]
    cmp r12,r13
    jae .free_previous
    mov r11,AEGIS_DBLOCK_MAGIC_V24
    cmp qword [r12+8],r11
    jne .free_bad
    mov rax,[r12]
    test al,1
    jnz .free_previous
    and rax,-16
    cmp rax,32
    jb .free_bad
    mov rcx,r12
    add rcx,rax
    jc .free_bad
    cmp rcx,r13
    ja .free_bad
    add r15,rax
    mov [r14],r15

.free_previous:
    ; Walk from heap start to locate the physical predecessor.
    mov r12,[rbx+8]
    xor r9d,r9d

.free_prev_scan:
    cmp r12,r14
    jae .free_prev_found
    mov rax,[r12]
    mov rcx,rax
    and rcx,-16
    cmp rcx,32
    jb .free_bad
    mov rdx,r12
    add rdx,rcx
    jc .free_bad
    cmp rdx,r14
    ja .free_bad
    mov r11,AEGIS_DBLOCK_MAGIC_V24
    cmp qword [r12+8],r11
    jne .free_bad
    mov r9,r12
    mov r12,rdx
    jmp .free_prev_scan

.free_prev_found:
    test r9,r9
    jz .free_success
    mov r11,AEGIS_DBLOCK_MAGIC_V24
    cmp qword [r9+8],r11
    jne .free_bad
    mov rax,[r9]
    test al,1
    jnz .free_success
    and rax,-16
    cmp rax,32
    jb .free_bad
    add rax,r15
    jc .free_bad
    mov [r9],rax

.free_success:
    mov eax,1
    jmp .free_done

.free_bad:
    xor eax,eax

.free_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

align 16
aegis_dynamic_heap_descriptor_v24:
    times 4 dq 0

align 16
aegis_dynamic_heap_storage_v24:
    times 16384 db 0

; END AEGIS_DYNAMIC_HEAP_V24

; AEGIS_DYNAMIC_HEAP_RUNTIME_V25
; Runtime callbacks use the V24 dynamic allocator.
; alloc ABI: RDI=size -> RAX=pointer
aegis_ai_heap_alloc_adapter_v25:
    push rdi
    mov rdi, aegis_dynamic_heap_descriptor_v24
    mov rsi, [rsp]
    call aegis_dynamic_heap_malloc_v24
    add rsp, 8
    ret

; free ABI: RDI=pointer -> EAX=1/0
aegis_ai_heap_free_adapter_v25:
    jmp aegis_dynamic_heap_free_v24

; Initialize the V24 heap and bind runtime memory callbacks.
aegis_ai_runtime_heap_bind_v25:
    push rbx
    mov rdi, aegis_dynamic_heap_descriptor_v24
    mov rsi, aegis_dynamic_heap_storage_v24
    mov rdx, 16384
    call aegis_dynamic_heap_init_v24
    test eax, eax
    jz .heap_bind_failed

    lea rdi, [aegis_ai_runtime_descriptor_v22]
    lea rsi, [aegis_ai_heap_alloc_adapter_v25]
    lea rdx, [aegis_ai_heap_free_adapter_v25]
    call aegis_ai_runtime_bind_memory_v21
    test eax, eax
    jz .heap_bind_failed

    mov eax, 1
    pop rbx
    ret

.heap_bind_failed:
    xor eax, eax
    pop rbx
    ret

; END AEGIS_DYNAMIC_HEAP_RUNTIME_V25

; AEGIS_HEAP_INTEGRITY_V26
; RDI=heap descriptor, EAX=1 valid / 0 invalid
aegis_dynamic_heap_integrity_v26:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    test rbx, rbx
    jz .integrity_bad
    mov rax, 0x4145474450483234
    cmp [rbx], rax
    jne .integrity_bad
    mov r12, [rbx+8]
    mov r13, [rbx+16]
    test r12, r12
    jz .integrity_bad
    test r13, r13
    jz .integrity_bad
    test r12, 15
    jnz .integrity_bad
    cmp qword [rbx+24], 1
    jne .integrity_bad
    xor r14d, r14d

.integrity_scan:
    cmp r14, r13
    jae .integrity_good
    mov rax, r13
    sub rax, r14
    cmp rax, 16
    jb .integrity_bad
    lea rdx, [r12+r14]
    mov rax, [rdx]
    mov r8, rax
    and r8, -2
    cmp r8, 16
    jb .integrity_bad
    cmp r8, rax
    ja .integrity_bad
    cmp r8, r13
    ja .integrity_bad
    cmp r8, r13
    ja .integrity_bad
    mov rax, r13
    sub rax, r14
    cmp r8, rax
    ja .integrity_bad
    mov rax, 0x414547424c4b3234
    cmp [rdx+8], rax
    jne .integrity_bad
    add r14, r8
    jmp .integrity_scan

.integrity_good:
    mov eax, 1
    jmp .integrity_done
.integrity_bad:
    xor eax, eax
.integrity_done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; RDI=heap descriptor. Returns RAX=allocated blocks, RDX=allocated bytes.
aegis_dynamic_heap_stats_v26:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    call aegis_dynamic_heap_integrity_v26
    test eax, eax
    jz .stats_bad
    mov r12, [rbx+8]
    mov r13, [rbx+16]
    xor r14d, r14d
    xor edx, edx
    xor ecx, ecx

.stats_scan:
    cmp rcx, r13
    jae .stats_done
    lea r8, [r12+rcx]
    mov r9, [r8]
    mov r10, r9
    and r10, -2
    test r9b, 1
    jz .stats_next
    inc r14
    add rdx, r10
.stats_next:
    add rcx, r10
    jmp .stats_scan

.stats_done:
    mov rax, r14
    jmp .stats_exit
.stats_bad:
    xor eax, eax
    xor edx, edx
.stats_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; END AEGIS_HEAP_INTEGRITY_V26

; AEGIS_MEMORY_PROTECTION_V27
; RDI=heap descriptor, RSI=pointer, RDX=access size
; EAX=1 if the complete range belongs to heap storage, otherwise 0.
aegis_heap_range_validate_v27:
    test rdi, rdi
    jz .range_bad
    test rsi, rsi
    jz .range_bad
    test rdx, rdx
    jz .range_bad

    mov r8, 0x4145474450483234
    cmp [rdi], r8
    jne .range_bad
    cmp qword [rdi+24], 1
    jne .range_bad

    mov r8, [rdi+8]
    mov r9, [rdi+16]
    test r8, r8
    jz .range_bad
    test r9, r9
    jz .range_bad

    ; Reject overflow in heap_end and access_end.
    mov r10, r8
    add r10, r9
    jc .range_bad

    mov r11, rsi
    add r11, rdx
    jc .range_bad

    cmp rsi, r8
    jb .range_bad
    cmp r11, r10
    ja .range_bad

    mov eax, 1
    ret

.range_bad:
    xor eax, eax
    ret

; RDI=heap descriptor, RSI=payload pointer.
; Confirms pointer belongs to a currently allocated block.
aegis_heap_pointer_validate_v27:
    push rbx
    push r12
    push r13
    push r14

    mov rbx, rdi
    mov r12, rsi
    test rbx, rbx
    jz .pointer_bad
    test r12, r12
    jz .pointer_bad

    mov rax, 0x4145474450483234
    cmp [rbx], rax
    jne .pointer_bad

    mov r13, [rbx+8]
    mov r14, [rbx+16]
    test r13, r13
    jz .pointer_bad
    test r14, r14
    jz .pointer_bad

    xor ecx, ecx

.pointer_scan:
    cmp rcx, r14
    jae .pointer_bad

    mov rax, r14
    sub rax, rcx
    cmp rax, 16
    jb .pointer_bad

    lea rdx, [r13+rcx]
    mov r8, [rdx]
    mov r9, r8
    and r9, -2
    cmp r9, 16
    jb .pointer_bad
    cmp r9, r14
    ja .pointer_bad

    mov rax, 0x414547424c4b3234
    cmp [rdx+8], rax
    jne .pointer_bad

    test r8b, 1
    jz .pointer_next

    lea rax, [rdx+16]
    cmp r12, rax
    je .pointer_good

.pointer_next:
    add rcx, r9
    jmp .pointer_scan

.pointer_good:
    mov eax, 1
    jmp .pointer_done

.pointer_bad:
    xor eax, eax

.pointer_done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; END AEGIS_MEMORY_PROTECTION_V27

; AEGIS_PROCESS_ISOLATION_V28
; Process address-space descriptor: 64 bytes
; +0 magic, +8 base, +16 size, +24 owner ID
; +32 flags, +40 state, +48 generation, +56 fault count

; RDI=descriptor, RSI=base, RDX=size, RCX=owner ID, R8=flags
; EAX=1 success, 0 failure
aegis_process_space_init_v28:
    test rdi, rdi
    jz .space_init_bad
    test rsi, rsi
    jz .space_init_bad
    test rdx, rdx
    jz .space_init_bad
    test rcx, rcx
    jz .space_init_bad
    mov r9, rsi
    add r9, rdx
    jc .space_init_bad

    mov rax, 0x4145475053504338
    mov [rdi], rax
    mov [rdi+8], rsi
    mov [rdi+16], rdx
    mov [rdi+24], rcx
    mov [rdi+32], r8
    mov qword [rdi+40], 1
    mov qword [rdi+48], 1
    mov qword [rdi+56], 0
    mov eax, 1
    ret

.space_init_bad:
    xor eax, eax
    ret

; RDI=descriptor, RSI=address, RDX=length
; EAX=1 permitted, 0 denied. Denials increment fault counter.
aegis_process_space_check_v28:
    test rdi, rdi
    jz .space_check_bad
    mov rax, 0x4145475053504338
    cmp [rdi], rax
    jne .space_check_bad
    cmp qword [rdi+40], 1
    jne .space_check_bad
    test rsi, rsi
    jz .space_check_fault
    test rdx, rdx
    jz .space_check_fault

    mov r8, [rdi+8]
    mov r9, [rdi+16]
    test r8, r8
    jz .space_check_fault
    test r9, r9
    jz .space_check_fault

    mov r10, r8
    add r10, r9
    jc .space_check_fault
    mov r11, rsi
    add r11, rdx
    jc .space_check_fault

    cmp rsi, r8
    jb .space_check_fault
    cmp r11, r10
    ja .space_check_fault

    mov eax, 1
    ret

.space_check_fault:
    inc qword [rdi+56]
.space_check_bad:
    xor eax, eax
    ret

; RDI=descriptor, EAX=1 valid / 0 invalid
aegis_process_space_validate_v28:
    test rdi, rdi
    jz .space_validate_bad
    mov rax, 0x4145475053504338
    cmp [rdi], rax
    jne .space_validate_bad
    cmp qword [rdi+40], 1
    jne .space_validate_bad
    cmp qword [rdi+48], 0
    je .space_validate_bad
    mov rax, [rdi+8]
    test rax, rax
    jz .space_validate_bad
    mov rdx, [rdi+16]
    test rdx, rdx
    jz .space_validate_bad
    add rax, rdx
    jc .space_validate_bad
    mov eax, 1
    ret

.space_validate_bad:
    xor eax, eax
    ret

align 16
aegis_process_space_descriptor_v28:
    times 8 dq 0

; END AEGIS_PROCESS_ISOLATION_V28

; AEGIS_SCHEDULER_CONTEXT_V29
; Task context descriptor: 192 bytes (24 qwords)
; +0 magic, +8 task_id, +16 state, +24 rsp
; +32 rip, +40 rflags, +48..+160 GPR slots
; +168 address-space descriptor, +176 generation, +184 switch_count

; RDI=context, RSI=task_id, RDX=initial_rsp, RCX=initial_rip
; R8=address-space descriptor. EAX=1/0.
aegis_task_context_init_v29:
    test rdi, rdi
    jz .ctx_init_bad
    test rsi, rsi
    jz .ctx_init_bad
    test rdx, rdx
    jz .ctx_init_bad
    test rcx, rcx
    jz .ctx_init_bad
    test rdx, 15
    jnz .ctx_init_bad

    push rdi
    mov ecx, 24
    xor eax, eax
    rep stosq
    pop rdi

    mov rax, 0x4145475443545839
    mov [rdi], rax
    mov [rdi+8], rsi
    mov qword [rdi+16], 1
    mov [rdi+24], rdx
    mov [rdi+32], rcx
    pushfq
    pop rax
    mov [rdi+40], rax
    mov [rdi+168], r8
    mov qword [rdi+176], 1
    mov qword [rdi+184], 0
    mov eax, 1
    ret

.ctx_init_bad:
    xor eax, eax
    ret

; RDI=context, RSI=address-space descriptor.
; EAX=1 success / 0 failure.
aegis_task_context_bind_space_v29:
    test rdi, rdi
    jz .ctx_bind_bad
    mov rax, 0x4145475443545839
    cmp [rdi], rax
    jne .ctx_bind_bad
    test rsi, rsi
    jz .ctx_bind_bad
    mov rax, 0x4145475053504338
    cmp [rsi], rax
    jne .ctx_bind_bad
    cmp qword [rsi+40], 1
    jne .ctx_bind_bad
    mov [rdi+168], rsi
    inc qword [rdi+176]
    mov eax, 1
    ret

.ctx_bind_bad:
    xor eax, eax
    ret

; RDI=context. Returns EAX=1/0.
aegis_task_context_validate_v29:
    test rdi, rdi
    jz .ctx_validate_bad
    mov rax, 0x4145475443545839
    cmp [rdi], rax
    jne .ctx_validate_bad
    cmp qword [rdi+16], 1
    jne .ctx_validate_bad
    cmp qword [rdi+176], 0
    je .ctx_validate_bad
    cmp qword [rdi+24], 0
    je .ctx_validate_bad
    cmp qword [rdi+32], 0
    je .ctx_validate_bad
    mov eax, 1
    ret

.ctx_validate_bad:
    xor eax, eax
    ret

; RDI=context. Record one scheduler dispatch.
; EAX=1 success / 0 invalid context.
aegis_task_context_dispatch_record_v29:
    call aegis_task_context_validate_v29
    test eax, eax
    jz .ctx_dispatch_bad
    inc qword [rdi+184]
    mov eax, 1
    ret

.ctx_dispatch_bad:
    xor eax, eax
    ret

align 16
aegis_task_context_descriptor_v29:
    times 24 dq 0

; END AEGIS_SCHEDULER_CONTEXT_V29

; AEGIS_TASK_STATE_MANAGEMENT_V30
; Context state values:
; 1 READY, 2 RUNNING, 3 BLOCKED, 4 TERMINATED

; RDI=context. READY -> RUNNING. EAX=1/0.
aegis_task_mark_running_v30:
    call aegis_task_context_validate_v29
    test eax, eax
    jz .running_bad
    cmp qword [rdi+16], 1
    jne .running_bad
    mov qword [rdi+16], 2
    inc qword [rdi+184]
    mov eax, 1
    ret
.running_bad:
    xor eax, eax
    ret

; RDI=context. RUNNING -> READY. EAX=1/0.
aegis_task_mark_ready_v30:
    call aegis_task_context_validate_v29
    test eax, eax
    jz .ready_bad
    cmp qword [rdi+16], 2
    jne .ready_bad
    mov qword [rdi+16], 1
    mov eax, 1
    ret
.ready_bad:
    xor eax, eax
    ret

; RDI=context. RUNNING -> BLOCKED. EAX=1/0.
aegis_task_block_v30:
    call aegis_task_context_validate_v29
    test eax, eax
    jz .block_bad
    cmp qword [rdi+16], 2
    jne .block_bad
    mov qword [rdi+16], 3
    mov eax, 1
    ret
.block_bad:
    xor eax, eax
    ret

; RDI=context. BLOCKED -> READY. EAX=1/0.
aegis_task_unblock_v30:
    call aegis_task_context_validate_v29
    test eax, eax
    jz .unblock_bad
    cmp qword [rdi+16], 3
    jne .unblock_bad
    mov qword [rdi+16], 1
    mov eax, 1
    ret
.unblock_bad:
    xor eax, eax
    ret

; RDI=context. Any active state -> TERMINATED.
; Already terminated contexts cannot be terminated again.
aegis_task_terminate_v30:
    call aegis_task_context_validate_v29
    test eax, eax
    jz .terminate_bad
    cmp qword [rdi+16], 4
    je .terminate_bad
    mov qword [rdi+16], 4
    inc qword [rdi+176]
    mov eax, 1
    ret
.terminate_bad:
    xor eax, eax
    ret

; RDI=context. EAX=state, zero means invalid descriptor.
aegis_task_get_state_v30:
    call aegis_task_context_validate_v29
    test eax, eax
    jz .state_bad
    mov rax, [rdi+16]
    ret
.state_bad:
    xor eax, eax
    ret

; END AEGIS_TASK_STATE_MANAGEMENT_V30

; AEGIS_SCHEDULER_READY_QUEUE_V31
; Circular FIFO queue: 64 task contexts.
; Descriptor:
; +0 magic, +8 head, +16 tail, +24 count
; +32 capacity, +40 enqueue count, +48 dequeue count
; +56 failure count, +64 storage pointer

; RDI=descriptor, RSI=storage, RDX=capacity
aegis_ready_queue_init_v31:
    test rdi, rdi
    jz .rq_init_bad
    test rsi, rsi
    jz .rq_init_bad
    test rdx, rdx
    jz .rq_init_bad
    cmp rdx, 64
    ja .rq_init_bad

    mov qword [rdi], 0
    mov qword [rdi+8], 0
    mov qword [rdi+16], 0
    mov qword [rdi+24], 0
    mov [rdi+32], rdx
    mov qword [rdi+40], 0
    mov qword [rdi+48], 0
    mov qword [rdi+56], 0
    mov [rdi+64], rsi

    mov rax, 0x4145475251554531
    mov [rdi], rax
    mov eax, 1
    ret

.rq_init_bad:
    xor eax, eax
    ret

; RDI=queue, RSI=context. Only READY contexts accepted.
aegis_ready_queue_push_v31:
    test rdi, rdi
    jz .rq_push_bad
    test rsi, rsi
    jz .rq_push_bad

    mov rax, 0x4145475251554531
    cmp [rdi], rax
    jne .rq_push_bad

    mov rax, 0x4145475443545839
    cmp [rsi], rax
    jne .rq_push_bad

    cmp qword [rsi+16], 1
    jne .rq_push_bad

    mov rax, [rdi+24]
    cmp rax, [rdi+32]
    jae .rq_push_bad

    mov rdx, [rdi+16]
    imul rdx, 8
    add rdx, [rdi+64]
    mov [rdx], rsi

    inc qword [rdi+16]
    mov rax, [rdi+32]
    cmp [rdi+16], rax
    jb .rq_push_tail_ok
    mov qword [rdi+16], 0

.rq_push_tail_ok:
    inc qword [rdi+24]
    inc qword [rdi+40]
    mov eax, 1
    ret

.rq_push_bad:
    test rdi, rdi
    jz .rq_push_return
    inc qword [rdi+56]
.rq_push_return:
    xor eax, eax
    ret

; RDI=queue. RAX=context, zero if empty/invalid.
aegis_ready_queue_pop_v31:
    test rdi, rdi
    jz .rq_pop_bad

    mov rax, 0x4145475251554531
    cmp [rdi], rax
    jne .rq_pop_bad

    cmp qword [rdi+24], 0
    je .rq_pop_bad

    mov rdx, [rdi+8]
    imul rdx, 8
    add rdx, [rdi+64]
    mov rax, [rdx]
    mov qword [rdx], 0

    inc qword [rdi+8]
    mov rcx, [rdi+32]
    cmp [rdi+8], rcx
    jb .rq_pop_head_ok
    mov qword [rdi+8], 0

.rq_pop_head_ok:
    dec qword [rdi+24]
    inc qword [rdi+48]
    ret

.rq_pop_bad:
    xor eax, eax
    ret

; RDI=queue. RAX=count.
aegis_ready_queue_count_v31:
    test rdi, rdi
    jz .rq_count_bad
    mov rax, 0x4145475251554531
    cmp [rdi], rax
    jne .rq_count_bad
    mov rax, [rdi+24]
    ret

.rq_count_bad:
    xor eax, eax
    ret

align 16
aegis_ready_queue_descriptor_v31:
    times 9 dq 0

aegis_ready_queue_storage_v31:
    times 64 dq 0

; END AEGIS_SCHEDULER_READY_QUEUE_V31


; ============================================================
; AEGIS_RUNTIME_HEAP_INTEGRATION_V36
; Dynamic heap and AI runtime integration
; ============================================================

aegis_ai_runtime_heap_bind_v36:
    push r12
    push r13

    lea rdi, [rel aegis_dynamic_heap_descriptor_v24]
    lea rsi, [rel aegis_dynamic_heap_storage_v24]
    mov edx, 16384
    call aegis_dynamic_heap_init_v24
    test eax, eax
    jz aegis_runtime_heap_bind_failed_v36

    lea rdi, [rel aegis_ai_runtime_descriptor_v22]
    lea rsi, [rel aegis_dynamic_heap_descriptor_v24]
    call aegis_ai_runtime_heap_bind_v25
    call aegis_threat_kernel_init

    test eax, eax
    jz aegis_runtime_heap_bind_failed_v36

    mov eax, 1
    pop r13
    pop r12
    ret

aegis_runtime_heap_bind_failed_v36:
    xor eax, eax
    pop r13
    pop r12
    ret

aegis_dynamic_heap_runtime_check_v36:
    lea rdi, [rel aegis_dynamic_heap_descriptor_v24]
    call aegis_dynamic_heap_integrity_v26
    ret


; ============================================================
; AEGIS_KERNEL_SERVICE_API_V37
; Fixed-capacity kernel service registry
; ============================================================

%define AEGIS_SERVICE_MAX_V37 16
%define AEGIS_SERVICE_SIZE_V37 32
%define AEGIS_SERVICE_MAGIC_V37 04145475352563731h

; RDI = service registry descriptor
; Returns EAX = 1 on success, 0 on failure
aegis_service_registry_init_v37:
    test rdi, rdi
    jz aegis_service_registry_init_fail_v37

    push rdi
    xor eax, eax
    mov ecx, 18
    rep stosq
    pop rdi

    mov rax, AEGIS_SERVICE_MAGIC_V37
    mov [rdi], rax
    mov qword [rdi+8], AEGIS_SERVICE_MAX_V37
    lea rax, [rel aegis_service_registry_entries_v37]
    mov [rdi+16], rax
    mov qword [rdi+24], 1
    mov eax, 1
    ret

aegis_service_registry_init_fail_v37:
    xor eax, eax
    ret

; RDI = registry, RSI = service ID, RDX = callback
; Returns EAX = 1 success, 0 failure
aegis_service_register_v37:
    test rdi, rdi
    jz aegis_service_register_fail_v37
    test rsi, rsi
    jz aegis_service_register_fail_v37
    test rdx, rdx
    jz aegis_service_register_fail_v37

    mov rax, AEGIS_SERVICE_MAGIC_V37
    cmp [rdi], rax
    jne aegis_service_register_fail_v37

    mov r8, [rdi+16]
    test r8, r8
    jz aegis_service_register_fail_v37

    xor ecx, ecx

aegis_service_register_scan_v37:
    cmp rcx, [rdi+8]
    jae aegis_service_register_fail_v37

    mov r9, rcx
    shl r9, 5
    lea r10, [r8+r9]

    cmp qword [r10], 0
    je aegis_service_register_slot_v37

    cmp [r10], rsi
    je aegis_service_register_fail_v37

    inc rcx
    jmp aegis_service_register_scan_v37

aegis_service_register_slot_v37:
    mov [r10], rsi
    mov [r10+8], rdx
    mov qword [r10+16], 1
    mov qword [r10+24], 0
    inc qword [rdi+24]
    mov eax, 1
    ret

aegis_service_register_fail_v37:
    xor eax, eax
    ret

; RDI = registry, RSI = service ID
; Returns EAX = state (0 absent, 1 registered, 2 running, 3 stopped)
aegis_service_query_v37:
    test rdi, rdi
    jz aegis_service_query_none_v37
    test rsi, rsi
    jz aegis_service_query_none_v37

    mov rax, AEGIS_SERVICE_MAGIC_V37
    cmp [rdi], rax
    jne aegis_service_query_none_v37

    mov r8, [rdi+16]
    test r8, r8
    jz aegis_service_query_none_v37

    xor ecx, ecx

aegis_service_query_scan_v37:
    cmp rcx, [rdi+8]
    jae aegis_service_query_none_v37

    mov r9, rcx
    shl r9, 5
    lea r10, [r8+r9]

    cmp [r10], rsi
    je aegis_service_query_found_v37

    inc rcx
    jmp aegis_service_query_scan_v37

aegis_service_query_found_v37:
    mov eax, [r10+16]
    ret

aegis_service_query_none_v37:
    xor eax, eax
    ret

; RDI = registry, RSI = service ID
; Registered/stopped -> running; callback is invoked.
aegis_service_start_v37:
    push r12
    push r13

    mov r12, rdi
    mov r13, rsi

    call aegis_service_query_v37
    cmp eax, 1
    jne aegis_service_start_fail_v37

    mov r8, [r12+16]
    xor ecx, ecx

aegis_service_start_scan_v37:
    cmp rcx, [r12+8]
    jae aegis_service_start_fail_v37

    mov r9, rcx
    shl r9, 5
    lea r10, [r8+r9]
    cmp [r10], r13
    je aegis_service_start_found_v37

    inc rcx
    jmp aegis_service_start_scan_v37

aegis_service_start_found_v37:
    mov rax, [r10+8]
    test rax, rax
    jz aegis_service_start_fail_v37

    push r10
    mov rdi, r13
    call rax
    pop r10

    test eax, eax
    jz aegis_service_start_fail_v37

    mov qword [r10+16], 2
    mov eax, 1
    pop r13
    pop r12
    ret

aegis_service_start_fail_v37:
    xor eax, eax
    pop r13
    pop r12
    ret

; RDI = registry, RSI = service ID
aegis_service_stop_v37:
    test rdi, rdi
    jz aegis_service_stop_fail_v37

    mov rax, AEGIS_SERVICE_MAGIC_V37
    cmp [rdi], rax
    jne aegis_service_stop_fail_v37

    mov r8, [rdi+16]
    test r8, r8
    jz aegis_service_stop_fail_v37

    xor ecx, ecx

aegis_service_stop_scan_v37:
    cmp rcx, [rdi+8]
    jae aegis_service_stop_fail_v37

    mov r9, rcx
    shl r9, 5
    lea r10, [r8+r9]

    cmp [r10], rsi
    je aegis_service_stop_found_v37

    inc rcx
    jmp aegis_service_stop_scan_v37

aegis_service_stop_found_v37:
    cmp qword [r10+16], 2
    jne aegis_service_stop_fail_v37

    mov qword [r10+16], 3
    mov eax, 1
    ret

aegis_service_stop_fail_v37:
    xor eax, eax
    ret

align 16
aegis_service_registry_v37:
    times 18 dq 0

align 16
aegis_service_registry_entries_v37:
    times (AEGIS_SERVICE_MAX_V37 * 4) dq 0


; ============================================================
; AEGIS_SERVICE_BOOT_INTEGRATION_V38
; Initialize kernel service registry during startup
; ============================================================

aegis_service_boot_init_v38:
    lea rdi, [rel aegis_service_registry_v37]
    call aegis_service_registry_init_v37
    test eax, eax
    jz aegis_service_boot_failed_v38

    mov qword [rel aegis_service_boot_status_v38], 1
    mov eax, 1
    ret

aegis_service_boot_failed_v38:
    mov qword [rel aegis_service_boot_status_v38], 0
    xor eax, eax
    ret

align 8
aegis_service_boot_status_v38:
    dq 0


; ============================================================
; ============================================================
; AEGIS_SERVICE_LIFECYCLE_V39
; Corrected lifecycle implementation
; ============================================================

%define AEGIS_SERVICE_STOPPED_V39 3
%define AEGIS_SERVICE_RUNNING_V39 2
%define AEGIS_SERVICE_REGISTERED_V39 1

; Separate callback table: one qword per service slot.
; V37 service entries remain 32 bytes each.
align 8
aegis_service_stop_callbacks_v39:
    times 16 dq 0

; RDI=registry RSI=service ID RDX=stop callback
aegis_service_bind_stop_v39:
    test rdi, rdi
    jz aegis_service_bind_stop_fail_v39
    test rsi, rsi
    jz aegis_service_bind_stop_fail_v39
    test rdx, rdx
    jz aegis_service_bind_stop_fail_v39

    mov rax, AEGIS_SERVICE_MAGIC_V37
    cmp [rdi], rax
    jne aegis_service_bind_stop_fail_v39

    mov r8, [rdi+16]
    xor ecx, ecx

aegis_service_bind_stop_scan_v39:
    cmp rcx, [rdi+8]
    jae aegis_service_bind_stop_fail_v39
    mov r9, rcx
    shl r9, 5
    lea r10, [r8+r9]
    cmp [r10], rsi
    je aegis_service_bind_stop_found_v39
    inc rcx
    jmp aegis_service_bind_stop_scan_v39

aegis_service_bind_stop_found_v39:
    lea r11, [rel aegis_service_stop_callbacks_v39]
    mov [r11+rcx*8], rdx
    mov eax, 1
    ret

aegis_service_bind_stop_fail_v39:
    xor eax, eax
    ret

; RDI=registry RSI=service ID
aegis_service_stop_ex_v39:
    push r12
    push r13
    push r14

    mov r12, rdi
    mov r13, rsi

    test r12, r12
    jz aegis_service_stop_ex_fail_v39

    mov rax, AEGIS_SERVICE_MAGIC_V37
    cmp [r12], rax
    jne aegis_service_stop_ex_fail_v39

    mov r8, [r12+16]
    xor ecx, ecx

aegis_service_stop_ex_scan_v39:
    cmp rcx, [r12+8]
    jae aegis_service_stop_ex_fail_v39
    mov r9, rcx
    shl r9, 5
    lea r10, [r8+r9]
    cmp [r10], r13
    je aegis_service_stop_ex_found_v39
    inc rcx
    jmp aegis_service_stop_ex_scan_v39

aegis_service_stop_ex_found_v39:
    cmp qword [r10+16], AEGIS_SERVICE_RUNNING_V39
    jne aegis_service_stop_ex_fail_v39

    mov r14, r10
    lea r11, [rel aegis_service_stop_callbacks_v39]
    mov rax, [r11+rcx*8]
    test rax, rax
    jz aegis_service_stop_ex_no_callback_v39

    mov rdi, r13
    call rax
    test eax, eax
    jz aegis_service_stop_ex_callback_fail_v39

aegis_service_stop_ex_no_callback_v39:
    mov qword [r14+16], AEGIS_SERVICE_STOPPED_V39
    mov eax, 1
    jmp aegis_service_stop_ex_done_v39

aegis_service_stop_ex_callback_fail_v39:
    inc qword [r14+24]
    xor eax, eax
    jmp aegis_service_stop_ex_done_v39

aegis_service_stop_ex_fail_v39:
    xor eax, eax

aegis_service_stop_ex_done_v39:
    pop r14
    pop r13
    pop r12
    ret

; RDI=registry RSI=service ID
; Stop -> STOPPED -> REGISTERED -> start
aegis_service_restart_v39:
    push r12
    push r13
    push r14

    mov r12, rdi
    mov r13, rsi

    call aegis_service_stop_ex_v39
    test eax, eax
    jz aegis_service_restart_fail_v39

    mov r8, [r12+16]
    xor ecx, ecx

aegis_service_restart_scan_v39:
    cmp rcx, [r12+8]
    jae aegis_service_restart_fail_v39

    mov r9, rcx
    shl r9, 5
    lea r14, [r8+r9]
    cmp [r14], r13
    je aegis_service_restart_found_v39

    inc rcx
    jmp aegis_service_restart_scan_v39

aegis_service_restart_found_v39:
    cmp qword [r14+16], AEGIS_SERVICE_STOPPED_V39
    jne aegis_service_restart_fail_v39

    mov qword [r14+16], AEGIS_SERVICE_REGISTERED_V39
    mov rdi, r12
    mov rsi, r13
    call aegis_service_start_v37
    jmp aegis_service_restart_done_v39

aegis_service_restart_fail_v39:
    xor eax, eax

aegis_service_restart_done_v39:
    pop r14
    pop r13
    pop r12
    ret

; ============================================================
; AEGIS_SERVICE_DIAGNOSTICS_V40
; Service state and callback diagnostics
; ============================================================

; RDI=registry RSI=service ID
; Output:
; RAX = service state
; RDX = failure count
; RCX = stop callback address
; Carry clear = success, carry set = failure

aegis_service_get_diagnostics_v40:
    push r12
    push r13

    mov r12, rdi
    mov r13, rsi

    test r12, r12
    jz aegis_service_diag_fail_v40

    mov rax, AEGIS_SERVICE_MAGIC_V37
    cmp [r12], rax
    jne aegis_service_diag_fail_v40

    mov r8, [r12+16]
    xor ecx, ecx

aegis_service_diag_scan_v40:
    cmp rcx, [r12+8]
    jae aegis_service_diag_fail_v40

    mov r9, rcx
    shl r9, 5
    lea r10, [r8+r9]

    cmp [r10], r13
    je aegis_service_diag_found_v40

    inc rcx
    jmp aegis_service_diag_scan_v40

aegis_service_diag_found_v40:
    mov rax, [r10+16]
    mov rdx, [r10+24]

    lea r11, [rel aegis_service_stop_callbacks_v39]
    mov rcx, [r11+rcx*8]

    clc
    jmp aegis_service_diag_done_v40

aegis_service_diag_fail_v40:
    xor eax, eax
    xor edx, edx
    xor ecx, ecx
    stc

aegis_service_diag_done_v40:
    pop r13
    pop r12
    ret

; ============================================================
; AEGIS_SERVICE_MANAGER_V41_V43
; V41: Kernel service registration and callbacks
; V42: Dependency ordered startup
; V43: Aggregate service status
; ============================================================

%define AEGIS_SVC_SCHEDULER_V41 1
%define AEGIS_SVC_AI_RUNTIME_V41 2
%define AEGIS_SVC_DYNAMIC_HEAP_V41 3

align 8
aegis_service_manager_status_v41:
    dq 0

; ------------------------------------------------------------
; V41 SERVICE CALLBACKS
; Callback ABI: RDI=service ID, EAX=1 success / 0 failure
; ------------------------------------------------------------

aegis_service_scheduler_start_v41:
    cmp byte [rel scheduler_task_count], 0
    je aegis_service_scheduler_fail_v41
    mov eax, 1
    ret

aegis_service_scheduler_fail_v41:
    xor eax, eax
    ret

aegis_service_ai_runtime_start_v41:
    mov rax, 04145474149525431h
    cmp [rel aegis_ai_runtime_descriptor_v22], rax
    jne aegis_service_ai_runtime_fail_v41

    cmp qword [rel aegis_ai_runtime_descriptor_v22+8], 0
    je aegis_service_ai_runtime_fail_v41

    mov eax, 1
    ret

aegis_service_ai_runtime_fail_v41:
    xor eax, eax
    ret

aegis_service_heap_start_v41:
    lea rdi, [rel aegis_dynamic_heap_descriptor_v24]
    call aegis_dynamic_heap_integrity_v26
    ret

; ------------------------------------------------------------
; V41 REGISTER SERVICES
; RDI=registry
; Registers scheduler, AI runtime and dynamic heap.
; ------------------------------------------------------------

aegis_service_register_core_v41:
    push r12
    push r13
    push r14

    mov r12, rdi
    test r12, r12
    jz aegis_service_register_core_fail_v41

    mov rdi, r12
    mov esi, AEGIS_SVC_SCHEDULER_V41
    lea rdx, [rel aegis_service_scheduler_start_v41]
    call aegis_service_register_v37
    test eax, eax
    jz aegis_service_register_core_fail_v41

    mov rdi, r12
    mov esi, AEGIS_SVC_AI_RUNTIME_V41
    lea rdx, [rel aegis_service_ai_runtime_start_v41]
    call aegis_service_register_v37
    test eax, eax
    jz aegis_service_register_core_fail_v41

    mov rdi, r12
    mov esi, AEGIS_SVC_DYNAMIC_HEAP_V41
    lea rdx, [rel aegis_service_heap_start_v41]
    call aegis_service_register_v37
    test eax, eax
    jz aegis_service_register_core_fail_v41

    mov eax, 1
    jmp aegis_service_register_core_done_v41

aegis_service_register_core_fail_v41:
    xor eax, eax

aegis_service_register_core_done_v41:
    pop r14
    pop r13
    pop r12
    ret

; ------------------------------------------------------------
; V42 DEPENDENCY ORDER
; Scheduler -> AI Runtime -> Dynamic Heap
; RDI=registry
; ------------------------------------------------------------

aegis_service_start_dependencies_v42:
    push r12
    push r13
    push r14

    mov r12, rdi
    test r12, r12
    jz aegis_service_dependencies_fail_v42

    ; First: scheduler
    mov rdi, r12
    mov esi, AEGIS_SVC_SCHEDULER_V41
    call aegis_service_start_v37
    test eax, eax
    jz aegis_service_dependencies_fail_v42

    ; Second: AI runtime requires scheduler RUNNING
    mov rdi, r12
    mov esi, AEGIS_SVC_SCHEDULER_V41
    call aegis_service_query_v37
    cmp eax, 2
    jne aegis_service_dependencies_fail_v42

    mov rdi, r12
    mov esi, AEGIS_SVC_AI_RUNTIME_V41
    call aegis_service_start_v37
    test eax, eax
    jz aegis_service_dependencies_fail_v42

    ; Third: dynamic heap requires AI runtime RUNNING
    mov rdi, r12
    mov esi, AEGIS_SVC_AI_RUNTIME_V41
    call aegis_service_query_v37
    cmp eax, 2
    jne aegis_service_dependencies_fail_v42

    mov rdi, r12
    mov esi, AEGIS_SVC_DYNAMIC_HEAP_V41
    call aegis_service_start_v37
    test eax, eax
    jz aegis_service_dependencies_fail_v42

    mov eax, 1
    jmp aegis_service_dependencies_done_v42

aegis_service_dependencies_fail_v42:
    xor eax, eax

aegis_service_dependencies_done_v42:
    pop r14
    pop r13
    pop r12
    ret

; ------------------------------------------------------------
; V43 AGGREGATE STATUS
; RDI=registry
; Output:
; RAX = running service count
; RDX = registered service count
; RCX = recorded service failure count
; ------------------------------------------------------------

aegis_service_status_all_v43:
    push r12
    push r13
    push r14

    mov r12, rdi
    xor r13d, r13d
    xor r14d, r14d

    test r12, r12
    jz aegis_service_status_invalid_v43

    mov rax, 04145475352563731h
    cmp [r12], rax
    jne aegis_service_status_invalid_v43

    mov rdi, r12
    mov esi, AEGIS_SVC_SCHEDULER_V41
    call aegis_service_query_v37
    test eax, eax
    jz aegis_service_status_ai_v43
    inc r14
    cmp eax, 2
    jne aegis_service_status_ai_v43
    inc r13

aegis_service_status_ai_v43:
    mov rdi, r12
    mov esi, AEGIS_SVC_AI_RUNTIME_V41
    call aegis_service_query_v37
    test eax, eax
    jz aegis_service_status_heap_v43
    inc r14
    cmp eax, 2
    jne aegis_service_status_heap_v43
    inc r13

aegis_service_status_heap_v43:
    mov rdi, r12
    mov esi, AEGIS_SVC_DYNAMIC_HEAP_V41
    call aegis_service_query_v37
    test eax, eax
    jz aegis_service_status_counts_v43
    inc r14
    cmp eax, 2
    jne aegis_service_status_counts_v43
    inc r13

aegis_service_status_counts_v43:
    mov r8, [r12+16]
    mov rcx, [r8+24]
    add rcx, [r8+56]
    add rcx, [r8+88]

    mov rax, r13
    mov rdx, r14
    clc
    jmp aegis_service_status_done_v43

aegis_service_status_invalid_v43:
    xor eax, eax
    xor edx, edx
    xor ecx, ecx
    stc

aegis_service_status_done_v43:
    pop r14
    pop r13
    pop r12
    ret

; ------------------------------------------------------------
; V41 BOOT MANAGER
; Called after V36 runtime heap initialization.
; ------------------------------------------------------------

aegis_service_manager_boot_v41:
    lea rdi, [rel aegis_service_registry_v37]
    call aegis_service_register_core_v41
    test eax, eax
    jz aegis_service_manager_boot_fail_v41

    lea rdi, [rel aegis_service_registry_v37]
    call aegis_service_start_dependencies_v42
    test eax, eax
    jz aegis_service_manager_boot_fail_v41

    mov qword [rel aegis_service_manager_status_v41], 1
    mov eax, 1
    ret

aegis_service_manager_boot_fail_v41:
    mov qword [rel aegis_service_manager_status_v41], 0
    xor eax, eax
    ret

; ============================================================
; AEGIS_IPC_SYNC_EVENT_V44_V46
; V44: Inter-task message queue
; V45: Atomic spinlock and semaphore
; V46: Kernel event subscription and dispatch
; ============================================================

%define AEGIS_IPC_MAGIC_V44       04145495043513434h
%define AEGIS_SEM_MAGIC_V45       041454753454D3435h
%define AEGIS_EVENT_MAGIC_V46     041454556454E3436h
%define AEGIS_IPC_CAPACITY_V44    16
%define AEGIS_EVENT_MAX_V46       16

; ------------------------------------------------------------
; V44 MESSAGE QUEUE
;
; Descriptor:
; +0 magic
; +8 capacity
; +16 head
; +24 tail
; +32 count
; +40 lock
; +48 slots pointer
;
; Message slot: 4 qwords (32 bytes)
;
; init:    RDI=descriptor RSI=slots RDX=capacity
; send:    RDI=descriptor RSI=type RDX=arg1 RCX=arg2
; receive: RDI=descriptor RSI=output(32 bytes)
; count:   RDI=descriptor -> RAX=count
; ------------------------------------------------------------

aegis_ipc_lock_v44:
    xor eax, eax
    mov edx, 1
.retry:
    lock cmpxchg qword [rdi+40], rdx
    jz .acquired
    pause
    jmp .retry
.acquired:
    ret

aegis_ipc_unlock_v44:
    mov qword [rdi+40], 0
    ret

aegis_ipc_init_v44:
    test rdi, rdi
    jz .init_fail
    test rsi, rsi
    jz .init_fail
    cmp rdx, 1
    jb .init_fail
    cmp rdx, AEGIS_IPC_CAPACITY_V44
    ja .init_fail

    mov rax, AEGIS_IPC_MAGIC_V44
    mov [rdi], rax
    mov [rdi+8], rdx
    mov qword [rdi+16], 0
    mov qword [rdi+24], 0
    mov qword [rdi+32], 0
    mov qword [rdi+40], 0
    mov [rdi+48], rsi
    mov eax, 1
    ret
.init_fail:
    xor eax, eax
    ret

aegis_ipc_send_v44:
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx

    test r12, r12
    jz .send_fail
    mov rax, AEGIS_IPC_MAGIC_V44
    cmp [r12], rax
    jne .send_fail

    mov rdi, r12
    call aegis_ipc_lock_v44

    mov rax, [r12+32]
    cmp rax, [r12+8]
    jae .send_unlock_fail

    mov rax, [r12+24]
    shl rax, 5
    add rax, [r12+48]

    mov [rax], r13
    mov [rax+8], r14
    mov [rax+16], r15
    mov qword [rax+24], 0

    inc qword [r12+32]
    inc qword [r12+24]

    mov rax, [r12+24]
    cmp rax, [r12+8]
    jb .send_success
    mov qword [r12+24], 0

.send_success:
    mov rdi, r12
    call aegis_ipc_unlock_v44
    mov eax, 1
    jmp .send_done

.send_unlock_fail:
    mov rdi, r12
    call aegis_ipc_unlock_v44
.send_fail:
    xor eax, eax
.send_done:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

aegis_ipc_receive_v44:
    push r12
    push r13
    push r14

    mov r12, rdi
    mov r13, rsi

    test r12, r12
    jz .recv_fail
    test r13, r13
    jz .recv_fail

    mov rax, AEGIS_IPC_MAGIC_V44
    cmp [r12], rax
    jne .recv_fail

    mov rdi, r12
    call aegis_ipc_lock_v44

    cmp qword [r12+32], 0
    je .recv_unlock_fail

    mov rax, [r12+16]
    shl rax, 5
    add rax, [r12+48]
    mov r14, rax

    mov rcx, 4
    xor eax, eax
.copy:
    mov rdx, [r14+rax*8]
    mov [r13+rax*8], rdx
    inc rax
    loop .copy

    dec qword [r12+32]
    inc qword [r12+16]

    mov rax, [r12+16]
    cmp rax, [r12+8]
    jb .recv_success
    mov qword [r12+16], 0

.recv_success:
    mov rdi, r12
    call aegis_ipc_unlock_v44
    mov eax, 1
    jmp .recv_done

.recv_unlock_fail:
    mov rdi, r12
    call aegis_ipc_unlock_v44
.recv_fail:
    xor eax, eax
.recv_done:
    pop r14
    pop r13
    pop r12
    ret

aegis_ipc_count_v44:
    test rdi, rdi
    jz .count_fail
    mov rax, AEGIS_IPC_MAGIC_V44
    cmp [rdi], rax
    jne .count_fail

    push rdi
    call aegis_ipc_lock_v44
    mov rax, [rdi+32]
    call aegis_ipc_unlock_v44
    pop rdi
    ret
.count_fail:
    xor eax, eax
    ret

; ------------------------------------------------------------
; V45 SPINLOCK AND SEMAPHORE
;
; Spinlock descriptor: one qword, initialized to zero.
; acquire: RDI=lock -> RAX=1
; release: RDI=lock
;
; Semaphore descriptor:
; +0 magic
; +8 current count
; +16 maximum count
; +24 lock
;
; try_wait: RDI=semaphore -> RAX=1 if acquired, else 0
; post:     RDI=semaphore -> RAX=1 if posted, else 0
; ------------------------------------------------------------

aegis_spinlock_init_v45:
    test rdi, rdi
    jz .spin_init_fail
    mov qword [rdi], 0
    mov eax, 1
    ret
.spin_init_fail:
    xor eax, eax
    ret

aegis_spinlock_acquire_v45:
    test rdi, rdi
    jz .spin_acquire_fail
    xor eax, eax
    mov edx, 1
.spin_acquire_retry:
    lock cmpxchg qword [rdi], rdx
    jz .spin_acquire_ok
    pause
    jmp .spin_acquire_retry
.spin_acquire_ok:
    mov eax, 1
    ret
.spin_acquire_fail:
    xor eax, eax
    ret

aegis_spinlock_release_v45:
    test rdi, rdi
    jz .spin_release_fail
    mov qword [rdi], 0
    mov eax, 1
    ret
.spin_release_fail:
    xor eax, eax
    ret

aegis_semaphore_init_v45:
    test rdi, rdi
    jz .sem_init_fail
    cmp rsi, rdx
    ja .sem_init_fail

    mov rax, AEGIS_SEM_MAGIC_V45
    mov [rdi], rax
    mov [rdi+8], rsi
    mov [rdi+16], rdx
    mov qword [rdi+24], 0
    mov eax, 1
    ret
.sem_init_fail:
    xor eax, eax
    ret

aegis_semaphore_try_wait_v45:
    test rdi, rdi
    jz .sem_wait_fail
    mov rax, AEGIS_SEM_MAGIC_V45
    cmp [rdi], rax
    jne .sem_wait_fail

    push r12
    mov r12, rdi
    lea rdi, [r12+24]
    call aegis_spinlock_acquire_v45

    cmp qword [r12+8], 0
    je .sem_wait_empty

    dec qword [r12+8]
    mov eax, 1
    jmp .sem_wait_unlock

.sem_wait_empty:
    xor eax, eax
.sem_wait_unlock:
    lea rdi, [r12+24]
    call aegis_spinlock_release_v45
    pop r12
    ret

.sem_wait_fail:
    xor eax, eax
    ret

aegis_semaphore_post_v45:
    test rdi, rdi
    jz .sem_post_fail
    mov rax, AEGIS_SEM_MAGIC_V45
    cmp [rdi], rax
    jne .sem_post_fail

    push r12
    mov r12, rdi
    lea rdi, [r12+24]
    call aegis_spinlock_acquire_v45

    mov rax, [r12+8]
    cmp rax, [r12+16]
    jae .sem_post_full

    inc qword [r12+8]
    mov eax, 1
    jmp .sem_post_unlock

.sem_post_full:
    xor eax, eax
.sem_post_unlock:
    lea rdi, [r12+24]
    call aegis_spinlock_release_v45
    pop r12
    ret

.sem_post_fail:
    xor eax, eax
    ret

; ------------------------------------------------------------
; V46 EVENT MANAGER
;
; Descriptor:
; +0 magic
; +8 count
; +16 subscriptions pointer
; +24 lock
;
; Subscription entry: 16 bytes
; +0 event ID
; +8 callback
;
; init:     RDI=descriptor RSI=entries
; subscribe RDI=descriptor RSI=event ID RDX=callback
; publish:  RDI=descriptor RSI=event ID RDX=payload
;
; Callback ABI: RDI=event ID RSI=payload
; ------------------------------------------------------------

aegis_event_init_v46:
    test rdi, rdi
    jz .event_init_fail
    test rsi, rsi
    jz .event_init_fail

    mov rax, AEGIS_EVENT_MAGIC_V46
    mov [rdi], rax
    mov qword [rdi+8], 0
    mov [rdi+16], rsi
    mov qword [rdi+24], 0
    mov eax, 1
    ret
.event_init_fail:
    xor eax, eax
    ret

aegis_event_subscribe_v46:
    push r12
    push r13
    push r14

    mov r12, rdi
    mov r13, rsi
    mov r14, rdx

    test r12, r12
    jz .event_sub_fail
    test r13, r13
    jz .event_sub_fail
    test r14, r14
    jz .event_sub_fail

    mov rax, AEGIS_EVENT_MAGIC_V46
    cmp [r12], rax
    jne .event_sub_fail

    lea rdi, [r12+24]
    call aegis_spinlock_acquire_v45

    mov rcx, [r12+8]
    cmp rcx, AEGIS_EVENT_MAX_V46
    jae .event_sub_unlock_fail

    mov rax, rcx
    shl rax, 4
    add rax, [r12+16]

    mov [rax], r13
    mov [rax+8], r14
    inc qword [r12+8]

    lea rdi, [r12+24]
    call aegis_spinlock_release_v45
    mov eax, 1
    jmp .event_sub_done

.event_sub_unlock_fail:
    lea rdi, [r12+24]
    call aegis_spinlock_release_v45
.event_sub_fail:
    xor eax, eax
.event_sub_done:
    pop r14
    pop r13
    pop r12
    ret

aegis_event_publish_v46:
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    xor r15d, r15d

    test r12, r12
    jz .event_pub_fail

    mov rax, AEGIS_EVENT_MAGIC_V46
    cmp [r12], rax
    jne .event_pub_fail

    ; Snapshot the current subscription count.
    ; Callbacks run without holding the registry lock.
    lea rdi, [r12+24]
    call aegis_spinlock_acquire_v45
    mov r15, [r12+8]
    lea rdi, [r12+24]
    call aegis_spinlock_release_v45

    xor ebx, ebx
.event_pub_loop:
    cmp rbx, r15
    jae .event_pub_done

    mov rax, rbx
    shl rax, 4
    add rax, [r12+16]

    cmp [rax], r13
    jne .event_pub_next

    mov rax, [rax+8]
    test rax, rax
    jz .event_pub_next

    mov rdi, r13
    mov rsi, r14
    call rax

.event_pub_next:
    inc rbx
    jmp .event_pub_loop

.event_pub_done:
    mov eax, 1
    jmp .event_pub_exit

.event_pub_fail:
    xor eax, eax
.event_pub_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; ------------------------------------------------------------
; V44-V46 STATIC STORAGE
; ------------------------------------------------------------

align 8
aegis_ipc_queue_v44:
    times 7 dq 0
aegis_ipc_slots_v44:
    times (AEGIS_IPC_CAPACITY_V44 * 4) dq 0

align 8
aegis_semaphore_v45:
    times 4 dq 0

align 8
aegis_event_manager_v46:
    times 4 dq 0
aegis_event_subscriptions_v46:
    times (AEGIS_EVENT_MAX_V46 * 2) dq 0

; ============================================================
; AEGIS_TASK_IPC_INTEGRATION_V47_V49
; V47: Per-task IPC queues
; V48: Task message send/receive
; V49: Task event notifications
; ============================================================

%define AEGIS_TASK_IPC_COUNT_V47 4
%define AEGIS_TASK_IPC_DESC_SIZE_V47 56
%define AEGIS_TASK_IPC_SLOT_SIZE_V47 512

; ------------------------------------------------------------
; V47: Initialize four independent task queues.
; Called once during kernel startup.
; ------------------------------------------------------------

aegis_task_ipc_init_v47:
    push r12
    xor r12d, r12d

.task_init_loop:
    cmp r12, AEGIS_TASK_IPC_COUNT_V47
    jae .task_init_done

    mov rax, r12
    imul rax, AEGIS_TASK_IPC_DESC_SIZE_V47
    lea rdi, [rel aegis_task_ipc_descriptors_v47]
    add rdi, rax

    mov rax, r12
    imul rax, AEGIS_TASK_IPC_SLOT_SIZE_V47
    lea rsi, [rel aegis_task_ipc_slots_v47]
    add rsi, rax

    mov edx, AEGIS_IPC_CAPACITY_V44
    call aegis_ipc_init_v44
    test eax, eax
    jz .task_init_failed

    inc r12
    jmp .task_init_loop

.task_init_done:
    mov qword [rel aegis_task_ipc_status_v47], 1
    mov eax, 1
    pop r12
    ret

.task_init_failed:
    mov qword [rel aegis_task_ipc_status_v47], 0
    xor eax, eax
    pop r12
    ret

; ------------------------------------------------------------
; V48: Send message to a task.
; RDI=target task index
; RSI=message type
; RDX=argument 1
; RCX=argument 2
; RAX=1 success, 0 failure
; ------------------------------------------------------------

aegis_task_message_send_v48:
    push r12
    push r13
    push r14
    push r15

    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .send_task_fail

    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx

    mov rax, r12
    imul rax, AEGIS_TASK_IPC_DESC_SIZE_V47
    lea rdi, [rel aegis_task_ipc_descriptors_v47]
    add rdi, rax

    mov rsi, r13
    mov rdx, r14
    mov rcx, r15
    call aegis_ipc_send_v44
    mov r15d, eax
    lea r11, [rel aegis_ipc_send_attempts_v63]
    inc qword [r11+r12*8]
    test eax, eax
    jnz .send_count_success_v63
    lea r11, [rel aegis_ipc_send_failures_v63]
    inc qword [r11+r12*8]
    jmp .send_task_return
.send_count_success_v63:
    lea r11, [rel aegis_ipc_send_success_v63]
    inc qword [r11+r12*8]

    lea r11, [rel aegis_task_ipc_wait_flags_v50]
    cmp byte [r11+r12], 1
    jne .send_task_return

    mov edi, r12d
    call task_unblock
    test eax, eax
    jz .send_task_return
    lea r11, [rel aegis_task_ipc_wake_reason_v53]
    mov byte [r11+r12], 1
    lea r11, [rel aegis_task_ipc_wait_flags_v50]
    mov byte [r11+r12], 0

.send_task_return:
    mov eax, r15d
    jmp .send_task_done

.send_task_fail:
    xor eax, eax

.send_task_done:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; ------------------------------------------------------------
; V48: Receive message for a task.
; RDI=task index
; RSI=output buffer (32 bytes)
; RAX=1 success, 0 failure
; ------------------------------------------------------------

aegis_task_message_receive_v48:
    push r12
    push r13

    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .receive_task_fail
    test rsi, rsi
    jz .receive_task_fail

    mov r12, rdi
    mov r13, rsi

    mov rax, r12
    imul rax, AEGIS_TASK_IPC_DESC_SIZE_V47
    lea rdi, [rel aegis_task_ipc_descriptors_v47]
    add rdi, rax
    mov rsi, r13

    call aegis_ipc_receive_v44
    test eax, eax
    jz .receive_task_done
    lea r11, [rel aegis_ipc_receive_success_v63]
    inc qword [r11+r12*8]
    jmp .receive_task_done

.receive_task_fail:
    xor eax, eax

.receive_task_done:
    pop r13
    pop r12
    ret

; ------------------------------------------------------------
; V49: Notify one task about an event.
; RDI=target task index
; RSI=event ID
; RDX=event payload
; ------------------------------------------------------------

aegis_task_event_notify_v49:
    push r12
    push r13
    push r14

    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .notify_fail

    mov r12, rdi
    mov r13, rsi
    mov r14, rdx

    mov rdi, r12
    mov rsi, r13
    mov rdx, r14
    xor ecx, ecx
    call aegis_task_message_send_v48
    jmp .notify_done

.notify_fail:
    xor eax, eax

.notify_done:
    pop r14
    pop r13
    pop r12
    ret

; ------------------------------------------------------------
; V49: Broadcast event to all four task queues.
; RDI=event ID
; RSI=event payload
; RAX=number of successful deliveries
; ------------------------------------------------------------

aegis_task_event_broadcast_v49:
    push rbx
    push r12
    push r13
    push r14

    mov r12, rdi
    mov r13, rsi
    xor ebx, ebx
    xor r14d, r14d

.broadcast_loop:
    cmp r14, AEGIS_TASK_IPC_COUNT_V47
    jae .broadcast_done

    mov rdi, r14
    mov rsi, r12
    mov rdx, r13
    call aegis_task_event_notify_v49

    test eax, eax
    jz .broadcast_next
    inc ebx

.broadcast_next:
    inc r14
    jmp .broadcast_loop

.broadcast_done:
    mov eax, ebx
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

align 8
aegis_task_ipc_descriptors_v47:
    times (AEGIS_TASK_IPC_COUNT_V47 * 7) dq 0

aegis_task_ipc_slots_v47:
    times (AEGIS_TASK_IPC_COUNT_V47 * AEGIS_IPC_CAPACITY_V44 * 4) dq 0

aegis_task_ipc_status_v47:
    dq 0

; ============================================================
; AEGIS TASK IPC WAIT / WAKE INTEGRATION V50-V52
; ============================================================

; V50: Block current task until its IPC queue receives a message.
; RDI = task index
; RAX = 1 message available, 0 task blocked or invalid.
; Task 0 is reserved as the scheduler fallback task.

aegis_task_wait_message_v50:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .wait_fail

    movzx eax, byte [rel scheduler_active_task]
    cmp rdi, rax
    jne .wait_fail

    test edi, edi
    jz .wait_fail

    pushfq
    cli
    push r12
    push r13

    mov r12, rdi

    ; Mark waiter before inspecting the queue.
    lea r11, [rel aegis_task_ipc_wait_flags_v50]
    mov byte [r11+r12], 1

    ; Locate this task's IPC queue descriptor.
    mov rax, r12
    imul rax, AEGIS_TASK_IPC_DESC_SIZE_V47
    lea rdi, [rel aegis_task_ipc_descriptors_v47]
    add rdi, rax
    call aegis_ipc_count_v44

    test eax, eax
    jnz .wait_message_ready

    ; Only a RUNNING task may enter BLOCKED state.
    mov rax, r12
    shl rax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax

    cmp qword [rdx], 2
    jne .wait_cancel

    mov qword [rdx], 3
    mov byte [rel scheduler_switch_pending], 1

    xor r13d, r13d
    jmp .wait_finish

.wait_message_ready:
    lea r11, [rel aegis_task_ipc_wait_flags_v50]
    mov byte [r11+r12], 0
    mov r13d, 1
    jmp .wait_finish

.wait_cancel:
    lea r11, [rel aegis_task_ipc_wait_flags_v50]
    mov byte [r11+r12], 0
    xor r13d, r13d

.wait_finish:
    mov eax, r13d
    pop r13
    pop r12
    popfq
    ret

.wait_fail:
    xor eax, eax
    ret

; V52: Explicit waiter-state query.
; RDI = task index
; RAX = 1 waiting, 0 not waiting / invalid.

aegis_task_ipc_is_waiting_v52:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .query_wait_fail

    xor eax, eax
    lea r11, [rel aegis_task_ipc_wait_flags_v50]
    cmp byte [r11+rdi], 1
    sete al
    ret

.query_wait_fail:
    xor eax, eax
    ret

align 8
aegis_task_ipc_wait_flags_v50:
    times AEGIS_TASK_IPC_COUNT_V47 db 0

; ============================================================
; AEGIS_IPC_TIMEOUT_WAKE_V53_V55
; ============================================================

; V53: Timed IPC wait.
; RDI = task index, RSI = timeout ticks (0 = infinite).
; RAX = 1 if message already available, otherwise 0.

aegis_task_wait_message_timeout_v53:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .timed_wait_invalid

    push rbx
    push r12
    push r13

    mov r12, rdi
    mov r13, rsi

    lea rbx, [rel aegis_task_ipc_wake_reason_v53]
    mov byte [rbx+r12], 0

    lea rbx, [rel aegis_task_ipc_timeout_v53]
    mov [rbx+r12*8], r13

    mov rdi, r12
    call aegis_task_wait_message_v50

    test eax, eax
    jz .timed_wait_done

    lea rbx, [rel aegis_task_ipc_timeout_v53]
    mov qword [rbx+r12*8], 0

    lea rbx, [rel aegis_task_ipc_wake_reason_v53]
    mov byte [rbx+r12], 1

.timed_wait_done:
    pop r13
    pop r12
    pop rbx
    ret

.timed_wait_invalid:
    xor eax, eax
    ret

; V54: Process wait timeouts on every scheduler tick.

aegis_task_ipc_timeout_tick_v53:
    push rbx
    push r12

    xor r12d, r12d

.timeout_scan:
    cmp r12d, AEGIS_TASK_IPC_COUNT_V47
    jae .timeout_done

    lea rbx, [rel aegis_task_ipc_wait_flags_v50]
    cmp byte [rbx+r12], 1
    jne .timeout_next

    lea rbx, [rel aegis_task_ipc_timeout_v53]
    mov rax, [rbx+r12*8]

    ; Zero means infinite wait.
    test rax, rax
    jz .timeout_next

    dec rax
    mov [rbx+r12*8], rax
    jnz .timeout_next

    ; Timeout expired: only unblock a genuinely blocked task.
    mov rax, r12
    shl rax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax

    cmp qword [rdx], 3
    jne .timeout_clear

    mov edi, r12d
    call task_unblock
    test eax, eax
    jz .timeout_next

    lea rbx, [rel aegis_task_ipc_wake_reason_v53]
    mov byte [rbx+r12], 2

.timeout_clear:
    lea rbx, [rel aegis_task_ipc_wait_flags_v50]
    mov byte [rbx+r12], 0

    lea rbx, [rel aegis_task_ipc_timeout_v53]
    mov qword [rbx+r12*8], 0

.timeout_next:
    inc r12d
    jmp .timeout_scan

.timeout_done:
    pop r12
    pop rbx
    ret

; V55: Query wake reason.
; RDI = task index. RAX: 0 none, 1 message, 2 timeout.

aegis_task_ipc_wake_reason_v55:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .wake_reason_invalid

    lea rax, [rel aegis_task_ipc_wake_reason_v53]
    movzx eax, byte [rax+rdi]
    ret

.wake_reason_invalid:
    xor eax, eax
    ret

align 8
aegis_task_ipc_timeout_v53:
    times AEGIS_TASK_IPC_COUNT_V47 dq 0

aegis_task_ipc_wake_reason_v53:
    times AEGIS_TASK_IPC_COUNT_V47 db 0


; ============================================================
; AEGIS_TASK_IPC_DIAGNOSTICS_V56_V62
; ============================================================

; V56: Return message count for a task.
; RDI = task index, RAX = queue count.

aegis_task_ipc_queue_depth_v56:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .depth_invalid
    push r12
    mov r12, rdi
    imul rax, rdi, AEGIS_TASK_IPC_DESC_SIZE_V47
    lea rdi, [rel aegis_task_ipc_descriptors_v47]
    add rdi, rax
    call aegis_ipc_count_v44
    pop r12
    ret
.depth_invalid:
    xor eax, eax
    ret

; V57: Return 1 when queue is full.
; Queue capacity = 16 messages.

aegis_task_ipc_queue_full_v57:
    call aegis_task_ipc_queue_depth_v56
    cmp eax, 16
    setae al
    movzx eax, al
    ret

; V58: Return 1 when queue is empty.

aegis_task_ipc_queue_empty_v58:
    call aegis_task_ipc_queue_depth_v56
    test eax, eax
    sete al
    movzx eax, al
    ret

; V59: Cancel a blocked IPC wait.
; RDI = task index, RAX = success.

aegis_task_ipc_cancel_wait_v59:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .cancel_invalid
    push rbx
    push r12
    mov r12, rdi

    mov rax, r12
    shl rax, 5
    lea rbx, [rel scheduler_tasks]
    add rbx, rax
    cmp qword [rbx], 3
    jne .cancel_fail

    mov edi, r12d
    call task_unblock
    test eax, eax
    jz .cancel_fail

    lea rbx, [rel aegis_task_ipc_wait_flags_v50]
    mov byte [rbx+r12], 0

    lea rbx, [rel aegis_task_ipc_timeout_v53]
    mov qword [rbx+r12*8], 0

    lea rbx, [rel aegis_task_ipc_wake_reason_v53]
    mov byte [rbx+r12], 3

    mov eax, 1
    jmp .cancel_done

.cancel_fail:
    xor eax, eax
.cancel_done:
    pop r12
    pop rbx
    ret

.cancel_invalid:
    xor eax, eax
    ret

; V60: Clear IPC wait metadata for a non-blocked task.

aegis_task_ipc_reset_state_v60:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .reset_invalid
    push rbx
    push r12
    mov r12, rdi

    mov rax, r12
    shl rax, 5
    lea rbx, [rel scheduler_tasks]
    add rbx, rax
    cmp qword [rbx], 3
    je .reset_fail

    lea rbx, [rel aegis_task_ipc_wait_flags_v50]
    mov byte [rbx+r12], 0

    lea rbx, [rel aegis_task_ipc_timeout_v53]
    mov qword [rbx+r12*8], 0

    lea rbx, [rel aegis_task_ipc_wake_reason_v53]
    mov byte [rbx+r12], 0

    mov eax, 1
    jmp .reset_done

.reset_fail:
    xor eax, eax
.reset_done:
    pop r12
    pop rbx
    ret

.reset_invalid:
    xor eax, eax
    ret

; V61: Return 1 if task has pending messages.

aegis_task_ipc_pending_v61:
    call aegis_task_ipc_queue_depth_v56
    test eax, eax
    setnz al
    movzx eax, al
    ret

; V62: IPC status bitmask.
; bit 0 = messages pending
; bit 1 = waiting
; bit 2 = timed wait configured
; bits 8..15 = wake reason

aegis_task_ipc_status_v62:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .status_invalid

    push rbx
    push r12
    push r13
    mov r12, rdi

    call aegis_task_ipc_queue_depth_v56
    xor ebx, ebx
    test eax, eax
    jz .status_waiting
    or ebx, 1

.status_waiting:
    lea r13, [rel aegis_task_ipc_wait_flags_v50]
    cmp byte [r13+r12], 1
    jne .status_timeout
    or ebx, 2

.status_timeout:
    lea r13, [rel aegis_task_ipc_timeout_v53]
    cmp qword [r13+r12*8], 0
    je .status_reason
    or ebx, 4

.status_reason:
    lea r13, [rel aegis_task_ipc_wake_reason_v53]
    movzx eax, byte [r13+r12]
    shl eax, 8
    or ebx, eax

    mov eax, ebx
    pop r13
    pop r12
    pop rbx
    ret

.status_invalid:
    xor eax, eax
    ret


; ============================================================
; AEGIS IPC METRICS AND CAPACITY MANAGEMENT V63-V72
; ============================================================

; V63: Queue capacity query.
; RDI = task index, RAX = capacity.

aegis_task_ipc_capacity_v63:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .capacity_invalid
    mov eax, 16
    ret
.capacity_invalid:
    xor eax, eax
    ret

; V64: Free queue slots.
; RDI = task index, RAX = free slots.

aegis_task_ipc_free_slots_v64:
    push rbx
    push r12
    mov r12, rdi
    call aegis_task_ipc_queue_depth_v56
    mov ebx, 16
    sub ebx, eax
    jnc .free_slots_ok
    xor ebx, ebx
.free_slots_ok:
    mov eax, ebx
    pop r12
    pop rbx
    ret

; V65: Successful sends for a task.

aegis_task_ipc_send_count_v65:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .send_count_invalid
    lea rax, [rel aegis_ipc_send_success_v63]
    mov rax, [rax+rdi*8]
    ret
.send_count_invalid:
    xor eax, eax
    ret

; V66: Successful receives for a task.

aegis_task_ipc_receive_count_v66:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .receive_count_invalid
    lea rax, [rel aegis_ipc_receive_success_v63]
    mov rax, [rax+rdi*8]
    ret
.receive_count_invalid:
    xor eax, eax
    ret

; V67: Failed send count for a task.

aegis_task_ipc_send_failures_v67:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .send_failures_invalid
    lea rax, [rel aegis_ipc_send_failures_v63]
    mov rax, [rax+rdi*8]
    ret
.send_failures_invalid:
    xor eax, eax
    ret

; V68: Reset metrics for one task.
; RDI = task index, RAX = success.

aegis_task_ipc_metrics_reset_v68:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .metrics_reset_invalid
    push rbx
    push r12
    mov r12, rdi

    lea rbx, [rel aegis_ipc_send_attempts_v63]
    mov qword [rbx+r12*8], 0
    lea rbx, [rel aegis_ipc_send_success_v63]
    mov qword [rbx+r12*8], 0
    lea rbx, [rel aegis_ipc_receive_success_v63]
    mov qword [rbx+r12*8], 0
    lea rbx, [rel aegis_ipc_send_failures_v63]
    mov qword [rbx+r12*8], 0

    mov eax, 1
    pop r12
    pop rbx
    ret

.metrics_reset_invalid:
    xor eax, eax
    ret

; V69: Write four metrics qwords to caller buffer.
; RDI = task index, RSI = output buffer.
; [0]=send attempts [1]=send success
; [2]=receive success [3]=send failures.

aegis_task_ipc_metrics_snapshot_v69:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .snapshot_invalid
    test rsi, rsi
    jz .snapshot_invalid

    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi

    lea rbx, [rel aegis_ipc_send_attempts_v63]
    mov rax, [rbx+r12*8]
    mov [r13], rax

    lea rbx, [rel aegis_ipc_send_success_v63]
    mov rax, [rbx+r12*8]
    mov [r13+8], rax

    lea rbx, [rel aegis_ipc_receive_success_v63]
    mov rax, [rbx+r12*8]
    mov [r13+16], rax

    lea rbx, [rel aegis_ipc_send_failures_v63]
    mov rax, [rbx+r12*8]
    mov [r13+24], rax

    mov eax, 1
    pop r13
    pop r12
    pop rbx
    ret

.snapshot_invalid:
    xor eax, eax
    ret

; V70: Total messages currently queued across all tasks.

aegis_task_ipc_total_queued_v70:
    push rbx
    push r12
    xor r12d, r12d
    xor ebx, ebx
.total_queue_loop:
    cmp r12d, AEGIS_TASK_IPC_COUNT_V47
    jae .total_queue_done
    mov rdi, r12
    call aegis_task_ipc_queue_depth_v56
    add rbx, rax
    inc r12d
    jmp .total_queue_loop
.total_queue_done:
    mov rax, rbx
    pop r12
    pop rbx
    ret

; V71: Task IPC health bitmask.
; bit 0: queue full
; bit 1: waiting
; bit 2: task blocked
; bit 3: timeout configured

aegis_task_ipc_health_v71:
    cmp rdi, AEGIS_TASK_IPC_COUNT_V47
    jae .health_invalid
    push rbx
    push r12
    mov r12, rdi
    xor ebx, ebx

    call aegis_task_ipc_queue_full_v57
    test eax, eax
    jz .health_wait
    or ebx, 1

.health_wait:
    lea rax, [rel aegis_task_ipc_wait_flags_v50]
    cmp byte [rax+r12], 1
    jne .health_blocked
    or ebx, 2

.health_blocked:
    mov rax, r12
    shl rax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax
    cmp qword [rdx], 3
    jne .health_timeout
    or ebx, 4

.health_timeout:
    lea rax, [rel aegis_task_ipc_timeout_v53]
    cmp qword [rax+r12*8], 0
    je .health_done
    or ebx, 8

.health_done:
    mov eax, ebx
    pop r12
    pop rbx
    ret

.health_invalid:
    xor eax, eax
    ret

; V72: Aggregate IPC metrics.
; RSI = output buffer, four qwords:
; total send attempts, successful sends,
; successful receives, failed sends.

aegis_task_ipc_global_metrics_v72:
    test rsi, rsi
    jz .global_metrics_invalid
    push rbx
    push r12
    push r13
    push r14

    mov r13, rsi
    xor r12d, r12d
    xor r14d, r14d

    mov qword [r13], 0
    mov qword [r13+8], 0
    mov qword [r13+16], 0
    mov qword [r13+24], 0

.global_metrics_loop:
    cmp r12d, AEGIS_TASK_IPC_COUNT_V47
    jae .global_metrics_done

    lea rbx, [rel aegis_ipc_send_attempts_v63]
    mov rax, [rbx+r12*8]
    add [r13], rax

    lea rbx, [rel aegis_ipc_send_success_v63]
    mov rax, [rbx+r12*8]
    add [r13+8], rax

    lea rbx, [rel aegis_ipc_receive_success_v63]
    mov rax, [rbx+r12*8]
    add [r13+16], rax

    lea rbx, [rel aegis_ipc_send_failures_v63]
    mov rax, [rbx+r12*8]
    add [r13+24], rax

    inc r12d
    jmp .global_metrics_loop

.global_metrics_done:
    mov eax, 1
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.global_metrics_invalid:
    xor eax, eax
    ret

align 8
aegis_ipc_send_attempts_v63:
    times AEGIS_TASK_IPC_COUNT_V47 dq 0
aegis_ipc_send_success_v63:
    times AEGIS_TASK_IPC_COUNT_V47 dq 0
aegis_ipc_receive_success_v63:
    times AEGIS_TASK_IPC_COUNT_V47 dq 0
aegis_ipc_send_failures_v63:
    times AEGIS_TASK_IPC_COUNT_V47 dq 0


; ============================================================
; AEGIS OS V73-V82 - PROCESS ADDRESS SPACE / VM INTEGRATION
; ============================================================

; V73: RDI=process descriptor. RAX=page-table root, 0=invalid.
aegis_process_root_get_v73:
    test rdi,rdi
    jz .bad
    mov rax,0x4145475053504338
    cmp [rdi],rax
    jne .bad
    cmp qword [rdi+40],1
    jne .bad
    mov rax,[rdi+24]
    test rax,rax
    jz .bad
    test rax,0xfff
    jnz .bad
    ret
.bad:
    xor eax,eax
    ret

; V74: RDI=process descriptor. RAX=generation.
aegis_process_generation_v74:
    test rdi,rdi
    jz .bad
    mov rax,0x4145475053504338
    cmp [rdi],rax
    jne .bad
    mov rax,[rdi+48]
    ret
.bad:
    xor eax,eax
    ret

; V75: RDI=process descriptor. RAX=access fault count.
aegis_process_fault_count_v75:
    test rdi,rdi
    jz .bad
    mov rax,0x4145475053504338
    cmp [rdi],rax
    jne .bad
    mov rax,[rdi+56]
    ret
.bad:
    xor eax,eax
    ret

; V76: RDI=process descriptor. EAX=1 if counter updated.
aegis_process_fault_record_v76:
    test rdi,rdi
    jz .bad
    mov rax,0x4145475053504338
    cmp [rdi],rax
    jne .bad
    cmp qword [rdi+56],0xffffffffffffffff
    je .bad
    inc qword [rdi+56]
    mov eax,1
    ret
.bad:
    xor eax,eax
    ret

; V77: RDI=descriptor, RSI=virtual address.
; EAX=1 if address is in range and mapped, otherwise 0.
aegis_process_page_query_v77:
    push r12
    push r13
    mov r12,rdi
    mov r13,rsi
    mov rdi,r12
    mov rsi,r13
    mov edx,1
    call aegis_process_space_check_v28
    test eax,eax
    jz .bad
    mov rdi,r13
    mov rsi,[r12+24]
    call aegis_vm_walk_v14
    test edx,edx
    jz .mapped
    cmp edx,3
    je .mapped
    cmp edx,4
    je .mapped
.bad:
    xor eax,eax
    pop r13
    pop r12
    ret
.mapped:
    mov eax,1
    pop r13
    pop r12
    ret

; V78: RDI=descriptor, RSI=virtual page, RDX=physical page,
;      RCX=flags. Requires PRESENT and USER flags.
; EAX=1 success, 0 failure.
aegis_process_map_user_page_v78:
    push r12
    push r13
    push r14
    push r15
    mov r12,rdi
    mov r13,rsi
    mov r14,rdx
    mov r15,rcx

    test r13,0xfff
    jnz .bad
    test r14,0xfff
    jnz .bad
    test r15,1
    jz .bad
    test r15,4
    jz .bad

    mov rdi,r12
    mov rsi,r13
    mov edx,4096
    call aegis_process_space_check_v28
    test eax,eax
    jz .bad

    mov rdi,r13
    mov rsi,r14
    mov rdx,r15
    mov rcx,[r12+24]
    call aegis_vm_map4k_v14
    jmp .done
.bad:
    xor eax,eax
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; V79: RDI=descriptor, RSI=virtual page.
; EAX=1 success, 0 failure.
aegis_process_unmap_page_v79:
    push r12
    push r13
    mov r12,rdi
    mov r13,rsi

    test r13,0xfff
    jnz .bad
    mov rdi,r12
    mov rsi,r13
    mov edx,4096
    call aegis_process_space_check_v28
    test eax,eax
    jz .bad

    mov rdi,r13
    mov rsi,[r12+24]
    call aegis_vm_unmap4k_v14
    jmp .done
.bad:
    xor eax,eax
.done:
    pop r13
    pop r12
    ret

; V80: RDI=descriptor, RSI=virtual page, RDX=new flags.
; EAX=1 success, 0 failure.
aegis_process_protect_page_v80:
    push r12
    push r13
    push r14
    mov r12,rdi
    mov r13,rsi
    mov r14,rdx

    test r13,0xfff
    jnz .bad
    test r14,1
    jz .bad
    test r14,4
    jz .bad

    mov rdi,r12
    mov rsi,r13
    mov edx,4096
    call aegis_process_space_check_v28
    test eax,eax
    jz .bad

    mov rdi,r13
    mov rsi,r14
    mov rdx,[r12+24]
    call aegis_vm_protect4k_v14
    jmp .done
.bad:
    xor eax,eax
.done:
    pop r14
    pop r13
    pop r12
    ret

; V81: RDI=descriptor. EAX=1 if its root is currently active.
; This is a query only; it does not switch CR3.
aegis_process_root_active_v81:
    test rdi,rdi
    jz .bad
    mov rax,0x4145475053504338
    cmp [rdi],rax
    jne .bad
    mov rax,[rdi+24]
    test rax,rax
    jz .bad
    test rax,0xfff
    jnz .bad
    mov rdx,cr3
    mov r10,0x000FFFFFFFFFF000
    and rdx,r10
    cmp rax,rdx
    jne .bad
    mov eax,1
    ret
.bad:
    xor eax,eax
    ret

; V82: RDI=descriptor. Validates descriptor, root and canonical range.
; EAX=1 valid, 0 invalid.
aegis_process_space_audit_v82:
    push r12
    mov r12,rdi
    call aegis_process_space_validate_v28
    test eax,eax
    jz .bad

    mov rax,[r12+24]
    test rax,rax
    jz .bad
    test rax,0xfff
    jnz .bad
    mov rdx,0x000FFFFFFFFFF000
    test rax,rdx
    jnz .bad

    mov rdi,[r12+8]
    call aegis_vm_canonical_v14
    test eax,eax
    jz .bad

    mov rax,[r12+8]
    add rax,[r12+16]
    jc .bad
    dec rax
    mov rdi,rax
    call aegis_vm_canonical_v14
    test eax,eax
    jz .bad

    mov eax,1
    pop r12
    ret
.bad:
    xor eax,eax
    pop r12
    ret

; END AEGIS OS V73-V82


; ============================================================
; AEGIS OS V83-V92 - PROCESS VM SAFETY AND MANAGEMENT
; ============================================================

; V83: RDI=virtual address, RSI=optional page-table root.
; RAX=raw PTE, zero on failure or absent entry.
aegis_vm_pte_query_v83:
    push r12
    mov r12,rdi
    test r12,0xfff
    jnz .bad
    mov rdi,r12
    call aegis_vm_canonical_v14
    test eax,eax
    jz .bad
    mov rdi,r12
    ; RSI retains optional root.
    call aegis_vm_walk_v14
    test edx,edx
    jnz .bad
    mov rax,[rax]
    test rax,1
    jz .bad
    pop r12
    ret
.bad:
    xor eax,eax
    pop r12
    ret

; V84: RDI=process descriptor, RSI=virtual page,
;      RDX=required PTE flags.
; EAX=1 when all requested bits are present.
aegis_process_page_permissions_v84:
    push r12
    push r13
    push r14
    mov r12,rdi
    mov r13,rsi
    mov r14,rdx

    test r13,0xfff
    jnz .bad
    test r14,r14
    jz .bad

    mov rdi,r12
    mov rsi,r13
    mov edx,4096
    call aegis_process_space_check_v28
    test eax,eax
    jz .bad

    mov rdi,r13
    mov rsi,[r12+24]
    call aegis_vm_pte_query_v83
    test rax,1
    jz .bad

    mov rdx,rax
    and rdx,r14
    cmp rdx,r14
    jne .bad

    mov eax,1
    jmp .done
.bad:
    xor eax,eax
.done:
    pop r14
    pop r13
    pop r12
    ret

; V85: RDI=process descriptor, RSI=virtual page.
; Unmap is allowed only when this process root is active.
aegis_process_unmap_active_page_v85:
    push r12
    push r13
    mov r12,rdi
    mov r13,rsi

    test r13,0xfff
    jnz .bad

    mov rdi,r12
    mov rsi,r13
    mov edx,4096
    call aegis_process_space_check_v28
    test eax,eax
    jz .bad

    mov rdi,r12
    call aegis_process_root_active_v81
    test eax,eax
    jz .bad

    mov rdi,r13
    call aegis_vm_unmap4k_v14
    jmp .done
.bad:
    xor eax,eax
.done:
    pop r13
    pop r12
    ret

; V86: RDI=descriptor. Increment generation safely.
; EAX=1 success, 0 failure.
aegis_process_generation_advance_v86:
    test rdi,rdi
    jz .bad
    mov rax,0x4145475053504338
    cmp [rdi],rax
    jne .bad
    cmp qword [rdi+40],1
    jne .bad
    cmp qword [rdi+48],0xffffffffffffffff
    je .bad
    inc qword [rdi+48]
    mov eax,1
    ret
.bad:
    xor eax,eax
    ret

; V87: RDI=descriptor. Reset fault counter.
; EAX=1 success, 0 failure.
aegis_process_fault_reset_v87:
    test rdi,rdi
    jz .bad
    mov rax,0x4145475053504338
    cmp [rdi],rax
    jne .bad
    mov qword [rdi+56],0
    mov eax,1
    ret
.bad:
    xor eax,eax
    ret

; V88: RDI=descriptor. RAX=exclusive end of process range.
; Zero indicates invalid descriptor or overflow.
aegis_process_range_end_v88:
    test rdi,rdi
    jz .bad
    mov rax,0x4145475053504338
    cmp [rdi],rax
    jne .bad
    cmp qword [rdi+40],1
    jne .bad
    mov rax,[rdi+8]
    mov rdx,[rdi+16]
    test rax,rax
    jz .bad
    test rdx,rdx
    jz .bad
    add rax,rdx
    jc .bad
    ret
.bad:
    xor eax,eax
    ret

; V89: RDI=descriptor. RAX=number of covered 4KiB pages.
aegis_process_page_count_v89:
    test rdi,rdi
    jz .bad
    mov rax,0x4145475053504338
    cmp [rdi],rax
    jne .bad
    mov rax,[rdi+16]
    test rax,rax
    jz .bad
    add rax,4095
    jc .bad
    shr rax,12
    ret
.bad:
    xor eax,eax
    ret

; V90: RDI=descriptor. Validate physical root alignment/range.
; EAX=1 valid, 0 invalid.
aegis_process_root_validate_v90:
    test rdi,rdi
    jz .bad
    mov rax,0x4145475053504338
    cmp [rdi],rax
    jne .bad
    mov rax,[rdi+24]
    test rax,rax
    jz .bad
    test rax,0xfff
    jnz .bad
    mov rdx,0x000FFFFFFFFFF000
    and rdx,rax
    cmp rdx,rax
    jne .bad
    mov eax,1
    ret
.bad:
    xor eax,eax
    ret

; V91: RDI=descriptor, RSI=fault limit.
; EAX=1 while fault count is below limit.
aegis_process_fault_limit_check_v91:
    test rdi,rdi
    jz .bad
    test rsi,rsi
    jz .bad
    mov rax,0x4145475053504338
    cmp [rdi],rax
    jne .bad
    mov rax,[rdi+56]
    cmp rax,rsi
    jae .bad
    mov eax,1
    ret
.bad:
    xor eax,eax
    ret

; V92: RDI=descriptor, RSI=output buffer (4 qwords).
; Output: base, length, root, generation.
; EAX=1 success, 0 failure.
aegis_process_snapshot_v92:
    test rdi,rdi
    jz .bad
    test rsi,rsi
    jz .bad
    mov rax,0x4145475053504338
    cmp [rdi],rax
    jne .bad

    mov rax,[rdi+8]
    mov [rsi],rax
    mov rax,[rdi+16]
    mov [rsi+8],rax
    mov rax,[rdi+24]
    mov [rsi+16],rax
    mov rax,[rdi+48]
    mov [rsi+24],rax

    mov eax,1
    ret
.bad:
    xor eax,eax
    ret

; END AEGIS OS V83-V92


; ============================================================
; AEGIS OS FINAL INTEGRATION V93-V100
; ============================================================

; V93: Scheduler snapshot
; RDI = output (5 qwords)
; [0] active task, [1] task count, [2] switch pending
; [3] system ticks, [4] scheduler quantum
aegis_scheduler_snapshot_v93:
    test rdi, rdi
    jz aegis_scheduler_snapshot_v93_bad
    mov rax, [rel scheduler_quantum_ticks]
    mov [rdi+32], rax
    movzx rax, byte [rel scheduler_active_task]
    mov [rdi], rax
    movzx rax, byte [rel scheduler_task_count]
    mov [rdi+8], rax
    movzx rax, byte [rel scheduler_switch_pending]
    mov [rdi+16], rax
    mov rax, [rel system_ticks]
    mov [rdi+24], rax
    mov eax, 1
    ret
aegis_scheduler_snapshot_v93_bad:
    xor eax, eax
    ret

; V94: Task descriptor query
; RDI = task index, RSI = output (4 qwords)
; state, saved RSP, saved RIP, quantum
aegis_task_query_v94:
    cmp edi, 4
    jae aegis_task_query_v94_bad
    test rsi, rsi
    jz aegis_task_query_v94_bad
    mov eax, edi
    shl rax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax
    mov rax, [rdx]
    mov [rsi], rax
    mov rax, [rdx+8]
    mov [rsi+8], rax
    mov rax, [rdx+16]
    mov [rsi+16], rax
    mov rax, [rdx+24]
    mov [rsi+24], rax
    mov eax, 1
    ret
aegis_task_query_v94_bad:
    xor eax, eax
    ret

; V95: Task stack bounds
; RDI = task index, RSI = output (base, end, saved RSP)
aegis_task_stack_bounds_v95:
    cmp edi, 4
    jae aegis_task_stack_bounds_v95_bad
    test rsi, rsi
    jz aegis_task_stack_bounds_v95_bad
    mov eax, edi
    shl rax, 12
    lea rdx, [rel task_stacks]
    add rdx, rax
    mov [rsi], rdx
    lea rcx, [rdx+4096]
    mov [rsi+8], rcx
    mov eax, edi
    shl rax, 5
    lea rcx, [rel scheduler_tasks]
    add rcx, rax
    mov rax, [rcx+8]
    mov [rsi+16], rax
    mov eax, 1
    ret
aegis_task_stack_bounds_v95_bad:
    xor eax, eax
    ret

; V96: Validate saved interrupt frame
; RDI = task index, EAX = 1 valid / 0 invalid
aegis_task_frame_audit_v96:
    cmp edi, 4
    jae aegis_task_frame_audit_v96_bad
    mov r8d, edi
    shl r8, 12
    lea r9, [rel task_stacks]
    add r9, r8
    lea r10, [r9+4096]
    mov eax, edi
    shl rax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax
    mov r11, [rdx+8]
    test r11, r11
    jz aegis_task_frame_audit_v96_bad
    cmp r11, r9
    jb aegis_task_frame_audit_v96_bad
    lea rcx, [r11+144]
    cmp rcx, r10
    ja aegis_task_frame_audit_v96_bad
    test r11, 7
    jnz aegis_task_frame_audit_v96_bad
    cmp qword [r11+120], 0
    je aegis_task_frame_audit_v96_bad
    cmp qword [r11+128], 8
    jne aegis_task_frame_audit_v96_bad
    test qword [r11+136], 2
    jz aegis_task_frame_audit_v96_bad
    mov eax, 1
    ret
aegis_task_frame_audit_v96_bad:
    xor eax, eax
    ret

; V97: Scheduler invariant audit
; Validates task count and active task descriptor.
aegis_scheduler_audit_v97:
    movzx eax, byte [rel scheduler_task_count]
    test eax, eax
    jz aegis_scheduler_audit_v97_bad
    cmp eax, 4
    ja aegis_scheduler_audit_v97_bad
    movzx ecx, byte [rel scheduler_active_task]
    cmp ecx, eax
    jae aegis_scheduler_audit_v97_bad
    shl ecx, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rcx
    cmp qword [rdx], 1
    jb aegis_scheduler_audit_v97_bad
    cmp qword [rdx], 4
    ja aegis_scheduler_audit_v97_bad
    mov eax, 1
    ret
aegis_scheduler_audit_v97_bad:
    xor eax, eax
    ret

; V98: Bind a validated process descriptor to a task.
; RDI = task index, RSI = process descriptor
; This records metadata; it does NOT switch CR3.
aegis_task_space_bind_v98:
    push r12
    push r13
    cmp edi, 4
    jae aegis_task_space_bind_v98_bad
    test rsi, rsi
    jz aegis_task_space_bind_v98_bad
    mov r12d, edi
    mov r13, rsi
    mov rax, 04145475053504338h
    cmp [r13], rax
    jne aegis_task_space_bind_v98_bad
    cmp qword [r13+40], 1
    jne aegis_task_space_bind_v98_bad
    mov rdi, r13
    call aegis_process_space_validate_v28
    test eax, eax
    jz aegis_task_space_bind_v98_bad
    mov rax, [r13+24]
    test rax, 0FFFh
    jnz aegis_task_space_bind_v98_bad
    test rax, rax
    jz aegis_task_space_bind_v98_bad
    mov eax, r12d
    shl rax, 3
    lea rdx, [rel aegis_task_space_bindings_v98]
    mov [rdx+rax], r13
    mov eax, 1
    pop r13
    pop r12
    ret
aegis_task_space_bind_v98_bad:
    xor eax, eax
    pop r13
    pop r12
    ret

; V99: Query task address-space binding
; RDI = task index, RSI = output (descriptor, root)
aegis_task_space_query_v99:
    cmp edi, 4
    jae aegis_task_space_query_v99_bad
    test rsi, rsi
    jz aegis_task_space_query_v99_bad
    mov eax, edi
    shl rax, 3
    lea rdx, [rel aegis_task_space_bindings_v98]
    mov rdx, [rdx+rax]
    test rdx, rdx
    jz aegis_task_space_query_v99_bad
    mov rax, 04145475053504338h
    cmp [rdx], rax
    jne aegis_task_space_query_v99_bad
    cmp qword [rdx+40], 1
    jne aegis_task_space_query_v99_bad
    mov [rsi], rdx
    mov rax, [rdx+24]
    mov [rsi+8], rax
    mov eax, 1
    ret
aegis_task_space_query_v99_bad:
    xor eax, eax
    ret

; V100: Final integrated kernel audit
; RDI = output (8 qwords)
; Reports scheduler, task frames, process bindings and system ticks.
; Does not claim hardware address-space isolation.
aegis_final_system_audit_v100:
    test rdi, rdi
    jz aegis_final_system_audit_v100_bad
    push r12
    push r13
    push r14
    mov r12, rdi
    xor r13d, r13d
    xor r14d, r14d

    call aegis_scheduler_audit_v97
    test eax, eax
    jz aegis_final_system_audit_v100_scheduler_done
    or r13d, 1
aegis_final_system_audit_v100_scheduler_done:
    movzx r14d, byte [rel scheduler_task_count]
    xor ecx, ecx
aegis_final_system_audit_v100_task_loop:
    cmp ecx, r14d
    jae aegis_final_system_audit_v100_task_done
    mov eax, ecx
    shl rax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax
    cmp qword [rdx], 0
    je aegis_final_system_audit_v100_next_task
    mov edi, ecx
    call aegis_task_frame_audit_v96
    test eax, eax
    jz aegis_final_system_audit_v100_next_task
    inc qword [r12+8]
aegis_final_system_audit_v100_next_task:
    inc ecx
    jmp aegis_final_system_audit_v100_task_loop
aegis_final_system_audit_v100_task_done:
    mov r14d, 4
    xor ecx, ecx
aegis_final_system_audit_v100_space_loop:
    cmp ecx, r14d
    jae aegis_final_system_audit_v100_space_done
    mov eax, ecx
    shl rax, 3
    lea rdx, [rel aegis_task_space_bindings_v98]
    mov rdx, [rdx+rax]
    test rdx, rdx
    jz aegis_final_system_audit_v100_space_next
    mov rax, 04145475053504338h
    cmp [rdx], rax
    jne aegis_final_system_audit_v100_space_next
    cmp qword [rdx+40], 1
    jne aegis_final_system_audit_v100_space_next
    inc qword [r12+16]
aegis_final_system_audit_v100_space_next:
    inc ecx
    jmp aegis_final_system_audit_v100_space_loop
aegis_final_system_audit_v100_space_done:
    test r13d, 1
    jz aegis_final_system_audit_v100_status_done
    mov qword [r12], 1
aegis_final_system_audit_v100_status_done:
    mov [r12+24], r13
    mov rax, [rel system_ticks]
    mov [r12+32], rax
    movzx rax, byte [rel scheduler_task_count]
    mov [r12+40], rax
    movzx rax, byte [rel scheduler_active_task]
    mov [r12+48], rax
    movzx rax, byte [rel scheduler_switch_pending]
    mov [r12+56], rax
    mov eax, 1
    pop r14
    pop r13
    pop r12
    ret
aegis_final_system_audit_v100_bad:
    xor eax, eax
    ret

align 8
aegis_task_space_bindings_v98:
    times 4 dq 0

; END AEGIS OS V100 FINAL INTEGRATION


; AEGIS_KERNEL_THREAT_ADAPTER_V1
; Native kernel ABI bootstrap.
; Statistical model linkage is intentionally deferred.
aegis_threat_kernel_init:
    push rax
    push rbx

    lea rbx, [rel aegis_threat_kernel_state]
    mov dword [rbx], 1
    mov dword [rbx+4], 8
    mov dword [rbx+8], 0
    mov dword [rbx+12], 0
    mov dword [rbx+16], 0
    mov dword [rbx+20], 0
    mov dword [rbx+24], 0
    mov dword [rbx+28], 0
    mov dword [rbx+32], 0
    mov dword [rbx+36], 0

    pop rbx
    pop rax
    ret

align 8
; AEGIS_KERNEL_THREAT_COUNTERS_V1
aegis_threat_kernel_state:
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0 ; last submitted feature mask
    dd 0 ; repeated mask count

; AEGIS_KERNEL_THREAT_QUERY_V2
; Output: EAX=initialized EBX=feature count
; ECX=decision EDX=probability ESI=feature mask
aegis_threat_kernel_query:
    push r8
    lea r8, [rel aegis_threat_kernel_state]
    mov eax, [r8]
    mov ebx, [r8+4]
    mov ecx, [r8+8]
    mov edx, [r8+12]
    mov esi, [r8+16]
    pop r8
    ret

; AEGIS_KERNEL_THREAT_RECORD_V2
; Input: EAX=decision (0..2), EBX=probability (0..10000)
; ECX=feature mask (0..255)
; Return: EAX=1 success, EAX=0 invalid
aegis_threat_kernel_record:
    cmp eax, 2
    ja .threat_record_invalid
    cmp ebx, 10000
    ja .threat_record_invalid
    cmp ecx, 255
    ja .threat_record_invalid

    push r8
    lea r8, [rel aegis_threat_kernel_state]
    ; AEGIS_KERNEL_THREAT_RESULT_VALIDATION_V1
    ; Validate all result fields before consuming a pending request.
    cmp eax, 2
    ja .threat_record_invalid
    cmp ebx, 10000
    ja .threat_record_invalid
    cmp ecx, 255
    ja .threat_record_invalid
    cmp dword [r8+28], 0
    je .threat_record_invalid
    mov [r8+8], eax
    mov [r8+12], ebx
    mov [r8+16], ecx
    dec dword [r8+28]
    ; Saturating result counter
    cmp dword [r8+24], 0FFFFFFFFh
    jae .threat_result_count_full
    inc dword [r8+24]
.threat_result_count_full:
    pop r8

    mov eax, 1
    ret

.threat_record_invalid:
    xor eax, eax
    ret


; AEGIS_KERNEL_THREAT_SUBMIT_V1
; Input: ECX = feature mask (0..255)
; Return: EAX = 1 accepted, 0 invalid
; Stores request and clears the previous result.
aegis_threat_kernel_submit:
    ; AEGIS_KERNEL_THREAT_SUBMIT_VALIDATION_V1
    cmp ecx, 255
    ja .threat_submit_mask_invalid_v13
    cmp ecx, 255
    ja .threat_submit_invalid

    push r8
    lea r8, [rel aegis_threat_kernel_state]
    mov dword [r8+8], 2
    mov dword [r8+12], 0
    mov [r8+16], ecx
    ; AEGIS_KERNEL_THREAT_REPEAT_V1
    ; Track consecutive submissions with the same feature mask.
    cmp dword [r8+32], ecx
    jne .threat_repeat_new_mask_v14
    cmp dword [r8+36], 0FFFFFFFFh
    jae .threat_repeat_done_v14
    inc dword [r8+36]
    jmp .threat_repeat_done_v14
.threat_repeat_new_mask_v14:
    mov dword [r8+32], ecx
    mov dword [r8+36], 1
.threat_repeat_done_v14:
    ; Saturating request counter
    cmp dword [r8+20], 0FFFFFFFFh
    jae .threat_request_count_full
    inc dword [r8+20]
.threat_request_count_full:
    cmp dword [r8+28], 0FFFFFFFFh
    jae .threat_pending_full
    inc dword [r8+28]
.threat_pending_full:
    pop r8

    mov eax, 1
    ret

.threat_submit_invalid:
    xor eax, eax
    ret


; AEGIS_KERNEL_THREAT_SNAPSHOT_V1
; Input: RDI = output buffer (minimum 32 bytes; final DWORD is pending request count)
; Output DWORDs: initialized, feature_count, decision,
;                probability_basis_points, feature_mask
; Return: EAX=1 success, EAX=0 invalid pointer

; AEGIS_KERNEL_THREAT_COUNTER_API_V1
; Output: EAX=request count, EBX=result count, ECX=reserved

; AEGIS_KERNEL_THREAT_RESET_V1
; Reset counters and last analysis result; preserve initialization.
; Return: EAX=1 success.
.threat_submit_mask_invalid_v13:
    xor eax, eax
    ret
aegis_threat_kernel_reset:
    push r8
    lea r8, [rel aegis_threat_kernel_state]
    mov dword [r8+8], 2
    mov dword [r8+12], 0
    mov dword [r8+16], 0
    mov dword [r8+20], 0
    mov dword [r8+24], 0
    mov dword [r8+28], 0
    ; AEGIS_KERNEL_THREAT_REPEAT_RESET_V1
    mov dword [r8+32], 0
    mov dword [r8+36], 0
    pop r8
    mov eax, 1
    ret
; AEGIS_KERNEL_THREAT_SATURATION_V1
; AEGIS_KERNEL_THREAT_PENDING_V1
aegis_threat_kernel_counters:
    push r8
    lea r8, [rel aegis_threat_kernel_state]
    mov eax, [r8+20]
    mov ebx, [r8+24]
    mov ecx, [r8+28]
    pop r8
    ret
; AEGIS_KERNEL_THREAT_API_INFO_V1
; Input:
;   RDI = output buffer
;   ESI = buffer capacity (minimum 24 bytes)
; Output on success:
;   +0  DWORD API version       = 1
;   +4  DWORD snapshot version  = 2
;   +8  DWORD snapshot size     = 44
;   +12 DWORD state size        = 40
;   +16 DWORD feature count     = 8
;   +20 DWORD maximum probability = 10000
; Return: EAX=1 success, EAX=0 invalid input.

aegis_threat_kernel_api_info:
    test rdi, rdi
    jz .threat_api_info_invalid
    cmp esi, 24
    jb .threat_api_info_invalid

    mov dword [rdi], 1
    mov dword [rdi+4], 2
    mov dword [rdi+8], 44
    mov dword [rdi+12], 40
    mov dword [rdi+16], 8
    mov dword [rdi+20], 10000

    mov eax, 1
    ret

.threat_api_info_invalid:
    xor eax, eax
    ret
aegis_threat_kernel_snapshot:
    test rdi, rdi
    jz .threat_snapshot_invalid

    ; AEGIS_KERNEL_THREAT_SNAPSHOT_GUARD_V1
    ; Input: RDI = output buffer, ESI = capacity.
    test rdi, rdi
    jz .threat_snapshot_invalid
    cmp esi, 44
    jb .threat_snapshot_invalid
    push r8
    lea r8, [rel aegis_threat_kernel_state]

    mov eax, [r8]
    mov [rdi], eax
    mov eax, [r8+4]
    mov [rdi+4], eax
    mov eax, [r8+8]
    mov [rdi+8], eax
    mov eax, [r8+12]
    mov [rdi+12], eax
    mov eax, [r8+16]
    mov [rdi+16], eax
    mov eax, [r8+20]
    mov [rdi+20], eax
    mov eax, [r8+24]
    mov [rdi+24], eax
    mov eax, [r8+28]
    mov [rdi+28], eax
    mov eax, [r8+32]
    mov [rdi+32], eax
    mov eax, [r8+36]
    mov [rdi+36], eax

    ; AEGIS_KERNEL_THREAT_SNAPSHOT_V2
    ; DWORD +40 = snapshot structure version
    mov dword [rdi+40], 2
    pop r8
    mov eax, 1
    ret

; AEGIS_KERNEL_THREAT_SNAPSHOT_STATUS_V1
.threat_snapshot_invalid:
    xor eax, eax
    ret
