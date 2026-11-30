<div align="center">

<img src="doc/images/banner.png" alt="G02 · T02 Instruction Memory and UART Boot Loader" width="100%">

<br>

<img src="https://img.shields.io/badge/tests-9%2F9%20passing-13A15A?style=for-the-badge&logo=checkmarx&logoColor=white" alt="tests 9/9 passing">
<img src="https://img.shields.io/badge/clock-50%20MHz-E8920C?style=for-the-badge" alt="50 MHz">
<img src="https://img.shields.io/badge/Magic%20DRC-0-0E9FB3?style=for-the-badge" alt="Magic DRC 0">
<img src="https://img.shields.io/badge/LVS-clean-0E9FB3?style=for-the-badge" alt="LVS clean">
<img src="https://img.shields.io/badge/antenna-0-0E9FB3?style=for-the-badge" alt="antenna 0">
<br>
<img src="https://img.shields.io/badge/Verilog-2005-6A55D6?style=flat-square" alt="Verilog 2005">
<img src="https://img.shields.io/badge/Python-3-3776AB?style=flat-square&logo=python&logoColor=white" alt="Python 3">
<img src="https://img.shields.io/badge/FPGA-Xilinx%20Vivado-B3282D?style=flat-square" alt="Vivado">
<img src="https://img.shields.io/badge/PDK-SkyWater%20SKY130-1B2B57?style=flat-square" alt="SKY130">
<img src="https://img.shields.io/badge/flow-OpenLane%202-1B2B57?style=flat-square" alt="OpenLane 2">

<br><br>

**[Files](#1-files)** · **[Ports](#2-ports)** · **[Design](#3-design)** · **[Verification](#4-verification)** · **[Synthesis](#5-synthesis)** · **[load.py](#61-loadpy-usage)** · **[ASIC layout](#63-asic-layout-sky130)** · **[Known issues](#7-known-issues)**

</div>

<br>

# G02 — T02 Instruction Memory and UART Boot Loader

| Member | Roll no. |
| :-- | :-- |
| Satwik B Biradar | 250102088 |
| Swarnava Pramanik | 250102099 |
| Bandari Vagmisree Reddy | 250102026 |
| Gowtham Krishna Katakam | 250102039 |

**Module owner for integration questions:** _‹add name›_

> [!TIP]
> **In one line:** flip **SW15 up**, run `python3 load.py COM5 prog.hex`, wait for the **done** LED, flip **SW15 down**. The core starts at `0x0000` with the new program, and no bitstream rebuild is needed.

<p align="center"><img src="doc/images/at_a_glance.png" alt="Key results at a glance" width="100%"></p>

<br>

## 1. Files

| File | What it is |
| :-- | :-- |
| [`rtl files/imem.v`](rtl%20files/imem.v) | 4096 × 32 instruction memory: synchronous fetch port A, write port B, `$readmemh` init |
| [`rtl files/boot_loader.v`](rtl%20files/boot_loader.v) | Frame FSM, 2-FF switch synchroniser, gap timeout, imem write port driver |
| [`rtl files/uart_rx.v`](rtl%20files/uart_rx.v) | Behavioural UART receiver with the same ports as T21's `uart_rx` (stand-in) |
| [`rtl files/rv16_defs.vh`](rtl%20files/rv16_defs.vh) | Shared definitions header |
| [`rtl files/tb_imem.v`](rtl%20files/tb_imem.v) | Self-checking testbench for T02-1 to T02-3 |
| [`rtl files/tb_bootloader.v`](rtl%20files/tb_bootloader.v) | Self-checking testbench for T02-4 to T02-8, with a bit-accurate UART transmitter task |
| [`rtl files/tb_imem_init.hex`](rtl%20files/tb_imem_init.hex) | Init image used by `tb_imem` |
| [`rtl files/load.py`](rtl%20files/load.py) | Host-side loader: builds the frame and sends it over the serial port |
| [`rtl files/vlsi_py_test/test_t02_9.py`](rtl%20files/vlsi_py_test/test_t02_9.py) | Python unit test for T02-9 (with its own `load.py` and `tb_imem.hex`) |
| [`gds files/boot_loader/`](gds%20files/boot_loader) | Full OpenLane 2 run of the controller: reports, metrics and logs |
| [`gds files/imem_gds/`](gds%20files/imem_gds) | imem layout, for reference |
| [`timing diagrams and other reports/`](timing%20diagrams%20and%20other%20reports) | Original Vivado waveform, utilisation, schematic and power captures |
| [`doc/images/`](doc/images) | Every figure used in this README |

<br>

## 2. Ports

All ports are implemented exactly as in the handbook.

<table>
<tr><td valign="top" width="50%">

#### `imem`

| Port | Dir | Width | Description |
| :-- | :-: | :-: | :-- |
| `clk` | in | 1 | clock |
| `en` | in | 1 | fetch read enable (from `pc_unit`) |
| `addr` | in | 12 | fetch word address |
| `rdata` | out | 32 | registered instruction word |
| `we` | in | 1 | write enable (from `boot_loader`) |
| `waddr` | in | 12 | write word address |
| `wdata` | in | 32 | write data |

**Parameter:** `INIT_FILE = "imem.hex"`

</td><td valign="top" width="50%">

#### `boot_loader`

| Port | Dir | Width | Description |
| :-- | :-: | :-: | :-- |
| `clk`, `rst` | in | 1 | clock, reset |
| `boot_sw` | in | 1 | raw switch SW15 (asynchronous) |
| `rx` | in | 1 | raw UART RX pin (asynchronous) |
| `core_hold` | out | 1 | 1 = hold the core in reset |
| `imem_we` | out | 1 | to `imem.we` |
| `imem_waddr` | out | 12 | to `imem.waddr` |
| `imem_wdata` | out | 32 | to `imem.wdata` |
| `busy` | out | 1 | a frame is being received (LED) |
| `done` | out | 1 | last frame loaded correctly (LED) |
| `error` | out | 1 | last frame failed (LED) |

**Parameter:** `TIMEOUT_CYCLES = 2**25` (≈ 0.67 s at 50 MHz)

</td></tr>
</table>

<br>

## 3. Design

<p align="center"><img src="doc/images/architecture.png" alt="System architecture" width="100%"></p>

We own the two highlighted blocks. `uart_rx` belongs to T21, and the fetch port is driven by T01's PC unit.

### 3.1 The frame

<p align="center"><img src="doc/images/frame.png" alt="The 17-byte frame of test T02-4" width="100%"></p>

`0x55 0xAA` · word count **N** (2 bytes, little-endian, 1 ≤ N ≤ 4096) · **4N** data bytes (each word little-endian) · **checksum** = sum of the data bytes mod 256.

> **Worked checksum for T02-4:** `93 + 50 + 13 + 01 + A0 + B3 + 81 + 20 = 0x2EB` → low byte **`0xEB`**

### 3.2 The state machine

<p align="center"><img src="doc/images/fsm.png" alt="boot_loader FSM" width="100%"></p>

### 3.3 Non-obvious decisions

**Dual-port memory written in the BRAM template.** `imem` has one clocked process per port and `(* ram_style = "block" *)`, so Vivado infers exactly four RAMB36 (each 4096 × 9, one byte lane per BRAM) and no LUT-RAM. A same-cycle read of an address being written returns the old word.

**Two-flip-flop synchroniser on SW15 (T02-8).** `boot_sw` is asynchronous, so it passes through two flops before reaching the FSM. A metastable first flop gets a full cycle to settle, at the cost of a two-cycle delay on `core_hold`.

**Sync pair instead of a single start byte.** A lone `0x55` can appear in noise or data. Requiring `55 AA` makes false starts rare, a repeated `55` keeps SYNC2 waiting (so `55 55 AA` still synchronises), and the timeout recovers from any false start that slips through.

**Length checked before any write.** LEN1 validates `{rx_data, N[7:0]}` directly from the incoming byte, so N = 0 or N > 4096 never reaches DATA and imem is never touched.

**Gap timeout (T02-7).** A 26-bit counter clears on every received byte and in IDLE, so idle time between frames never counts. Reaching `TIMEOUT_CYCLES` inside a frame sets `error` and returns to IDLE. The testbench overrides it to 7000 cycles.

**Word written on the fourth byte (T02-4).** On the fourth byte the loader writes `{rx_data, word[23:0]}` directly, saving a cycle, and `imem_we` pulses for exactly one cycle.

**`done` / `error` semantics.** `done` rises only on a matching checksum and clears when the next frame starts. A bad checksum still writes the words (the loader only knows at the end), but `error` tells the user not to run.

<details>
<summary><b>Show the key RTL snippets</b></summary>

```verilog
// imem.v: infer block RAM, preload from the assembler output
(* ram_style = "block" *) reg [31:0] mem [0:4095];
initial $readmemh(INIT_FILE, mem);

always @(posedge clk) if (en) rdata <= mem[addr];     // port A: fetch
always @(posedge clk) if (we) mem[waddr] <= wdata;    // port B: write
```

```verilog
// boot_loader.v: 2-FF synchroniser
s1 <= boot_sw;
s2 <= s1;
assign core_hold = s2;

// gap timeout
if (rx_valid) gap <= 0;
else          gap <= gap + 1;

// word assembly on the 4th byte
if (byte_count == 3) begin
  imem_we    <= 1;
  imem_wdata <= {rx_data, word[23:0]};   // little-endian
  count      <= count + 1;
end
```

</details>

### 3.4 The UART receiver stand-in

<p align="center"><img src="doc/images/uart_bit_timing.png" alt="UART bit timing for byte 0x93" width="100%"></p>

50 MHz ÷ 115 200 = **434 cycles per bit**. The start bit is re-checked at div/2 = 217 cycles (glitch rejection), then each bit is sampled at its centre (amber dots). A stop bit of 0 raises `frame_err`, and the loader aborts the frame.

<br>

## 4. Verification

```bash
cd "rtl files"

# T02-1 … T02-3
iverilog -g2005 -I . -o sim_imem tb_imem.v imem.v && vvp sim_imem                                    # -> PASS

# T02-4 … T02-8
cp vlsi_py_test/tb_imem.hex .
iverilog -g2005 -I . -o sim_bl tb_bootloader.v boot_loader.v uart_rx.v imem.v && vvp sim_bl          # -> PASS

# T02-9
cd vlsi_py_test && python3 test_t02_9.py                                                        # -> T02-9 PASS
```

| Test ID | What it checks | Result |
| :-- | :-- | :-: |
| **T02-1** | Init file loads; 16 reads with exactly 1-cycle latency | ✅ PASS |
| **T02-2** | `en` = 0 holds `rdata` while `addr` changes | ✅ PASS |
| **T02-3** | Port B write, read back on port A the next cycle | ✅ PASS |
| **T02-4** | 3-word frame at 434 cycles/bit: correct words, `done` = 1 | ✅ PASS |
| **T02-5** | Wrong checksum: `error` = 1, `done` = 0 | ✅ PASS |
| **T02-6** | Garbage bytes, including `55` without `AA`, are ignored | ✅ PASS |
| **T02-7** | N = 0 and N = 4097 rejected; a gap inside a frame times out | ✅ PASS |
| **T02-8** | `core_hold` follows `boot_sw` after the 2-FF delay | ✅ PASS |
| **T02-9** | `load.py --dry-run` emits the exact T02-4 frame | ✅ PASS |

Every Verilog bench was run at **three levels** in Vivado: behavioural, post-synthesis functional and post-synthesis timing. All three give the same waveforms and end in `PASS`.

### Waveform: `doc/images/G02_wave.jpg`

<p align="center"><img src="doc/images/G02_wave.jpg" alt="tb_boot_loader behavioural waveform" width="100%"></p>

This matches the task-sheet timing diagram: `busy` rises at the length bytes, `imem_we` pulses once per word, and `00500093`, `00a00113`, `002081b3` land at addresses 0, 1, 2.

| Time | Tests | What the waveform shows |
| :-- | :-- | :-- |
| 0–1.5 ms | T02-8, T02-4 | `core_hold` rises 2 cycles after `boot_sw`; three words written; `done` rises |
| 1.5–3.0 ms | T02-5 | Same frame with checksum + 1: words written, `error` rises, `done` stays low |
| 3.0–4.1 ms | T02-6 | Garbage `FF 00 55 00` ignored, one write of `78563412`, `done` |
| 4.1–5.5 ms | T02-7 | N = 0, N = 4097, then a timeout: three `error` pulses, no writes |

<details>
<summary><b>boot_loader: post-synthesis waveforms and console</b></summary>
<br>

| Post-synthesis functional | Post-synthesis timing |
| :-: | :-: |
| <img src="doc/images/bootloader_wave_postsynth_functional.jpg" alt="boot_loader post-synthesis functional"> | <img src="doc/images/bootloader_wave_postsynth_timing.jpg" alt="boot_loader post-synthesis timing"> |

<p align="center"><img src="doc/images/bootloader_console.jpg" alt="tb_boot_loader console, every check OK, PASS" width="55%"></p>

</details>

<details>
<summary><b>imem: waveforms at all three levels and console</b></summary>
<br>

<p align="center"><img src="doc/images/imem_wave_behavioural.jpg" alt="tb_imem behavioural" width="100%"><br><sub>Behavioural · <code>C0DE0000…0F</code> with 1-cycle latency · <code>60606060</code> held while <code>en</code> = 0 · <code>DEADBEEF</code> written then read · top address <code>0xFFF</code></sub></p>

| Post-synthesis functional | Post-synthesis timing |
| :-: | :-: |
| <img src="doc/images/imem_wave_postsynth_functional.jpg" alt="imem post-synthesis functional"> | <img src="doc/images/imem_wave_postsynth_timing.jpg" alt="imem post-synthesis timing"> |

<p align="center"><img src="doc/images/imem_console.jpg" alt="tb_imem console T02-1 to T02-3 ok PASS" width="80%"></p>

</details>

### 4.1 How to run T02-9

T02-9 runs the real `load.py` with `--dry-run` and checks that `out.bin` is exactly `55 AA 03 00 93 00 50 00 13 01 A0 00 B3 81 20 00 EB`. No board or serial port is needed.

```console
$ cd "rtl files/vlsi_py_test"
$ python3 test_t02_9.py
Loaded 3 words (17 bytes), checksum: 0xEB
T02-9 PASS

$ python3 -m pytest -q test_t02_9.py
1 passed

$ python3 load.py DUMMY tb_imem.hex --dry-run out.bin
$ python3 -c "print(open('out.bin','rb').read().hex(' '))"
55 aa 03 00 93 00 50 00 13 01 a0 00 b3 81 20 00 eb
```

> [!NOTE]
> To see the test catch a fault, change one digit in `tb_imem.hex` and rerun: it prints `Frame mismatch!` with the expected and actual bytes. Restore the file afterwards. On Windows, use `python` instead of `python3`.

<br>

## 5. Synthesis

**Out of context, 50 MHz, Xilinx Vivado.** Target: Zynq UltraScale+ device with 230 400 LUTs and 312 RAMB36.

| Module | LUT | FF | LUTRAM | BRAM | DSP | worst path (ns) | path description |
| :-- | --: | --: | --: | --: | --: | :-: | :-- |
| `imem` | 4 | 0 | 0 | 4 (RAMB36) | 0 | — | BRAM read to `rdata` |
| `boot_loader` + `uart_rx` | 142 | 187 | 0 | 0 | 0 | — | checksum / length compare into FSM |

The worst-path delays were not captured in our Vivado reports; see [Known issues](#7-known-issues). The ASIC run below closes at 50 MHz with +7.89 ns of worst-case setup slack.

<table>
<tr>
<td width="50%"><img src="doc/images/imem_utilisation.jpg" alt="imem utilisation table"><br><img src="doc/images/imem_utilisation_graph.jpg" alt="imem utilisation graph"><p align="center"><sub><b>imem</b>: 4 LUT, 4 BRAM, 0 LUT-RAM</sub></p></td>
<td width="50%"><img src="doc/images/bootloader_utilisation.jpg" alt="boot_loader utilisation table"><br><img src="doc/images/bootloader_utilisation_graph.jpg" alt="boot_loader utilisation graph"><p align="center"><sub><b>boot_loader</b>: 142 LUT, 187 FF</sub></p></td>
</tr>
</table>

<details>
<summary><b>Device views and post-synthesis schematics</b></summary>
<br>

| imem device view | boot_loader device view |
| :-: | :-: |
| <img src="doc/images/imem_device.jpg" alt="imem device view" width="320"> | <img src="doc/images/bootloader_device.jpg" alt="boot_loader device view" width="320"> |
| **imem schematic**: 4 × RAMB36, one byte lane each | **boot_loader schematic**: FSM state register at the centre |
| <img src="doc/images/imem_schematic.jpg" alt="imem schematic" width="360"> | <img src="doc/images/bootloader_schematic.jpg" alt="boot_loader schematic" width="330"> |

</details>

### 5.1 Power at 50 MHz

| Module | Total | Dynamic | Device static | Largest dynamic part | Junction temp. | Confidence |
| :-- | --: | --: | --: | :-- | --: | :-: |
| `imem` | 0.620 W | 0.028 W (4 %) | 0.592 W (96 %) | I/O 0.024 W (87 %), BRAM 0.003 W (10 %) | 25.6 °C | Low |
| `boot_loader` + `uart_rx` | 0.603 W | 0.011 W (2 %) | 0.592 W (98 %) | I/O 0.010 W (94 %) | 25.6 °C | Medium |

Device static power (0.592 W) belongs to the chip, not our design. Our own dynamic power is 28 mW and 11 mW, mostly in the I/O pins of a standalone module; inside the SoC those pins are internal nets.

<table>
<tr><th>imem</th><th>boot_loader</th></tr>
<tr>
<td><img src="doc/images/imem_power_50mhz.jpg" alt="imem power breakdown 50 MHz"><br><img src="doc/images/imem_power_summary_50mhz.jpg" alt="imem power summary 50 MHz"></td>
<td><img src="doc/images/bootloader_power_50mhz.jpg" alt="boot_loader power breakdown 50 MHz"><br><img src="doc/images/bootloader_power_summary_50mhz.jpg" alt="boot_loader power summary 50 MHz"></td>
</tr>
</table>

<br>

## 6. Task-specific items

### 6.1 `load.py` usage

```bash
python3 load.py <port> imem.hex [--baud 115200]      # send to the board
python3 load.py <port> imem.hex --dry-run out.bin    # write the frame to a file instead
```

| Command | What it does |
| :-- | :-- |
| `python3 load.py COM5 prog.hex` | Sends the frame through pyserial at 115 200 baud, 8N1 |
| `python3 load.py COM5 prog.hex --baud 115200` | Same, with an explicit baud rate |
| `python3 load.py X prog.hex --dry-run out.bin` | Writes the frame to `out.bin`; no serial port is opened |

`load.py` reads one 8-digit hex word per line (text after `#` or `//` is ignored), drops trailing zero words (keeping at least one), rejects more than 4096 words, and prints the word count and checksum. pyserial is imported only when a port is actually opened.

```python
payload  = b"".join(struct.pack("<I", w) for w in words)   # little-endian words
checksum = sum(payload) & 0xFF
header   = b"\x55\xAA" + struct.pack("<H", len(words))
frame    = header + payload + bytes([checksum])
```

### 6.2 Loading a program on the board

| Step | Action | What you see |
| :-: | :-- | :-- |
| 1 | Flip **SW15 up** | `core_hold` = 1, the core is held in reset |
| 2 | `python3 load.py COM5 prog.hex` | `busy` LED while the frame arrives |
| 3 | Wait | **done** LED = loaded; **error** LED = resend |
| 4 | Flip **SW15 down** | The core starts at `0x0000` with the new program |

### 6.3 ASIC layout (SKY130)

Only the controller (`boot_loader` with `uart_rx`) goes to layout, as instructed for Groups 2 and 15: as standard cells the 16 KB memory would be 131 072 flip-flops.

<p align="center"><img src="doc/images/signoff.png" alt="Sign-off: DRC 0, LVS match, antenna 0, no timing violations" width="100%"></p>

<table>
<tr>
<td width="58%"><img src="doc/images/bootloader_gds.jpg" alt="Final GDS of boot_loader in KLayout"></td>
<td width="42%" valign="top">

**Final GDS · `boot_loader`**

| | |
| :-- | :-- |
| PDK | SKY130 · `sky130_fd_sc_hd` |
| Flow | OpenLane 2 |
| Clock | 20 ns (50 MHz) |
| I/O delay | 4 ns in / out |
| Die | 164.775 × 175.495 µm |
| Die area | 28 917 µm² |
| Core area | 23 402 µm² |
| Cell area | 13 039 µm² |
| Utilisation | 55.7 % (final) |
| Cells | 1 401 · 188 flip-flops |
| Wire | 23 313 µm · 7 269 vias |
| Power | 1.174 mW |

</td>
</tr>
</table>

#### Configuration

| Setting | Value in our run |
| :-- | :-- |
| `create_clock` | `-name clk -period 20.0 [get_ports clk]` |
| Input / output delay | 4 ns |
| `FP_SIZING` | relative |
| `FP_CORE_UTIL` | 40 % |
| `PL_TARGET_DENSITY_PCT` | 55 % (handbook asks for 0.45, see [Known issues](#7-known-issues)) |

#### Timing: no violations at any of the 9 corners

| Corner | Setup worst slack | Hold worst slack | Violations |
| :-- | --: | --: | :-: |
| **Typical** · tt 25 °C 1.80 V | **+12.78 ns** | **+0.315 ns** | 0 |
| Slow · ss 100 °C 1.60 V | +7.96 ns | +0.870 ns | 0 |
| Fast · ff −40 °C 1.95 V | +13.83 ns | +0.108 ns | 0 |
| Worst of all 9 corners | +7.89 ns | +0.106 ns | 0 |

The clock tree uses 49 buffers for 188 sinks, and 109 hold-fix delay cells were inserted for the fast corner.

#### Physical sign-off

| Check | Tool | Result |
| :-- | :-- | :-- |
| DRC | Magic | ✅ 0 violations |
| DRC | KLayout (257 rules) | ✅ 0 violations |
| LVS | Netgen | ✅ Circuits match uniquely: 1 086 devices, 1 088 nets, 55 pins |
| GDS stream-out | Magic vs KLayout XOR | ✅ 0 differences over 40 layers |
| Antenna | OpenROAD | ✅ 0 nets, 0 pins |

<details open>
<summary><b>Flow reports: metrics, DRC, LVS, routing, cells</b></summary>
<br>

<p align="center"><img src="doc/images/asic_metrics.jpg" alt="OpenLane final metrics" width="100%"></p>

| DRC | LVS |
| :-: | :-: |
| <img src="doc/images/asic_drc.jpg" alt="DRC report"> | <img src="doc/images/asic_lvs.jpg" alt="LVS report"> |
| **Routing**: router DRC 327 → 69 → 61 → 0 | **Standard cells**: 188 `dfxtp_2`, 109 `dlygate4sd3_1` |
| <img src="doc/images/asic_routing.jpg" alt="Routing report"> | <img src="doc/images/asic_cells.jpg" alt="Standard cells used"> |

</details>

<details>
<summary><b>Layout renders: KLayout render of boot_loader and imem in standard cells</b></summary>
<br>

| `boot_loader` (KLayout render) | `imem` as standard cells, for reference |
| :-: | :-: |
| <img src="doc/images/bootloader_gds_render.jpg" alt="boot_loader KLayout render"> | <img src="doc/images/imem_gds.jpg" alt="imem layout in standard cells"> |
| Cell rows and power straps visible | Routing covers the whole die: every bit is a flip-flop |

</details>

<br>

## 7. Known issues

| # | Issue | Status |
| :-: | :-- | :-- |
| 1 | The ASIC run used `PL_TARGET_DENSITY_PCT = 55` instead of the specified 0.45. | Open: rerun at 45 % |
| 2 | No `Makefile` yet, so there is no `make test` target. Use the `iverilog` commands in [section 4](#4-verification). | Open |
| 3 | The Vivado worst-path delays were not captured for the synthesis table. | Open |
| 4 | In the post-synthesis timing simulation, Vivado's simulation model printed a timing-check warning on a state register during the timeout test. All self-checks still pass. | Noted |
| 5 | STA lists max-slew warnings at the slow (ss) corner only. The typical corner is clean, and there are no setup, hold or max-capacitance violations. | Noted |
| 6 | `uart_rx.v` is our behavioural stand-in until T21 delivers the final receiver. | By design |

<br>

<div align="center">

<sub>RV16 Processor Project · Group 02 · Task 02 · B.Tech Digital VLSI Circuits</sub>

</div>
