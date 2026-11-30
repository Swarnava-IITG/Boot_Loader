# Group 02: Instruction Memory (`imem`) & UART Boot Loader (`boot_loader`)

## 1. Overview

This package implements the **4096 × 32-bit Instruction Memory (`rtl/imem.v`)**, the **UART Boot Loader (`rtl/boot_loader.v`)**, and the **Host Serial Loader (`sw/load.py`)** for the RV16 / MIPS32 soft-core processor on the **Zynq Ultrascale** FPGA running at **50 MHz** (`20 ns` period).

The subsystem allows programs compiled into 32-bit hexadecimal machine code (`imem.hex`) to be initialized at bitstream build time via `$readmemh` or dynamically flashed at runtime over USB-UART (`115,200 baud, 8N1`) without rebuilding the Vivado bitstream.


## 2. Hardware Module Specifications

### 2.1 Instruction Memory (`rtl/imem.v`)

A $4096 \times 32$-bit ($16\text{ KB}$) synchronous Simple Dual-Port (SDP) Block RAM inferred using `(* ram_style = "block" *)` so Vivado maps storage exclusively to **4 `RAMB36E1`** primitives and **0 LUT-RAM**.

#### Parameters

| Parameter | Default | Description | 
| ----- | ----- | ----- | 
| `INIT_FILE` | `"imem.hex"` | Path to the initial 8-digit hexadecimal program image loaded via `$readmemh`. | 

#### Port Interface

| Port | Direction | Width | Description | 
| ----- | ----- | ----- | ----- | 
| `clk` | `input` | 1 | System clock (`50 MHz`). | 
| `en` | `input` | 1 | Port A read enable. When `0`, `rdata` holds its previous value. | 
| `addr` | `input` | 12 | Port A word read address (`PC[13:2]`, range `0..4095`). | 
| `rdata` | `output reg` | 32 | Port A registered instruction output (1-cycle synchronous read latency). | 
| `we` | `input` | 1 | Port B synchronous write enable (driven by `boot_loader`). | 
| `waddr` | `input` | 12 | Port B word write address (`0..4095`). | 
| `wdata` | `input` | 32 | Port B 32-bit instruction word to write. | 

### 2.2 UART Boot Loader (`rtl/boot_loader.v`)

Receives framed instruction packets over UART (`115,200 baud`, `BAUD_DIV_RESET = 434` at `50 MHz`), validates packet length and checksum, and writes 32-bit little-endian words into `imem` while holding the CPU core in reset (`core_hold = 1`).

#### Parameters

| Parameter | Default | Description | 
| ----- | ----- | ----- | 
| `TIMEOUT_CYCLES` | `26'd33554432` ($2^{25}$) | Inter-byte gap timeout inside an active frame ($\approx 0.67\text{ s}$ at `50 MHz`). Overridden to `7000` cycles in simulation (`T02-7`). | 

#### Port Interface

| Port | Direction | Width | Description | 
| ----- | ----- | ----- | ----- | 
| `clk` | `input` | 1 | System clock (`50 MHz`). | 
| `rst` | `input` | 1 | Synchronous active-high reset. | 
| `boot_sw` | `input` | 1 | Asynchronous slide switch input (`SW15` on Basys 3). `1` = Boot Mode, `0` = Run Mode. | 
| `rx` | `input` | 1 | Serial UART RX line from USB-UART bridge. | 
| `core_hold` | `output` | 1 | 2-FF synchronized `boot_sw` signal used to hold the CPU core in reset during programming. | 
| `imem_we` | `output reg` | 1 | Single-cycle write enable pulse to `imem` Port B after every 4th payload byte. | 
| `imem_waddr` | `output reg` | 12 | Target `imem` word address (`0` to `N-1`). | 
| `imem_wdata` | `output reg` | 32 | Assembled 32-bit instruction word (little-endian). | 
| `busy` | `output` | 1 | High (`1`) while actively receiving packet length, payload, or checksum (`state > S_SYNC2`). | 
| `done` | `output reg` | 1 | Asserted (`1`) upon valid checksum verification; cleared when a new valid frame starts (`0x55 0xAA`). | 
| `error` | `output reg` | 1 | Asserted (`1`) on invalid length (`N == 0` or `N > 4096`), checksum mismatch, UART framing error, or gap timeout. | 

#### UART Frame Protocol

Total frame size is $4N + 5$ **bytes** ($1 \le N \le 4096$):

| Offset | Field | Size | Encoding / Rule | 
| ----- | ----- | ----- | ----- | 
| `0` | `SYNC0` | 1 byte | `0x55` (preceding non-`0x55` bytes are ignored) | 
| `1` | `SYNC1` | 1 byte | `0xAA` (if `0x55` repeats, stays in `S_SYNC2`; any other byte resets to `S_IDLE`) | 
| `2..3` | `LEN (N)` | 2 bytes | Little-endian unsigned word count (`N[7:0]`, `N[15:8]`), valid range `1..4096` | 
| `4 .. 4N+3` | `PAYLOAD` | $4N$ bytes | $N$ instructions packed little-endian (`w[7:0]`, `w[15:8]`, `w[23:16]`, `w[31:24]`) | 
| `4N+4` | `CSUM` | 1 byte | Modulo-256 sum of all $4N$ payload bytes: $\left(\sum_{i=0}^{4N-1} \text{payload}[i]\right) \bmod 256$ | 

#### Finite State Machine (FSM)

1. **`S_IDLE` (`0`):** Waits for `0x55` while `core_hold == 1`. Resets internal word/byte counters and checksum accumulator.

2. **`S_SYNC2` (`1`):** Expects `0xAA` to begin a frame (clearing previous `done`/`error` flags). Loops on repeated `0x55`; returns to `S_IDLE` on any other byte.

3. **`S_LEN0` (`2`):** Captures `N[7:0]`.

4. **`S_LEN1` (`3`):** Captures `N[15:8]` and validates `1 <= {rx_data, N[7:0]} <= 4096`. Flags `error = 1` and aborts to `S_IDLE` if out of bounds.

5. **`S_DATA` (`4`):** Shifts incoming bytes into `word` LSB-first, accumulates `csum <= csum + rx_data`, and pulses `imem_we = 1` for 1 clock cycle on every 4th byte (`byte_count == 2'b11`).

6. **`S_CSUM` (`5`):** Compares accumulated `csum` against the received checksum byte, asserting either `done = 1` (match) or `error = 1` (mismatch), then returns to `S_IDLE`.

## 3. Host Loader Usage (`sw/load.py`)

`sw/load.py` parses an 8-digit hexadecimal program file, strips trailing `0x00000000` padding words (retaining at least 1 word), computes the little-endian payload and modulo-256 checksum, and transmits the frame over UART or dumps it to a binary file.

### Prerequisites

```
pip install pyserial

```

*(Note: `pyserial` is imported lazily only during live serial transmission; `--dry-run` works with standard Python 3 alone.)*

### Command-Line Invocation

```
# Flash a compiled hex file to the Basys 3 board over USB-UART
python3 sw/load.py /dev/ttyUSB1 prog_imem.hex --baud 115200

# Windows COM port example
python3 sw/load.py COM4 prog_imem.hex

# Dry-run mode: pack frame into a binary file without opening a serial port
python3 sw/load.py dummy prog_imem.hex --dry-run out.bin

```

### Example Output

For a 2-word program (`0x00500093`, `0x00000013`):

```
Loaded 2 words (13 bytes), checksum: 0xF6

```

Generated 13-byte frame (`xxd out.bin`):

```
55 aa 02 00 93 00 50 00 13 00 00 00 f6

```

## 4. Verification & Simulation (`T02-1` to `T02-9`)

### Running the Testbenches (`Icarus Verilog` & `Verilator`)

```
# 1. Lint RTL with Verilator (0 warnings)
verilator --lint-only -Wall -Iinclude rtl/imem.v rtl/boot_loader.v rtl/uart_rx.v

# 2. Simulate Instruction Memory (T02-1 to T02-3)
iverilog -g2005 -Wall -Iinclude -o sim_imem tb/tb_imem.v rtl/imem.v
vvp sim_imem

# 3. Simulate UART Boot Loader (T02-4 to T02-8)
iverilog -g2005 -Wall -Iinclude -o sim_bl tb/tb_boot_loader.v rtl/boot_loader.v rtl/imem.v rtl/uart_rx.v
vvp sim_bl

# 4. View Waveforms in GTKWave
gtkwave tb_boot_loader.vcd

```

### Test Case Coverage Matrix

| Test ID | Module | Scenario & Expected Behavior | Status | 
| ----- | ----- | ----- | ----- | 
| **`T02-1`** | `imem` | `$readmemh` loads initial hex words `0..15`; Port A returns data with exact 1-cycle read latency. | PASS | 
| **`T02-2`** | `imem` | Deasserting `en = 0` holds `rdata` steady across changing `addr` values. | PASS | 
| **`T02-3`** | `imem` | Port B synchronous write (`we = 1`, `waddr = 100`) updates memory and reads back cleanly on Port A. | PASS | 
| **`T02-4`** | `boot_loader` | Valid 3-word frame (`0x00500093`, `0x00A00113`, `0x002081B3`) writes 3 words little-endian and asserts `done = 1`. | PASS | 
| **`T02-5`** | `boot_loader` | Corrupted checksum byte asserts `error = 1` and keeps `done = 0`. | PASS | 
| **`T02-6`** | `boot_loader` | Leading garbage bytes (`0xFF 0x00 0x55 0x00`) before `0x55 0xAA` are ignored without corrupting frame alignment. | PASS | 
| **`T02-7a/b`** | `boot_loader` | Out-of-range lengths (`N = 0` and `N = 4097`) assert `error = 1` with `0` writes to `imem`. | PASS | 
| **`T02-7c`** | `boot_loader` | Mid-frame inter-byte stall exceeding `TIMEOUT_CYCLES` aborts to `S_IDLE` and asserts `error = 1`. | PASS | 
| **`T02-8`** | `boot_loader` | `core_hold` tracks asynchronous `boot_sw` transitions after a deterministic 2-FF clock delay. | PASS | 
| **`T02-9`** | `load.py` | `load.py --dry-run` binary output matches the `T02-4` 3-word UART byte stream byte-for-byte. | PASS | 
