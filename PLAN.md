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
9. A push that only changes `.md` files does not start a build. Any other push does, and it cancels the build already running on that branch.
10. After each step, update `LEARN.md` and the status table, then stop and wait for Nova.

## Status

| Step | What | Status |
|---|---|---|
| 0 | Build on GitHub | Builds. Run 51757314592 is the baseline app. Waiting for iPad numbers |
| 1 | Turn on compiler optimization | Builds. Run 51757318791 is the app to test. Not tested on a device |
| 2 | Update MobileGlues | Not started |
| 2b | Shader cache folder | Not started |
| 3 | Sodium batch drawing | Written on `claude/affectionate-thompson-97miwh`, not tested on a device. The step below had the wrong starting point, see `AUDIT.md` section 1 |
| 4 | Core priority | Not started |
| 4b | Real sleep for FPS caps | Not started |
| 5 | Steady Mode | Not started |
| 6 | Lag graph | Not started |
| 7 | Clean-up: touch bugs and log file | Written on `claude/affectionate-thompson-97miwh` with the other bug fixes, not tested on a device |

Steps 2b, 4b and 7 come from `IDEAS.md` on `nova/ideas` (ideas 4.1, 3.1, and 5.1 with 2.1). They were checked against the code and corrected where noted. The "b" numbers keep the old step numbers unchanged.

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

### 2b. Shader cache folder
- **Problem:** MobileGlues keeps a 30 MB cache of translated shaders, but saves it in `/sdcard/MG`, an Android folder that an iOS app cannot create. Every launch translates every shader again.
- **Fix:** in `init_loadDefaultEnv` in `Natives/JavaLauncher.m`, create `Library/Caches/MobileGlues` and set `MG_DIR_PATH` to it. Custom variables load afterwards, so they can still override it.
- **Only after step 2:** the old version rewrites the whole cache file after every new shader. The new one saves after 16 shaders or 5 seconds.
- **Checked:** on Apple, the new version ignores `config.json` for its main settings and never writes its log file, so a valid folder switches on little besides the cache. The MobileGlues version is part of each cache key, so a version update does not reuse old translations.
- **If step 2 is undone:** skip this step.
- **Done when:** `glsl_cache.tmp` exists and is not empty, and the second launch reaches the world faster than without the change. Average FPS should not change.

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

### 4b. Real sleep for FPS caps
- **Problem:** `glfwWaitEventsTimeout` in `JavaApp/src/lwjgl/org/lwjgl/glfw/GLFW.java` is empty. When Minecraft caps the FPS, it calls this in a loop to wait for the next frame, so a core runs flat out doing nothing.
- **Fix:** sleep with `LockSupport.parkNanos` for the given time minus about 2 ms, and return at once for shorter waits. The loop in Minecraft handles the rest. Add an on/off switch, off by default.
- **Keep it simple:** `IDEAS.md` also wants input to end the sleep early. That is not needed. Today's empty version does not read input while waiting either, and Minecraft would just call it again until the frame is due.
- **Trap:** if iOS wakes the thread more than 2 ms late, a 60 FPS cap can miss its slot and drop to 30. Step 4 may help, so do this after it.
- **Expect:** less heat, not more FPS. Little or no change when the frame rate stays below the cap or is unlimited. Step 5 needs this for its 30 FPS heat cap.
- **Not checked:** that every Minecraft version uses this function for its cap. The Minecraft code is not in this repo.
- **Done when:** with a 30 FPS cap, the iPad runs cooler or uses less battery over 15 minutes, and a 60 FPS cap still holds 60.

### 5. Steady Mode
- **Problem:** nothing reacts when frames run late or the iPad heats up.
- **Fix:** a new file with a small controller, off by default. When frames run late and the GPU is the limit, lower resolution in steps from 100% to 60%, then raise it slowly. When iOS reports `serious` heat, cap at 30 FPS on purpose, because a steady 30 feels better than jumping between 60 and 30.
- Reuse the logic in `updateSavedResolution` in `Natives/SurfaceViewController.m`. Do not change resolution more than once every few seconds, since each change makes the game resize.
- **Skip the resolution part** if the bottleneck test shows the CPU is the limit.

### 6. Lag graph
- **Problem:** FPS lag and network lag feel the same.
- **Fix:** a small overlay with frame time, heat, memory and, if it can be read safely, ping. It must cost less than 0.5 ms per frame.

### 7. Clean-up: touch bugs and log file
Bug fixes only, no new controls. One commit per fix, so a bad one can be undone alone. The log fix is the only one that could affect speed.

**Touch, in `Natives/customcontrols/ControlJoystick.m` and `Natives/SurfaceViewController.m`:**
- **Joystick stops for a moment:** `callbackMoveX:Y:` needs both axes to be non-zero, so a thumb exactly on the centre line releases all the keys. Change `&&` to `||`. `IDEAS.md` calls this a dead axis, but it only happens at exactly zero.
- **Stuck walking:** the joystick has no `touchesCancelled:`, so when iOS takes over the touch, for example for Notification Center, the keys stay down. Release them there, even with forward lock on.
- **Stuck after a menu (found while checking, not confirmed on a device):** if the thumb lifts while a menu is open, the joystick returns before releasing the keys and remembers the old direction. Release the keys in that case too.
- **Buttons stay hidden:** a typo, `controll.hardware_hide`, means the touch buttons do not come back when a mouse disconnects. Correct it to `control.hardware_hide`.
- **Left out:** auto-sprint, camera zone, look sensitivity and two-finger right-click. They are new features, not bugs.

**Log file, in `init_redirectStdio` in `Natives/main.m`:**
- **Problem:** every read of the log forces a write to storage (`fsync`). A burst of log lines can fill the pipe and make the game wait.
- **Fix:** remove `[file synchronizeFile]` and wrap the loop body in `@autoreleasepool`. Two small edits, no rewrite. A game crash loses nothing, because iOS already holds the data. A sudden power loss could lose the last lines.
- **Do not move it to background priority:** a slow log reader would fill the pipe and stall the game, which is the problem we are fixing.
- **Do not touch** the part that hides the session ID.
- **Not proven:** the memory leak in `IDEAS.md`. If it is real, it is about the size of the log text, so expect little.
- **Done when:** each touch bug is gone on the iPad, and `latestlog.txt` is still complete after a normal exit and after a crash.

## Left out on purpose

- Built-in JIT: Nova decided against it.
- Optimizing the launcher's own code: it is also built as `Debug` with no `-O` flag (`RELEASE ?= 0`). Possible later step, but never in the same build as step 1.
- VulkanMod test (idea 1.2): skipped for now. Look at it again if step 3 does not help.
- "Ping booster": the launcher was not found to add network delay. Ping depends on distance and the mobile network.
- FSR and MetalFX upscaling: a lot of work, and useless if the CPU is the limit.
- Extra JVM flags: change them only if the benchmark shows memory pauses.

## Stop rule

If steps 1 to 4 together gain less than 10%, stop and report. Do not keep piling on tweaks. Steps 2b and 4b target loading and heat, so they do not count towards the 10%.
