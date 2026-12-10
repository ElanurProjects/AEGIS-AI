BITS 64
DEFAULT REL

global aegis_encode_features
global aegis_decode_features

section .text

; RCX = eight boolean feature inputs in bits 0..7
; RDX = output pointer to QWORD feature mask
; RAX = 1 success, 0 invalid input/pointer
;
; Bit layout:
; 0 credential request
; 1 suspicious URL
; 2 urgency language
; 3 malicious payload
; 4 abnormal frequency
; 5 unauthorized access
; 6 network anomaly
; 7 known benign

aegis_encode_features:
    test rdx, rdx
    jz .encode_invalid

    cmp rcx, 0FFh
    ja .encode_invalid

    mov [rdx], rcx
    mov eax, 1
    ret

.encode_invalid:
    xor eax, eax
    ret

; RCX = feature mask
; RDX = output pointer to eight QWORD boolean values
; RAX = 1 success, 0 invalid input/pointer

aegis_decode_features:
    test rdx, rdx
    jz .decode_invalid

    cmp rcx, 0FFh
    ja .decode_invalid

    xor r8d, r8d

.decode_loop:
    cmp r8d, 8
    jae .decode_done

    xor r9d, r9d
    bt rcx, r8
    setc r9b

    mov [rdx+r8*8], r9
    inc r8d
    jmp .decode_loop

.decode_done:
    mov eax, 1
    ret

.decode_invalid:
    xor eax, eax
    ret