
# AEGIS AI
## Assembly-Based Cyber Defense System

### 1. Project Overview

AEGIS AI is an Assembly-based cybersecurity analysis system.
It analyzes network traffic features and classifies suspicious
activity using processor-level operations.

The desktop interface is used for visualization.
The core analysis is performed through NASM Assembly.

### 2. Processor Architecture

- Architecture: x86-64
- Organization: CISC
- Data width: 64-bit
- Assembly: NASM
- ABI: Windows x64
- Integration: Python ctypes and DLL

### 3. CPU Components

#### Register Unit

- RCX: Packet size
- RDX: Packet rate
- R8: Failed connections
- R9: Unusual port
- RAX/EAX: Analysis output

#### ALU

The Assembly ALU performs:

- AND
- OR
- XOR
- NOT

These operations use the processor's logical instructions.

#### Control Unit

The control decision is determined by the feature mask:

- 0: NORMAL
- 1 or 2 active features: WARNING
- 3 or 4 active features: CRITICAL

#### Memory Unit

A 16-byte temporary memory model stores
four 32-bit network feature values.

#### System Bus

The software model represents:

- Address Bus
- Data Bus
- Control Bus

### 4. Threat Analysis Algorithm

The Assembly risk algorithm evaluates:

- Packet size greater than 1400: +25
- Packet rate greater than 1000: +25
- Failed connections greater than 10: +30
- Unusual port: +20

Maximum risk score: 100.

### 5. Feature Mask

Each detected condition is represented by one bit:

- Bit 0: Large packet
- Bit 1: High packet rate
- Bit 2: Failed connections
- Bit 3: Unusual port

### 6. Integrated Pipeline

1. Network feature input
2. Register input
3. Assembly analysis
4. Feature mask generation
5. Control unit decision
6. EAX output
7. Security event logging
8. Dashboard visualization

### 7. Artificial Intelligence

Isolation Forest is used as an additional anomaly detection component.

The AI component supports the Assembly-based analysis.
It does not replace the Assembly processing core.

### 8. Testing

The project includes:

- ALU tests
- Register tests
- Control unit tests
- Memory tests
- Bus tests
- Integrated pipeline tests
- Performance comparison
- System validation

### 9. Limitations

The network traffic scenarios are simulated.
The memory and bus modules are software models.
Register values displayed by the interface represent
function inputs and outputs, not physical CPU register readings.

### 10. Conclusion

AEGIS AI demonstrates how Assembly programming,
processor organization, bitwise operations, memory modeling,
control decisions and anomaly detection can be combined
in a cybersecurity analysis system.
