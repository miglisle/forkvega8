# Fork Vega 8 | 2.1 English

Windows x64 launcher for VIctory with AMD integrated graphics presets, shader preparation and runtime diagnostics.

## Getting started

Download the Windows ZIP from Releases and extract the entire folder. Run ForkVega8.exe and select your own game executable. No game files, personal profiles or chapter saves are included. Leave Story chapters on Original unless you have prepared separate saves.

Use Advanced to select the runtime. Base is the compatibility option. Zen 3, Lab, Draw, Draw PGO and Return target Zen 3 and may not work on older CPUs. Return includes experimental UMA texture reuse. Performance and stability depend on the scene and hardware.

F3 toggles the performance panel. Numpad 0 opens the graphics menu. F7 opens the optional offline trainer. Back up your saves before using mods. Automatic trainer update checks are disabled.

## Development

The launcher uses Windows PowerShell, WinForms and a C# bootstrap. The runtime is Rust. Build the bootstrap with launcher/build.ps1. From source/ run cargo build --release -p victory for a standard build, and dotnet build rx580/modmenu/modmenu.csproj -c Release for the overlay. Build trainer/shvi/adapter.cpp with MSVC x64 using cl /LD /MT /EHsc adapter.cpp /Fe:shvi_core.dll. External trainer binaries, SDK binaries, compiled shaders and PGO training profiles are not in this source tree. Use the Windows release for a ready-to-run build.

## Issues

Include CPU, GPU, RAM, Windows version, driver version, runtime mode, steps to reproduce and a short sanitized log excerpt. Never upload saves or personal paths.
