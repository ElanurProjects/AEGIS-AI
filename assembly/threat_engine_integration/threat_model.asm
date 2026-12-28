BITS 64
DEFAULT REL

; AEGIS V100 - STATISTICAL THREAT INTELLIGENCE
; Stage 1: Feature schema and training record ABI
; NASM x86-64 only. No probability claims before calibration.

%define AEGIS_FEATURE_COUNT       8
%define AEGIS_RECORD_SIZE        16

; Feature indexes
%define FEAT_CREDENTIAL_REQUEST  0
%define FEAT_SUSPICIOUS_URL      1
%define FEAT_URGENCY_LANGUAGE    2
%define FEAT_MALICIOUS_PAYLOAD   3
%define FEAT_ABNORMAL_FREQUENCY  4
%define FEAT_UNAUTHORIZED_ACCESS 5
%define FEAT_NETWORK_ANOMALY     6
%define FEAT_KNOWN_BENIGN        7

; Class labels
%define CLASS_BENIGN             0
%define CLASS_MALICIOUS           1
%define CLASS_UNKNOWN             2

%define SPLIT_TRAIN              0
%define SPLIT_VALIDATION          1
%define SPLIT_TEST                2

; Training record layout
%define REC_FEATURE_MASK         0
%define REC_CLASS_LABEL          8
%define REC_SOURCE_TYPE          9
%define REC_SPLIT                10
%define REC_RESERVED             11
%define REC_SIZE                 16

; Source types
%define SOURCE_NETWORK           1
%define SOURCE_URL               2
%define SOURCE_TEXT              3
%define SOURCE_SYSTEM             4

global aegis_threat_schema_version
global aegis_threat_feature_count
global aegis_threat_record_size

section .rodata

aegis_threat_schema_version:
    db "AEGIS-THREAT-SCHEMA-V1", 0

aegis_threat_feature_count:
    dq AEGIS_FEATURE_COUNT

aegis_threat_record_size:
    dq AEGIS_RECORD_SIZE

; Feature names for diagnostics and model mapping
aegis_feature_names:
    db "CREDENTIAL_REQUEST", 0
    db "SUSPICIOUS_URL", 0
    db "URGENCY_LANGUAGE", 0
    db "MALICIOUS_PAYLOAD", 0
    db "ABNORMAL_FREQUENCY", 0
    db "UNAUTHORIZED_ACCESS", 0
    db "NETWORK_ANOMALY", 0
    db "KNOWN_BENIGN", 0

global aegis_training_sample_count
global aegis_benign_sample_count
global aegis_malicious_sample_count
section .data

; No fabricated training samples.
; Real labeled records will be added after dataset validation.
aegis_training_sample_count:
    dq 0

aegis_benign_sample_count:
    dq 0

aegis_malicious_sample_count:
    dq 0