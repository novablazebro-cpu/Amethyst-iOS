# Launcher performance plan

**Goal:** steady 60 FPS at higher chunk distances on an iPad 11 (60 Hz).
Each frame has 16.7 ms. Aim for about 12 ms so spikes still fit.

**Base:** fork of AngelAuraMC/Amethyst-iOS at commit `f98c413` (same as upstream on 25 Dec 2026).

## Is there speed left? Yes

Found by reading the code. None of the FPS effects have been measured yet.

| # | Finding | Where | Why it matters |
|---|---|---|---|
| 1 | MobileGlues, the default OpenGL translator for Minecraft 1.17+, is built with no optimization flag. All 30 of its own C++ files get no `-O`. With `CMAKE_BUILD_TYPE=Release` all 30 get `-O3`. | `Makefile`, `dep_mg` target | Every draw call goes through this code |
| 2 | The launcher's own native code is built as Debug, because `RELEASE` defaults to 0 and neither workflow sets it. | `Makefile` line 18, `.github/workflows` | Input and frame hand-off code; probably a small gain |
| 3 | MobileGlues includes FSR1 upscaling, but it is hard-coded off on Apple devices, in the newest version too. It needs a code change, not just a setting. | `config/settings.cpp`, `init_settings` | Draw fewer pixels and sharpen the result |
| 4 | The bundled MoltenVK is 1.2.9 and was last updated in April 2024. | `Natives/resources/Frameworks` | Minecraft 26.4 uses Vulkan by default |
| 5 | The pinned MobileGlues is from October 2025. The newest version cuts per-draw overhead and sets `-O3` itself. Its folder layout changed, so `dep_mg` and the submodules must be updated with it. | git submodule | Covers finding 1, but its batching modes do not apply on iPad (see 7) |
| 6 | No heat, low-power or thread-priority handling found. | `Natives/*.m` | Long sessions slow down as the iPad heats up |
| 7 | Sodium sends its chunk draws as big batches. On iPad, MobileGlues splits each batch into one driver call per piece, because the Metal driver layer (ANGLE) only offers OpenGL ES 3.0. The driver does have a batch call, `glMultiDrawElementsInstancedBaseVertexBaseInstanceANGLE`, that neither the old nor the new MobileGlues uses. | `gl/multidraw.cpp`, `config/settings.cpp` | Main suspect for Sodium dropping to 30 FPS. From reading code, not yet profiled |
| 8 | Java gets 25% of RAM by default, about 1.5 GB of the iPad's 6 GB. | `JavaLauncher.m` | May be tight at 16 chunks |

Finding 1 was reproduced by configuring the project on Linux, not on a Mac. Confirm it in the first CI log.

## Rules for every agent

1. One change per branch. Never mix two optimizations.
2. No result counts without a before and after number from the iPad.
3. Three runs each. Keep a change only if the gain is bigger than the spread between runs.
4. Put new features in new files. Keep edits to upstream files tiny, so updates merge cleanly.
5. Do not edit the account, login or download-permission code.
6. Keep GPLv3, the upstream credits and the licence files.
7. Say "not tested on a device" when it was not.

## Benchmark

- Same Minecraft version, world, spot, path and brightness. iPad unplugged, starting cool.
- 2 minutes of flying and 1 minute standing still, at 8, 12 and 16 chunks.
- Turn on the Performance HUD in the launcher's video settings.
- Record average FPS, worst frame time, GPU time and memory.
- **Bottleneck test:** repeat at 50% resolution. Big jump means the GPU is the limit. No change means the CPU is.

## Phases

### 0. Get it building
- Change the workflow from the upstream team's own machine to a GitHub macOS runner.
- Build with no other changes. This is the baseline app.
- **Done when:** the app installs, gets JIT and reaches the title screen.

### 1. Renderer update
- Move MobileGlues to the newest version. If that breaks, keep the old one and add `-DCMAKE_BUILD_TYPE=Release` to `dep_mg`.
- Separately, try `RELEASE=1` for the launcher itself.
- **Done when:** the build log shows `-O3` and there are before and after numbers.
- **Risk:** optimization can expose hidden bugs. Check for missing textures and crashes.

### 2. Sodium support
- Add a MobileGlues drawing mode that uses the ANGLE batch call from finding 7.
- Ship it as a patch applied at build time, so the submodule stays clean.
- **Done when:** the same world with Sodium beats the same world without it on the iPad.
- **Risk:** the driver may still loop inside, so the gain could be small.
- Also test Sodium 0.9 on Vulkan, which skips MobileGlues entirely.

### 3. Renderer shoot-out
- Compare the winning MobileGlues with Vulkan through MoltenVK.
- Then try each with Sodium, where that version supports it.
- **Done when:** one winner is chosen per Minecraft version.
- **Risk:** Sodium's authors do not support this kind of launcher. Do not send them bug reports.

### 4. Fix whichever side is slow
- **GPU limited:** automatic resolution, then FSR1 with a code change.
- **CPU limited:** give the render thread top priority so it stays on a fast core, leave chunk building to the other cores, then adaptive chunk distance.
- **Need to see further:** 8 to 10 real chunks plus Distant Horizons for simplified far terrain. Watch memory closely.
- **Simulation distance:** keep it at 5 while render distance goes up.
- **Both fine but stuttery:** memory limits and garbage collector pauses.

### 5. Features
- Battery, Balanced and Max presets
- Heat-aware mode
- Single-mod browser (the Modrinth search code already supports it)
- Crash screen in plain words

### 6. Public release
- New name, icon and bundle ID
- Source code, licence and credits
- Honest benchmark table with device and settings

## Who does what

| Job | Model |
|---|---|
| Plan each phase, review every diff | Claude Opus |
| Native code (Objective-C, C++) | Gemini Neon |
| Small edits, docs, workflow files | Gemini Hydrogen |
| Second opinion on a stuck bug | Gemini Carbon, sparingly |
| Testing on the iPad | Nova |

Phases 0 to 4 are one agent at a time, because each depends on the last result.
Phase 5 can run in parallel, one agent per feature.

## Out of scope

- Built-in JIT enabling. Keep using the current method.

## Stop conditions

- If phases 1 to 3 together gain less than 10%, stop tuning the renderer and move to phase 4.
- If a change needs more than two days without a measurable gain, drop it.
