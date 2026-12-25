# Launcher performance plan

**Goal:** steady 60 FPS at higher chunk distances on an iPad 11 (A16, 6 GB RAM, 60 Hz), with and without Sodium.
Each frame has 16.7 ms. Aim for 12 ms so spikes still fit.

**Base:** AngelAuraMC/Amethyst-iOS at `f98c413`. Work on branches of this fork.

Everything below comes from reading code. No FPS gain has been measured yet.

## Rules for every agent

1. One step per branch, named `nova/step-N-short-name`. Never push to `main`. Never open a pull request on the upstream repo.
2. One change at a time. Two speed changes in one build make the result useless.
3. Never claim a gain without before and after numbers from Nova's iPad. Say "not tested on a device" when it was not.
4. Keep a change only if the gain is bigger than the spread between three runs. Otherwise revert it.
5. New features go in new files. Keep edits to upstream files small, so updates merge cleanly.
6. Do not edit login, account or download-permission code.
7. Keep the GPLv3 licence and the upstream credits.
8. Do not edit files inside a submodule. Put changes in `patches/` and apply them from the `Makefile`.
9. Put `[skip ci]` in the message of commits that only change `.md` files. A push cancels the build already running on that branch.
10. After each step, update `LEARN.md` and the status table, then stop and wait for Nova.

## Status

| Step | What | Status |
|---|---|---|
| 0 | Build on GitHub | Compile error fixed, waiting for a green build and baseline numbers |
| 1 | Turn on compiler optimization | Changed, not tested on a device |
| 2 | Update MobileGlues | Not started |
| 3 | Sodium batch drawing | Not started |
| 4 | Core priority | Not started |
| 5 | Steady Mode | Not started |
| 6 | Lag graph | Not started |

## Benchmark

Nova does not own Java Edition, so all testing uses the official demo: sign in with a free Microsoft account and Amethyst switches to demo mode.

- The demo is survival only, single-player, and lasts about 100 minutes before it needs a reset. It always uses the same world, which makes runs easy to compare.
- iPad unplugged, starting cool, same brightness and Minecraft version. Simulation distance 5.
- At 8, 12 and 16 chunks: walk the same route from spawn for 2 minutes, then stand still for 1 minute.
- Three runs. One full set takes about 27 minutes, so the sets with and without Sodium fit in one demo.
- Turn on the Performance HUD in the video settings. Record average FPS, worst frame time, GPU time and memory.
- **Bottleneck test:** repeat at 50% resolution. A big jump means the GPU is the limit. No change means the CPU is.
- **Not confirmed yet:** Fabric with Sodium in demo mode. The launcher code does not block it, but nobody has tried it here. Check this before step 3.
- **Cannot be tested in the demo:** multiplayer servers, so the ping part of step 6 stays marked "not tested".

## Steps

### 0. Build on GitHub
- `.github/workflows/nova-build.yml` builds the ipa on a `macos-15` runner. Fix whatever fails.
- **Found:** the unchanged code does not compile with Xcode 16.4, which `macos-15` uses by default. It needs the iOS 26 SDK for `sharesBackground` in `LauncherProfilesViewController.m`. The workflow now selects the newest Xcode 26.
- **Found:** `JavaLauncher.m` used Mach functions without including `<mach/mach.h>`. Added that one line. It may not be needed with Xcode 26 (not checked), but it is correct and changes no behaviour.
- **Found:** if GitHub has no free Mac, the job fails after about 15 minutes with no log. That is not a code error. Re-run it.
- **Done when:** the unchanged app installs on the iPad, gets JIT and starts the game. Record the baseline benchmark.

### 1. Turn on compiler optimization
- **Problem:** the `dep_mg` target in `Makefile` sets no build type. All 30 of the C++ files in MobileGlues compile with no `-O` flag.
- **Fix:** add `-DCMAKE_BUILD_TYPE=Release` to the `dep_mg` cmake command.
- **Done when:** all 30 C++ files have `-O3` in `Natives/build/mobileglues/compile_commands.json`, and there are numbers. The build log does not print compiler flags, so do not look for them there.
- **Risk:** optimization can expose hidden bugs. Check for missing textures and crashes.
- **Checked:** all 30 files were compiled on Linux with the Apple code path and bug warnings on. The functions with a missing `return` crash if called with or without optimization, so `-O3` adds no new risk there. This does not rule out other hidden bugs.
- **Old bug, not fixed here:** on Apple, `glGetString(GL_EXTENSIONS)` in `gl/getter.cpp` returns a pointer to freed memory. The version in step 2 fixes it.

### 2. Update MobileGlues
- **Problem:** the pinned version (`f0fb4d3`, October 2025) is 161 commits behind `e341beb`. The newer code asks the driver fewer questions per draw.
- **Fix:** update the submodule. The layout changed from `src/main/cpp` to `MobileGlues-cpp`, there are new nested submodules, and SPIRV-Cross is now built from source. Update the paths and the dylib copy lines in `dep_mg` to match.
- **Done when:** the game renders correctly, and there are numbers against step 1.
- **If it breaks and cannot be fixed quickly:** stay on the old version and go to step 3.

### 3. Sodium batch drawing
- **Problem:** Sodium sends big batches through `glMultiDrawElementsBaseVertex`. On iPad, MobileGlues splits each batch into one `glDrawElementsBaseVertex` call per piece, because the driver layer (ANGLE on Metal) offers only OpenGL ES 3.0.
- **Fix:** add a drawing mode that makes one call to `glMultiDrawElementsInstancedBaseVertexBaseInstanceANGLE`, with every instance count set to 1 and every base instance set to 0. Reuse the arrays between calls.
- Use it only when the driver lists `GL_ANGLE_base_vertex_base_instance`. Otherwise keep the current path.
- **Trap 1:** `glMultiDrawElementsBaseVertexEXT` is exported by the driver but is unimplemented inside ANGLE. Do not use it.
- **Trap 2:** on Apple, MobileGlues finds driver functions through a special `dlsym` handle, so a lookup can return its own function and loop forever. Check that the pointer comes from `libGLESv2`.
- **Expect:** ANGLE still loops inside. This saves the per-call overhead, not the drawing itself, so the gain may be small.
- **Done when:** Sodium beats no Sodium in the same world. If it does not, test Sodium 0.9 on Vulkan (Minecraft 26.2 or newer), which skips MobileGlues. That may need a newer MoltenVK than the bundled 1.2.9.

### 4. Core priority
- **Problem:** no thread priority is set anywhere, so iOS may put drawing on a slow core. The A16 in this iPad has 2 fast cores and 3 efficiency cores.
- **Fix:** give the render thread `QOS_CLASS_USER_INTERACTIVE` the first time it calls `pojavMakeCurrent` in `Natives/egl_bridge.m`. Leave the other threads alone.
- **Done when:** worst frame time drops with no new stutter while loading chunks.

### 5. Steady Mode
- **Problem:** nothing reacts when frames run late or the iPad heats up.
- **Fix:** a new file with a small controller, off by default. When frames run late and the GPU is the limit, lower resolution in steps from 100% to 60%, then raise it slowly. When iOS reports `serious` heat, cap at 30 FPS on purpose, because a steady 30 feels better than jumping between 60 and 30.
- Reuse the logic in `updateSavedResolution` in `Natives/SurfaceViewController.m`. Do not change resolution more than once every few seconds, since each change makes the game resize.
- **Skip the resolution part** if the bottleneck test shows the CPU is the limit.

### 6. Lag graph
- **Problem:** FPS lag and network lag feel the same.
- **Fix:** a small overlay with frame time, heat, memory and, if it can be read safely, ping. It must cost less than 0.5 ms per frame.

## Left out on purpose

- Built-in JIT: Nova decided against it.
- Optimizing the launcher's own code: it is also built as `Debug` with no `-O` flag (`RELEASE ?= 0`). Possible later step, but never in the same build as step 1.
- "Ping booster": the launcher was not found to add network delay. Ping depends on distance and the mobile network.
- FSR and MetalFX upscaling: a lot of work, and useless if the CPU is the limit.
- Extra JVM flags: change them only if the benchmark shows memory pauses.

## Stop rule

If steps 1 to 4 together gain less than 10%, stop and report. Do not keep piling on tweaks.
