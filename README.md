# OpenOSC Panel (Lazarus / Free Pascal Port)

<img width="1366" height="768" alt="image" src="https://github.com/user-attachments/assets/0f26cc9f-8ff6-47d6-badb-2bc8941caed9" />

Native Windows (`i386-win32` and `x86_64-win64`) desktop control panel for **ZOYI ZT703S / ZT706S** handheld multimeter-oscilloscopes running **OpenOSC firmware (`0.21.4+`)**, ported from [Fyfar/openosc-panel](https://github.com/Fyfar/openosc-panel) (`v0.38.0`).

## Output Binaries

- `OpenOSCPanel.exe` — prebuilt 32-bit Windows (`i386-win32`) GUI executable.
- `OpenOSCPanel64.exe` — prebuilt 64-bit Windows (`x86_64-win64`) GUI executable.

## Implemented Features

- **Transports (`src/uTransport.pas`, `src/uLink.pas`)**
  - **USB Serial (COM Port)**: Win32 `CreateFile` serial link without toggling DTR (avoids resetting OpenOSC SCPI sessions), auto-detecting ZOYI USB VID `$0483` / PID `$572A` via SetupAPI with registry `SERIALCOMM` fallback.
  - **Wi-Fi WebSocket**: WinSock2 RFC 6455 client connecting to `openosc.local` (or IP) on port `5026` (`/scpi`), sending matching `Origin: http://<host>` headers and 1024-byte WebSocket frames, plus RSSI signal monitoring (`SYST:WIRE:RSSI?`).
  - **SCPI Link Layer**: Pipelined command exchange (`IN_FLIGHT = 4`), IEEE 488.2 `#<n><len>` binary block framing, `*IDN?`/`*ESE` synchronization/resync, and safety block preventing `MMEMory:UPLoad` and `SYSTem:RECovery`.
- **Multimeter (`src/uFrameDmm.pas`, `src/uRecording.pas`, `src/uThermocouple.pas`)**: Live readout, range/hold/relative controls, NIST SRD 60 thermocouple CJC (Types B, E, J, N, R, S, T + meter-native K), chunked strip-chart recording (up to `1,800,000` samples, Ah/C integration, gap handling, CSV export, auto-save/restore via `src/uPrefs.pas`), statistics & histogram.
- **Component Pass/Fail Tester (`src/uFrameDmmTest.pas`, `src/uDmmTest.pas`)**: Resistance, diode, and capacitance binning with stability tracking (`3` consecutive samples within 20 LSD), batch statistics, and CSV export.
- **Oscilloscope (`src/uFrameScope.pas`, `src/uDsp.pas`, `src/uSrZip.pas`)**: Dual-channel trace + Peak Detect min/max envelope, roll/auto/normal/single sweep, Edge/Pulse/Runt/Slope/Video triggers, 16-metric automated + statistical measurements, Radix-2 DIT FFT spectrum viewer with peak notes/harmonic markers, XY mode, time/voltage cursors, reference CSV traces, and `.csv` / `.sr` (PulseView sigrok) / gzip deep-memory capture export.
- **Protocol Decoder (`src/uFrameScopeDecode.pas`)**: UART, RS-232, RS-485, I2C, SPI, CAN/CAN FD, and LIN configuration, live decoded event table, search/filter, and CSV export.
- **Signal Generator (`src/uFrameGen.pas`) & Bode Plotter (`src/uFrameBode.pas`)**: Model-aware frequency/amplitude limits, frequency-response sweep with phase unwrapping, bandwidth/gain-margin/phase-margin calculation, cursor readout, and CSV export.
- **Utilities (`src/uDialogs.pas`, `src/uThemes.pas`)**: Device file browser (`screenshots`, `logs`, `captures`, `decode`, `fra`), device BMP screenshot viewer, SCPI console with command history, and 4 UI themes (System, Dark, Carbon, Datasheet, Front Panel).

## Building from Source

Open `OpenOSCPanel.lpi` in **Lazarus 3.4+** (with FPC 3.2.2+ for `i386-win32`) and build, or use `lazbuild`:

```bat
lazbuild OpenOSCPanel.lpi
lazbuild --build-mode=Win64 OpenOSCPanel.lpi
```

> **Note when building under Wine on Linux**: If the project lives on a GVFS SMB path containing `:` characters (e.g. `smb-share:server=...`), copy the project to a standard Windows path such as `C:\zoyi_test` before invoking `lazbuild.exe`.

## Unit Tests

Compile and run the console unit test suite (`tests/TestRunner.lpr`) against core formatting, thermocouple, DSP, recording, pass/fail test, sigrok ZIP, SCPI parsing, gzip decompression, and mock SCPI link framing:

```bat
fpc -MObjFPC -Scghi -O1 -Fusrc -FUtests_lib tests\TestRunner.lpr
tests\TestRunner.exe
```
