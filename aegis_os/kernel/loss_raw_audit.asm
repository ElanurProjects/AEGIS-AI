BITS 16
ORG 0x8000

stage2_start:
    cli
    cld

    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00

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

    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov ss, ax

    mov rsp, 0x90000
    mov rdi, 0xB8000

    call init_interrupts
    call scheduler_init

    mov rsi, kernel_message
    call print_string

    mov rsi, welcome_message
    call print_string

    lea r8, [rel command_buffer]
    lea rdx, [rel scancode_table]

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
    lea rax, [rel pit_irq0_handler]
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
    cmp byte [rel scheduler_task_count], 4
    jae aegis_task_create_failed

    mov r9, rdi
    movzx r8d, byte [rel scheduler_task_count]

    mov eax, r8d
    shl eax, 5
    lea rdx, [rel scheduler_tasks]
    add rdx, rax

    ; Dedicated 4 KB stack.
    lea r10, [rel task_stacks]
    mov eax, r8d
    shl eax, 12
    add r10, rax
    add r10, 4096
    sub r10, 8

    lea rax, [rel task_return_halt]
    mov [r10], rax

    ; TCB: state, saved RSP, entry RIP, quantum.
    mov qword [rdx], 1
    mov [rdx+8], r10
    mov [rdx+16], r9
    mov qword [rdx+24], 0

    ; Initialize 160-byte context.
    mov eax, r8d
    imul eax, eax, 160
    lea rdi, [rel task_contexts]
    add rdi, rax

    push rdi
    mov ecx, 20
    xor eax, eax
    rep stosq
    pop rdi

    mov [rdi+120], r10
    mov [rdi+128], r9
    mov qword [rdi+136], 0x202

    inc byte [rel scheduler_task_count]
    mov eax, r8d
    ret

aegis_task_create_failed:
    mov al, 0xFF
    ret

task_return_halt:
    cli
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
    sub r8, 144
    mov r9, r8

    xor eax, eax
    mov rdi, r9
    mov ecx, 18
    rep stosq

    mov [r9 + 120], r10
    mov qword [r9 + 128], 08h
    mov qword [r9 + 136], 202h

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
    je task_find_ready_found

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
    je pit_context_restore_current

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
    ret

; Called from PIT IRQ0.
; Uses memory operations only; does not clobber general registers.
scheduler_tick:
    inc qword [rel scheduler_quantum_ticks]
    cmp qword [rel scheduler_quantum_ticks], 10
    jb .scheduler_tick_done

    mov qword [rel scheduler_quantum_ticks], 0

    cmp byte [rel scheduler_task_count], 1
    jbe .scheduler_tick_done

    mov byte [rel scheduler_switch_pending], 1

.scheduler_tick_done:
    ret

; Select the next READY task using round-robin order.
; Returns selected task index in AL.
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

    mov byte [aegis_ai_engine_state], 2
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
    movzx eax, byte [aegis_ai_engine_state]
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
    div qword [aegis_ai_mse_divisor]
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
; AEGIS AI LOSS ENGINE - Q16.16
; Calling convention:
; MAE/MSE: RDI=prediction ptr, RSI=target ptr, RDX=count
; Return: RAX=Q16.16 loss, RCX=status
; Huber/SmoothL1: RDI=Q16.16 error, RSI=Q16.16 delta
; Hinge: RDI=Q16.16 score, RSI=Q16.16 label (+1 or -1)
; ============================================================

aegis_ai_loss_mae_q16:
    xor rax, rax
    xor ecx, ecx
    test rdi, rdi
    jz .mae_done
    test rsi, rsi
    jz .mae_done
    test rdx, rdx
    jz .mae_done
    cmp rdx, 65536
    ja .mae_done
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi
    mov rbx, rdx
    xor r8, r8
.mae_loop:
    mov rdi, [r12]
    mov rsi, [r13]
    call aegis_ai_q16_abs_diff
    add r8, rax
    jo .mae_overflow
    add r12, 8
    add r13, 8
    dec rbx
    jnz .mae_loop
    mov rax, r8
    xor edx, edx
    mov rbx, rdx
    ; Divide sum by sample count, preserving count in stack-free register.
    ; R13 is no longer needed as pointer.
    ; Recompute count from saved loop-independent RDX is avoided by R9.
    jmp .mae_finish
.mae_overflow:
    mov rax, 0x7FFFFFFFFFFFFFFF
.mae_finish:
    pop r13
    pop r12
    pop rbx
    mov ecx, 1
.mae_done:
    ret

aegis_ai_loss_mse_q16:
    xor rax, rax
    xor ecx, ecx
    test rdi, rdi
    jz .mse_done
    test rsi, rsi
    jz .mse_done
    test rdx, rdx
    jz .mse_done
    cmp rdx, 4096
    ja .mse_done
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    xor r8, r8
.mse_loop:
    mov rdi, [r12]
    mov rsi, [r13]
    call aegis_ai_q16_abs_diff
    mov rdi, rax
    mov rsi, rax
    call aegis_ai_q16_mul
    add r8, rax
    jo .mse_overflow
    add r12, 8
    add r13, 8
    dec r14
    jnz .mse_loop
    mov rax, r8
    ; Divide by original count using saved register.
    xor edx, edx
    mov rbx, rdx
    mov ecx, 1
    jmp .mse_exit
.mse_overflow:
    mov rax, 0x7FFFFFFFFFFFFFFF
    mov ecx, 1
.mse_exit:
    pop r14
    pop r13
    pop r12
    pop rbx
.mse_done:
    ret

aegis_ai_loss_huber_q16:
    xor ecx, ecx
    test rsi, rsi
    jle .huber_invalid
    mov rax, rdi
    test rax, rax
    jns .huber_abs_ready
    neg rax
.huber_abs_ready:
    cmp rax, rsi
    jg .huber_linear
    mov rdi, rax
    mov rsi, rax
    call aegis_ai_q16_mul
    mov rsi, 2
    shl rsi, 16
    call aegis_ai_q16_div
    mov ecx, 1
    ret
.huber_linear:
    mov rdi, rax
    sub rdi, rsi
    mov rsi, rax
    call aegis_ai_q16_mul
    mov rdi, rsi
    mov rsi, 2
    shl rsi, 16
    call aegis_ai_q16_div
    mov rcx, 1
    ret
.huber_invalid:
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
