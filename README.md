# Fork Vega 8

**v2.2.2 Memory Preview** · Windows x64 · AMD Zen 3

[Download for Windows](https://github.com/miglisle/forkvega8/releases/tag/v2.2.2-memory-preview) · [Report a bug](https://github.com/miglisle/forkvega8/issues) · [Build from source](#building-from-source)

I started Fork Vega 8 on a Ryzen 7 5825U laptop with Radeon Vega 8 graphics and 16 GB of shared memory. I wanted to try different VIctory settings and find out why a session slowed down without digging through a log every time.

The launcher lets you change graphics settings, prepare shaders and compare recent sessions. It runs the bundled Return runtime directly.

![Display settings in Fork Vega 8 v2.2, with the output resolution selector open](images/display.png)

## About this preview

This release adds **320 MB** to Performance → GPU buffer copies and **3 threads** to Advanced → Parallel comparison. Both are optional. The runtime is unchanged from 2.2.1.

### Try the 320 MB setup

Save your current profile first. Set translation, recording and copy threads to 8, 6 and 3 respectively. Choose 320 MB for GPU buffer copies. In Advanced, select 3 for Parallel comparison, enable the AVX2 comparison test and keep Batch comparison enabled. Append these two entries to Extra variables, keeping any existing settings.

```text
VICTORY_SIMD_COPYBACK=1
VICTORY_LAND_COALESCE=1
```

Restart the game. If memory pressure increases or the game closes, restore the previous profile and remove the two entries.

In a stationary scene on a Ryzen 7 5825U with Vega 8 and 16 GB RAM, the previous configuration averaged 5.06 FPS. The 320 MB setup averaged 6.99 and 7.15 FPS in two short runs. Peak sampled GPU memory increased from 5,203 to 5,501 MiB. Both runs used 1280×720 output, 0.5 render scale and the same save. These averages use eight logged intervals per run.

A separate instrumented test recorded 6.77 FPS overall and a 3.27 FPS 1% low across 723 frames with the 320 MB setup. Frame times still vary. Stable 10 FPS has not been achieved.

### Memory and input features

- The runtime checks the Windows GPU budget on integrated graphics. It can retire idle texture blocks earlier when all their occupants qualify. Referenced textures and render targets stay protected.
- CPU comparisons can share results for aligned ranges within the same submission and snapshot.
- With keyboard and mouse and Short taps enabled, the input thread requests a 4 ms polling interval. A tap expires when delivered or after 420 ms. Frame time still affects response.
- Below 768 MiB of free RAM, speculative texture requests can reuse staging space but cannot grow it. Direct draw requests are exempt from this reserve.

To isolate a change, set one variable at a time in Advanced and restart the game. Use `VICTORY_FV_TEXTURE_STREAM=0`, `VICTORY_FV_RAM_GUARD=0`, `VICTORY_FV_SHARE_SCANS=0` or `VICTORY_STAGING_RAM_RESERVE_MB=0`.

## First run

1. Download **ForkVega8-v2.2.2-Memory-Preview-Windows-x64.zip** from Releases. Extract the whole folder somewhere you can write to.
2. Run `ForkVega8.exe`. Keep the `app` folder next to it.
3. Select your own game executable. Open **EZ Setup** and choose a profile. Try **Vega 8 Stable** first on integrated graphics.
4. Under **Game → Prepare shaders**, choose **Used only** for a shorter first pass. Click **Prepare shaders** to watch progress, or press **Play** to prepare and launch in one go.

The Windows package targets Zen 3 (`znver3`). Older CPUs may lack instructions the runtime uses. The graphics menu uses the .NET 8 Desktop Runtime for Windows x64.

Game files and saves are not included. Leave the story selection on **Original** to use your normal progress. Back up your saves before trying a trainer or a chapter save.

## Finding a setting that helps

**Display → Output resolution** changes the game window. **3D scale** changes the resolution used to render the scene. If the window gets smaller but frame times barely move, check **Diagnostics** before lowering more settings.

| Profiles | Performance |
| --- | --- |
| [![Profile presets and custom profiles](images/profile.png)](images/profile.png) | [![Translation, recording and copy threads](images/performance.png)](images/performance.png) |
| Save your current settings under **My profiles** before trying another preset. | Change one thread count at a time and replay the same stretch of road. |

For an honest comparison, load the same save and keep the camera in the same place. A log from a quiet beach and one from a busy intersection tell you very little about a settings change.

### Reading a session report

Open **Diagnostics → History** to pick one of the last 20 sessions. **Copy report** puts the summary on the clipboard.

- **Frame time** is in milliseconds. Lower is better. At 5 FPS each frame takes about 200 ms.
- **CPU preparation** and **Copy back** help explain where the runtime spends time. The stages can overlap, so don't add the numbers together.
- **Peak VRAM** and **Over budget** come from memory samples, when available. On an integrated GPU, video memory shares system RAM. Don't add those two figures together.

The report reads the last 6 MiB of the log. Medians use up to 40 samples. A spike earlier in the session may fall outside that window.

## Keyboard shortcuts

| Key | Action |
| --- | --- |
| F3 | Performance panel |
| F11 | Toggle borderless full screen |
| Numpad 0 | Graphics menu, when enabled |
| F7 | Optional offline trainer |

## Earlier changes in 2.2

- A failed shader pass no longer shows **Shaders ready**. Switching from **Used only** to **All** starts a new pass on the next launch.
- Stopping shader preparation targets the process started by this launcher.
- Session history includes memory peaks, over-budget samples and a copyable report. The median calculation now handles even sample counts correctly.

**All** covers the pipelines known to the runtime. New scenes can still trigger shader compilation. The launcher remembers a successful preparation while it stays open.

## Reporting a problem

[Open an issue](https://github.com/miglisle/forkvega8/issues/new) with your CPU, GPU, RAM, Windows version, graphics driver and launcher version. Include the preset, what you were doing and whether you can reproduce it. A copied Diagnostics report helps. Remove personal paths and keep saves out of public issues.

## Building from source

The launcher is Windows PowerShell and WinForms with a small C# bootstrap. The VIctory runtime is Rust. The in-game graphics menu is C#.

From the repository root on Windows, with the Rust toolchain, MSVC build tools and .NET 8 SDK installed, run:

```powershell
.\launcher\build.ps1
cd source
cargo build --release -p victory
dotnet build rx580/modmenu/modmenu.csproj -c Release
```

The Cargo command builds a standard runtime. The Windows preview was built with Rust 1.98.1, `-Ctarget-cpu=znver3` and release debug info disabled. For the trainer adapter, run `cl /LD /MT /EHsc adapter.cpp /Fe:shvi_core.dll` from `trainer/shvi` in an x64 MSVC developer prompt.

These commands build individual components. The source archive excludes third-party trainer binaries, SDK binaries, compiled shaders and PGO training profiles. For a complete installation use the Windows release.

## Credits and license

Based on [VIctory](https://github.com/Marvisak/VIctory) and [victory-rx580](https://github.com/bymsec/victory-rx580). See [LICENSE](LICENSE) and [NOTICES.txt](NOTICES.txt) for licensing and third-party credits.
