# Amethyst-iOS Ideas

Research notes for Nova's iPad 11 (A16, 6 GB RAM, 60 Hz) fork of Amethyst-iOS.
No code was changed. Nothing already in `PLAN.md` or its "Left out on purpose" list is repeated here. No FPS numbers are invented.

## Top 5 (best first)

*Final standings across all 5 rounds (ranked best first by gain, effort, risk, and fit for iPad 11):*

1. **Fix empty `glfwWaitEventsTimeout()` busy-spin in `GLFW.java` (stops 100% CPU heat/battery burn under FPS caps & menus)** — Gain 8/10, Effort 2/10, Risk 2/10 (`proven`) — *Idea 3.1*
2. **Set `MG_DIR_PATH` to iOS `Library/Caches/MobileGlues` (fixes broken 30 MB MobileGlues shader disk cache, after `PLAN.md` Step 2)** — Gain 7/10, Effort 1/10, Risk 2/10 (`likely`) — *Idea 4.1*
3. **Fix & upgrade built-in iPad touch controls (joystick dead-axis/stuck-key fixes, auto-sprint, separate touch-look sensitivity, right-half camera zone, inventory 2-finger right-click)** — Gain 7/10, Effort 3/10, Risk 2/10 (`proven`) — *Idea 5.1*
4. **Fix `latestlog.txt` pipe logger (remove per-line `fsync()`, fix autorelease leak, move to E-cores)** — Gain 6/10, Effort 2/10, Risk 1/10 (`likely`) — *Idea 2.1*
5. **Test VulkanMod on MC 1.21.x via MoltenVK (fix `GLFWVulkan.java` + update MoltenVK)** — Gain 8/10, Effort 6/10, Risk 7/10 (`likely`) — *Idea 1.2*

---

## Round 1: Drawing and Sodium

*(Rejected during critique: forcing ANGLE `alwaysUseStagedBufferUpdates` — breaks Apple TBDR render-pass batching; setting `EGL_DEPTH_SIZE = 0` on FBO 0 — tiny savings and breaks older Minecraft/mods; turning on `-Dorg.lwjgl.util.NoChecks=true` — nanoseconds saved vs native-crash risk with mods.)*

### 1.1 Opt-in no-error EGL context (`EGL_KHR_create_context_no_error`)

- **What it is:** Tell ANGLE to skip OpenGL ES error checking on every draw and state call, behind a settings toggle (falling back to a normal context if ANGLE refuses it). Normally ANGLE validates every single GL call on the single render thread before translating it to Metal.
- **Proof:** `Natives/ctxbridges/gl_bridge.m` (`gl_init_context`, lines 101–105) passes only `EGL_CONTEXT_CLIENT_VERSION, 3`. The bundled `Natives/resources/Frameworks/libGLESv2.framework/libGLESv2` (`ANGLE 2.1.2440`, commit `6024e9c05548`) includes `EGL_KHR_create_context_no_error`, and upstream ANGLE `src/libANGLE/Display.cpp` enables `extensions.createContextNoError` on Metal. Google's Cobalt 27.LTS.30 ([release notes](https://developers.google.com/youtube/cobalt/docs/releases/27.LTS.30)) turned this on for ANGLE release builds specifically to cut frontend CPU overhead.
- **Counter-argument & traps:** If Minecraft, MobileGlues, or a mod sends an invalid GL call, a no-error context can crash instead of returning an error code (and MobileGlues sets `ignore_error = Partial` on Apple). Newer MobileGlues also calls `GLES.glGetError()` in `gl/multidraw.cpp` (`mg_md_check`) to probe some backends, which would always return `GL_NO_ERROR` here. It only helps when the CPU render thread is the limit. Kept as an opt-in toggle because it is ~15 lines to test safely.
- **Scores:** Gain 5/10 | Effort 2/10 | Risk 6/10
- **How sure:** `likely`
- **How to test on your iPad:** Build a single-change branch with a Video/Debug toggle for no-error context. Run the `PLAN.md` demo route at 12 chunks with MobileGlues (and with Sodium if it works in demo mode), toggle off vs on, and compare worst frame time, average FPS, and whether any visual glitches or crashes appear.
- **What you can learn:**
  OpenGL drivers spend real CPU time checking that every call follows the rules, even when the game is already well-behaved.
  Turning off safety checks can save single-thread CPU time, at the cost of turning minor mistakes into hard crashes.

### 1.2 Test VulkanMod on MC 1.21.x via MoltenVK (instead of waiting for MC 26.2 + Sodium 0.9)

- **What it is:** Run Minecraft 1.21.x with the Fabric VulkanMod mod through Amethyst's already-wired Vulkan-to-Metal path (`GLFWVulkan` -> `libMoltenVK.dylib` -> Metal), skipping both MobileGlues and ANGLE completely. Fix the `MemoryStack` leak in `GLFWVulkan.java` and update the old bundled MoltenVK 1.2.9 first.
- **Proof:** `Natives/egl_bridge.m` (`pojavCreateContext`, lines 105–108) already returns `SurfaceViewController.surface.layer` (`CAMetalLayer`) when `clientAPI == GLFW_NO_API`; `JavaApp/src/launcher/net/kdt/pojavlaunch/PojavLauncher.java` (line 76) sets `org.lwjgl.vulkan.libname` to `libMoltenVK.dylib`; `JavaApp/src/lwjgl/org/lwjgl/glfw/GLFWVulkan.java` (`glfwGetRequiredInstanceExtensions`, lines 123–132) pushes a `MemoryStack` and never pops it, and `glfwCreateWindowSurface` (lines 284–290) creates `VK_EXT_metal_surface`. On Apple Silicon Macs, VulkanMod + updated MoltenVK is widely reported to outperform OpenGL + Sodium ([r/macgaming comparison](https://www.reddit.com/r/macgaming/comments/1l3ykdh/minecraft_optimisation_sodium_vs_vulkanmod/), [VulkanMod MacOS crash #498](https://github.com/xCollateral/VulkanMod/issues/498)).
- **Counter-argument & traps:** VulkanMod does not support Iris shaders and breaks many rendering mods. Bundled MoltenVK 1.2.9 is old enough to crash on modern VulkanMod builds, `GLFW.java` (`glfwGetPlatform`, line 808) still reports `GLFW_PLATFORM_X11`, and Fabric in demo mode is still unconfirmed on this iPad. Distinct from `PLAN.md` Step 3's MC 26.2 + Sodium 0.9 fallback because it works on today's 1.21.x worlds.
- **Scores:** Gain 8/10 | Effort 6/10 | Risk 7/10
- **How sure:** `likely`
- **How to test on your iPad:** First confirm Fabric loads in demo mode (`PLAN.md` prerequisite). Update `libMoltenVK.dylib` and fix the `MemoryStack` push in `GLFWVulkan.java`, install VulkanMod for 1.21.x, and run the 12- and 16-chunk demo route against vanilla + MobileGlues while watching Metal Performance HUD frame time and GPU time.
- **What you can learn:**
  Every translation layer (OpenGL -> MobileGlues -> ANGLE -> Metal) adds CPU work on the single render thread.
  Going Vulkan -> MoltenVK -> Metal cuts out two whole translation layers, trading mod compatibility for raw drawing speed.

### 1.3 Update bundled ANGLE (`libEGL` and `libGLESv2`) from October 2024

- **What it is:** Replace the prebuilt ANGLE Metal frameworks in `Natives/resources/Frameworks/` (frozen at October 2024, nearly 6,000 commits behind Chromium ANGLE) with a current iOS arm64 Release build.
- **Proof:** `strings Natives/resources/Frameworks/libGLESv2.framework/libGLESv2` reports `2.1.2440 git hash: 6024e9c05548` (dated `2024-10-02` in [google/angle](https://github.com/google/angle)). Later ANGLE Metal commits include `044a71cc3b` (*BaseInstanceOverflow fails validation*, directly affecting `PLAN.md` Step 3's `glMultiDrawElementsInstancedBaseVertexBaseInstanceANGLE`), `bfbd2ccf3e` and `2106fef483` (`DrawElements` index-processing fixes), `c3e419e668` (purgeable `BufferPool` freelist), `9820753a28` (drop detached attachment textures eagerly), `adaa3da397` (cached flat-shading index conversions), `deeaa4b8bf` (avoid Display lock in `eglMakeCurrent`), and `c053bf8579` (prebuilt internal iOS shaders).
- **Counter-argument & traps:** Building Chromium ANGLE for iOS arm64 takes heavy tooling (`depot_tools`, `gn`, `ninja`, Xcode on macOS). Newer ANGLE also adds WebGL security mitigations (such as `caa138cd3f`, obscuring dynamic shader indices) that can add tiny shader cost unless disabled via `ANGLE_FEATURE_OVERRIDES_DISABLED`. No measured proof yet that updating ANGLE alone raises steady Minecraft FPS.
- **Scores:** Gain 5/10 | Effort 8/10 | Risk 5/10
- **How sure:** `guess`
- **How to test on your iPad:** Swap only `libEGL.framework` and `libGLESv2.framework` in one branch and run the 3-run demo benchmark at 12 and 16 chunks before and after, checking average FPS, worst frame time, memory usage, and whether Step 3's instanced base-vertex drawing passes cleanly.
- **What you can learn:**
  Amethyst's OpenGL-on-Metal driver is a snapshot frozen in time; updating MobileGlues alone leaves two years of Metal backend fixes behind.
  Comparing an upstream commit log against your bundled binary hash shows what bugfixes and memory wins you are missing before touching code.

---

## Round 2: CPU, threads and memory

*(Rejected during critique: freeing the global strong `WKWebView *webView` in `Natives/LauncherNewsViewController.m` (line 11) and fixing off-main-thread `tmpRootVC = nil` (`Natives/JavaLauncher.m`, line 400) — real cleanup bug, but only reclaims a modest ~30–100 MB out-of-process/UI memory, weaker than the 3 ideas below.)*

### 2.1 Fix `latestlog.txt` logger: remove per-line `fsync()`, fix autorelease-pool RAM leak, move to E-cores

- **What it is:** Replace the Objective-C `NSFileHandle` + `NSData` + `synchronizeFile` loop that copies game stdout/stderr into `latestlog.txt` with plain C `write()` calls on a background-QoS thread (flushing to disk only every few seconds or on crash), and wrap the optional live-log UI callback in `@autoreleasepool`.
- **Proof:** `Natives/main.m` (`init_redirectStdio`, lines 154–190): `stdout` is line-buffered (`_IOLBF`) and `stderr` is unbuffered (`_IONBF`); the reader runs at `DISPATCH_QUEUE_PRIORITY_DEFAULT` (line 164), loops forever with **no `@autoreleasepool`** while allocating `[NSData dataWithBytes:buf length:rsize]` (line 186), and calls `[file synchronizeFile]` (`fsync()`) on **every single read** (line 187). On default `RELEASE=0` (`-O0`) builds (`Makefile`, lines 18, 46–50), autoreleased objects inside a non-returning GCD loop stay alive for the entire session, and `fsync()` bursts can back up the 64 KB pipe and stall threads that print logs.
- **Counter-argument & traps:** During quiet gameplay when Minecraft prints almost nothing, average FPS will not change — the gain shows up during startup, world/chunk warnings, and long sessions. Removing per-line `fsync()` does not lose logs on an app crash because `write()` hands bytes immediately to the OS kernel page cache; only a sudden battery pull could drop the last few seconds unless `handle_fatal_exit` calls `fsync()`.
- **Scores:** Gain 6/10 | Effort 2/10 | Risk 1/10
- **How sure:** `likely` (the per-read `fsync()`, missing `@autoreleasepool`, and default QoS are proven in code; steady-state gameplay impact depends on log volume)
- **How to test on your iPad:** Launch a modded or verbose session (or enable MobileGlues/debug logging), run the demo route for 10–15 minutes, and compare process memory growth (Metal Performance HUD memory line) and startup/log-burst frame spikes before and after.
- **What you can learn:**
  Calling `fsync()` on every log line forces flash storage to commit tiny writes one by one and can stall the threads feeding the pipe.
  Inside an infinite loop on a background Objective-C thread, temporary objects never free themselves unless you wrap each pass in `@autoreleasepool`.

### 2.2 Jetsam-aware RAM sizing with `os_proc_available_memory()`

- **What it is:** Ask iPadOS for the app's real remaining memory budget using Apple's `os_proc_available_memory()` right before launch (and display that real ceiling in Java settings), then pick Auto-RAM from that real budget minus a ~1.2–1.5 GB native headroom reserve for Metal/ANGLE, MobileGlues, and JVM native memory.
- **Proof:** `Natives/JavaLauncher.m` (`launchJVM`, lines 210–216) hardcodes `autoRatio = getEntitlementValue(@"com.apple.private.memorystatus") ? 0.4 : 0.25` — ignoring both `com.apple.developer.kernel.increased-memory-limit` and `os_proc_available_memory()`. Meanwhile `Natives/LauncherPreferencesViewController.m` (lines 352–365) lets the manual slider go up to 85% of total RAM (~5.1 GB on a 6 GB iPad) without showing the real Jetsam kill limit. Apple's official API for process headroom is `os_proc_available_memory()` ([Vocello iOS memory docs](https://github.com/PowerBeef/Vocello/blob/main/docs/reference/ios-increased-memory-entitlement-request.md), [JetsamEvent reference](https://github.com/ChaselAn/awesome-ios-interview/blob/main/articles/ios-advanced/%E5%B4%A9%E6%BA%83/JetsamEvent%E6%97%A5%E5%BF%97%E8%A7%A3%E8%AF%BB.md)).
- **Counter-argument & traps:** `os_proc_available_memory()` reports total process headroom (Java heap + native Metal textures/buffers + JVM code cache), so you must subtract at least ~1.2–1.5 GB before setting `-Xmx`, or iOS Jetsam will kill the game at 16 chunks. On a free sideload without `increased-memory-limit` (~3 GB total Jetsam limit on 6 GB devices), safe Auto-RAM only rises modestly from ~1.5 GB to ~1.6–1.8 GB; the biggest jump is when `increased-memory-limit` is active, plus preventing accidental OOM crashes on the manual slider. More RAM alone does not raise peak FPS.
- **Scores:** Gain 6/10 | Effort 3/10 | Risk 2/10
- **How sure:** `likely`
- **How to test on your iPad:** Check the new Jetsam headroom printout in `latestlog.txt` and Java settings on your iPad (with and without GetMoreRam / `increased-memory-limit`), then walk the 16-chunk demo route for 10+ minutes and verify whether Jetsam OOM crashes disappear and memory stays below the cap.
- **What you can learn:**
  iPadOS does not let one app use all 6 GB of RAM — Jetsam kills the app well below 6 GB unless the process stays under its per-app budget.
  Java's `-Xmx` only limits the Java heap; Metal textures, MobileGlues, and JVM native memory all share that same iOS memory budget on top of `-Xmx`.

### 2.3 Steer Minecraft server and chunk-worker threads across A16's 2P + 3E cores via `pthread_setname_np` hook

- **What it is:** Hook `pthread_setname_np` using Amethyst's existing `fishhook` setup so that when OpenJDK names Minecraft's threads, the Integrated `Server thread` gets `QOS_CLASS_USER_INITIATED` (second A16 fast core) while background chunk/IO workers (`Worker-Main-*`, `IO-Worker-*`, Sodium `Chunk Render Task Executor*`) get `QOS_CLASS_UTILITY` (A16's 3 efficiency cores), leaving GC and JIT compiler threads untouched.
- **Proof:** In upstream OpenJDK `src/hotspot/os/bsd/os_bsd.cpp` (`os::set_native_priority`, lines 2042–2070; `os::set_native_thread_name`, lines 2273–2283), Java ignores thread priorities by default (`ThreadPriorityPolicy == 0`) and never sets Darwin QoS classes — **but** it calls `pthread_setname_np("Java: <name>")` on every Apple thread! Amethyst already hooks libc calls across later-loaded dylibs via `fishhook` in `Natives/main_hook.m` (`init_hookFunctions`, lines 182–191). Distinct from `PLAN.md` Step 4, which only boosts the render thread and leaves every other thread at default QoS.
- **Counter-argument & traps:** Putting chunk-building workers on slower E-cores could make new chunks appear noticeably slower when sprinting or flying at 16 chunks, even if frame pacing gets smoother. Demoting GC or JIT threads would make stop-the-world pauses much worse, so only chunk/IO workers may be lowered. If the render thread ever waits on a lock held by a `UTILITY` thread, priority inversion can cause spikes. Test only *after* `PLAN.md` Step 4 as its own single-change branch.
- **Scores:** Gain 6/10 | Effort 3/10 | Risk 4/10
- **How sure:** `guess`
- **How to test on your iPad:** After `PLAN.md` Step 4 is measured, build this on top as a separate branch and run the 12- and 16-chunk walking demo route. Compare both worst frame time (stutter while loading chunks) and how quickly distant chunks finish appearing while walking.
- **What you can learn:**
  Apple chips mix fast cores and slow efficiency cores, and iOS uses each thread's QoS label — not Java's thread priority — to decide which cores run it.
  Moving background chunk builders off the two fast cores can protect frame time, at the tradeoff of slower chunk generation.

---

## Round 3: Heat and battery

*(Rejected during critique: forcing `CAMetalLayer.maximumDrawableCount = 2` — saves one framebuffer and a bit of latency, but increases VSync stalls whenever a frame runs past 16.7 ms.)*

### 3.1 Fix empty `glfwWaitEventsTimeout()` so FPS caps and menus stop busy-spinning a fast core at 100%

- **What it is:** Implement `GLFW.glfwWaitEventsTimeout(double timeout)` using a real sleep/park (`LockSupport.parkNanos` or a native condition wait that wakes early on input events and polls them) instead of returning immediately. Right now, whenever Minecraft's built-in FPS cap, title-screen 60 FPS cap, or 1.21.2+ Inactivity FPS Limit tries to rest between frames, the render thread spins at 100% CPU calling `System.nanoTime()` in a tight loop — generating heat and draining battery specifically when the game is trying to save power!
- **Proof:** `JavaApp/src/lwjgl/org/lwjgl/glfw/GLFW.java` (`glfwWaitEventsTimeout`, lines 1075–1086) has its `Thread.sleep` commented out and an empty method body. Minecraft Java's `RenderSystem.limitDisplayFPS` calls `GLFW.glfwWaitEventsTimeout(target - now)` inside a `while (now < target)` loop (confirmed in Mojira stack traces like [MC-277487](https://bugs.mojang.com/browse/MC-277487) and [Sodium #2610](https://github.com/CaffeineMC/sodium/issues/2610)). Worse, ANGLE's `WindowSurfaceMtl::setSwapInterval` (`src/libANGLE/renderer/metal/SurfaceMtl.mm`, lines 479–484) is a no-op on iOS, so Minecraft's software FPS cap is the primary way to cap at 30 FPS or idle FPS on iPad.
- **Counter-argument & traps:** Naive `Thread.sleep(timeout)` can overshoot by 1–2 ms due to iOS timer coalescing (causing a 60 FPS cap to miss 16.7 ms VSync and drop to 30 FPS), and sleeping the whole timeout without waking on touch/key input adds lag at low caps (like 10–30 FPS). Fix both by parking only when `timeout > 0.002` s (hybrid sleep leaving the final ~1.5 ms, waking immediately when `sendData()`/touch input arrives) and calling `glfwPollEvents()` just like desktop GLFW. Note: if Minecraft's Max Framerate is set to Unlimited, `limitDisplayFPS` is not called, so this only saves heat/battery when an FPS cap, title screen, or inactivity limit is active (which includes `PLAN.md` Step 5's 30 FPS thermal cap!).
- **Scores:** Gain 8/10 | Effort 2/10 | Risk 2/10
- **How sure:** `proven` (empty no-op in `GLFW.java:1075-1086` and Minecraft's `limitDisplayFPS` caller are both directly verified)
- **How to test on your iPad:** Set Minecraft's Max Framerate to 30 FPS (or sit on the Title Screen / pause menu for 10 minutes), unplugged from a cool start. Compare how warm the iPad back gets and battery % drained over 15 minutes before and after the fix, and verify 60 FPS cap does not dip to 30 FPS.
- **What you can learn:**
  A busy-wait loop (`while (now < target) {}`) looks like "waiting" in code, but keeps a fast CPU core at 100% power and heat the entire time.
  Real sleep (`parkNanos` / condition wait) lets the A16 core enter a low-power sleep state between frames, cutting heat without losing smoothness.

### 3.2 Pause GPU rendering, idle `CADisplayLink`, and menu gyroscope cleanly (`SceneDelegate.m`, `gl_bridge.m`, `SurfaceViewController.m`, `GyroInput.m`)

- **What it is:** (1) On `sceneWillResignActive:` / `sceneDidEnterBackground:`, set an atomic flag so `gl_swap_buffers()` calls `glFinish()` once and waits on a condition variable until `sceneDidBecomeActive:` (stopping background Metal submission, which both drains battery and gets the app killed by iOS). (2) Keep the 60 Hz `CADisplayLink` paused whenever neither gyroscope nor a hardware controller is active, and stop `CMMotionManager` sensor updates while in menus (`!isGrabbing`) or backgrounded.
- **Proof:** `Natives/SceneDelegate.m` (`sceneWillResignActive:`, line 38) is empty and `sceneDidEnterBackground:` (lines 50–55) only presses `ESC` without pausing GL/Metal rendering; iOS terminates apps that submit GPU work in the background ([Azul iOS lifecycle guide](https://azul.rs/ui/guide/deploying/mobile)). `Natives/SurfaceViewController.m` (`viewDidLoad`, lines 92–105) runs `CADisplayLink` permanently at 60 Hz without ever pausing or invalidating it. `Natives/input/GyroInput.m` (`updateSensitivity:`, line 32; `tick`, line 40) keeps `CMMotionManager` hardware running even when `!isGrabbing`.
- **Counter-argument & traps:** During active touch gameplay with gyro off, pausing the idle `CADisplayLink` saves very little battery by itself because the game is already running at 60 Hz — the main wins are zero background power/crash risk when switching apps, and lower sensor drain if gyro is enabled. Never call `glFinish()` from the main thread in `sceneWillResignActive:` (deadlock risk if the render thread is waiting on main); let the render thread pause itself at `gl_swap_buffers()`.
- **Scores:** Gain 6/10 | Effort 3/10 | Risk 3/10
- **How sure:** `likely`
- **How to test on your iPad:** Enter the demo world, swipe to the iPad Home screen or another app for 2 minutes, then switch back to Amethyst. Verify the game resumes cleanly at the pause menu instead of crashing or heating up in the background. Also check with Gyro enabled that opening inventory pauses sensor drain.
- **What you can learn:**
  iOS treats background GPU commands as a rule violation and kills the app; pausing at swap buffers after `glFinish()` avoids both crashes and wasted battery.
  Timers (`CADisplayLink`) and motion sensors (`CMMotionManager`) keep waking the hardware even when your callback returns early.

### 3.3 Idle-menu cool-down and automatic screen sleep (`SurfaceViewController.m`, `gl_bridge.m`)

- **What it is:** When the player is in a menu/pause screen (`!isGrabbing`) with no touch or button input for 5 seconds, pace `gl_swap_buffers()` to 20–30 FPS so the A16 can passively cool down between play bursts; after 2 minutes with no input while paused, re-enable `UIApplication.sharedApplication.idleTimerDisabled = NO` so the 11-inch screen can dim and lock instead of burning battery forever.
- **Proof:** `Natives/SurfaceViewController.m` (`viewDidLoad`, line 85) sets `UIApplication.sharedApplication.idleTimerDisabled = YES;` once and never clears it; `Natives/input_bridge_v3.m` (line 407) already tracks `isGrabbing`; `Natives/ctxbridges/gl_bridge.m` (`gl_swap_buffers`, line 131) renders pause/inventory menus at full 60 FPS with no idle cool-down. Distinct from `PLAN.md` Step 5 (which reacts only when `thermalState == serious` during active play).
- **Counter-argument & traps:** Dropping FPS immediately on `!isGrabbing` makes cursor dragging in inventory feel choppy, so the pace-down must wait ~3–5 seconds of no touch/mouse/key input and wake back to 60 FPS on the very first touch. On Minecraft 1.21.2+, fixing Idea 3.1 already makes Minecraft's own Inactivity FPS Limit work, though it still leaves the screen permanently awake (`idleTimerDisabled = YES`) and does not help 1.21.1 or older.
- **Scores:** Gain 5/10 | Effort 2/10 | Risk 2/10
- **How sure:** `likely`
- **How to test on your iPad:** Pause the demo world and set the iPad down for 5 minutes. Verify Metal Performance HUD drops to 20–30 FPS after 5 seconds of no touch, jumps smoothly back to 60 FPS when you touch the screen, and lets iPadOS dim/lock the display after your idle timeout.
- **What you can learn:**
  Keeping the display awake (`idleTimerDisabled = YES`) and drawing a still pause screen at 60 FPS drains battery and prevents the iPad from cooling between fights.
  Short idle cool-down windows give the A16 thermal headroom before you even hit iOS's `serious` thermal throttle.

---

## Round 4: Loading time and stutter

*(Rejected during critique: `nativeSetGrabbing` in `Natives/input_bridge_v3.m` (line 411) synchronously calling `[MinecraftOptionUtils.sharedInstance updateMCGuiScale]` on the render thread to re-read `options.txt` every time you close inventory or pause — real code smell, but `options.txt` is only ~3–5 KB and stays hot in iOS's page cache, so the stutter savings are tiny compared to the 3 ideas below.)*

### 4.1 Set `MG_DIR_PATH` to an iOS cache folder so MobileGlues' GLSL->ESSL shader cache actually works (after `PLAN.md` Step 2)

- **What it is:** Set the `MG_DIR_PATH` environment variable in `Natives/JavaLauncher.m` to a writable folder inside `Library/Caches/MobileGlues` (creating the directory first). MobileGlues already turns on a 30 MB shader translation cache on Apple, **but** defaults its folder to Android's `/sdcard/MG`, which cannot be created inside an iOS app sandbox — so the disk cache silently fails on every launch and MobileGlues re-translates every shader through `glslang` + `SPIRV-Cross` from scratch every time you open the game.
- **Proof:** `Natives/JavaLauncher.m` (`init_loadDefaultEnv`, lines 34–54) never sets `MG_DIR_PATH`. In [MobileGL-Dev/MobileGlues](https://github.com/MobileGL-Dev/MobileGlues), both pinned `f0fb4d3` (`src/main/cpp/config/config.cpp`, lines 14 & 31–44) and `main` (`MobileGlues-cpp/config/config.cpp`, lines 21 & 38–53) define `DEFAULT_MG_DIRECTORY_PATH = "/sdcard/MG"`, build `glsl_cache_file_path = <mg_directory_path>/glsl_cache.tmp`, and fail in `mkdir(mg_directory_path, 0755)` on iOS. Meanwhile `config/settings.cpp` (`init_settings`, `#if defined(__APPLE__)`) already enables `global_settings.max_glsl_cache_size = 30 * 1024 * 1024`, so MobileGlues computes SHA-256 hashes in RAM and then silently fails every `Cache::save()` to `/sdcard/MG/glsl_cache.tmp`.
- **Counter-argument & traps:** **Do NOT enable this on the old pinned `f0fb4d3` submodule before `PLAN.md` Step 2!** In `f0fb4d3`, `Cache::put()` calls `save()` on every single shader insert, rewriting the entire cache file `O(n^2)` times (upstream MobileGlues `main` `gl/glsl/cache.cpp` explicitly fixed this stutter by batching saves every 16 inserts or 5 seconds and writing atomically via `.new` + `rename()`). Put `MG_DIR_PATH` under `Library/Caches/` (not `Documents/`, so iCloud does not back up 30 MB of temp cache). On vanilla Minecraft (~50–70 core shaders), savings are modest on launch and first-seen shader hitches; on modded/Sodium/shader setups the speedup is much larger.
- **Scores:** Gain 7/10 | Effort 1/10 | Risk 2/10
- **How sure:** `likely` (broken `/sdcard/MG` path and 30 MB Apple cache setting are proven in code; exact seconds saved on vanilla demo vs modded needs iPad timing)
- **How to test on your iPad:** After `PLAN.md` Step 2 updates MobileGlues, add `MG_DIR_PATH` pointing to `Library/Caches/MobileGlues`. Launch the demo world once (check that `glsl_cache.tmp` appears and is non-empty), force-quit Amethyst, then time a cold launch into the demo world and walk the benchmark route comparing first-minute shader hitches and worst frame time with vs without `MG_DIR_PATH`.
- **What you can learn:**
  Cross-platform Android libraries often hardcode `/sdcard/...` paths that fail silently on iOS, turning built-in caches into wasted work.
  Fixing one missing environment variable lets MobileGlues skip re-running its full `glslang` + `SPIRV-Cross` compiler pipeline on repeat launches.

### 4.2 Wire ANGLE's `EGL_ANDROID_blob_cache` (`eglSetBlobCacheFuncsANDROID`) to a disk cache in `Library/Caches`

- **What it is:** Hook ANGLE's built-in shader/program disk-cache callbacks (`eglSetBlobCacheFuncsANDROID`) in `Natives/ctxbridges/gl_bridge.m` to a small size-capped cache directory under `Library/Caches/angle_blob_cache`. Today ANGLE only keeps translated Metal Shading Language (MSL) shaders and linked program layouts in RAM, throwing them away when you close Amethyst and re-running `TranslatorMSL` + program linking on every launch (for both MobileGlues and `tinygl4angle`).
- **Proof:** `Natives/ctxbridges/gl_bridge.m` (`dlsym_EGL` & `gl_init`, lines 13–49) never loads or calls `eglSetBlobCacheFuncsANDROID`. Bundled `Natives/resources/Frameworks/libEGL.framework/libEGL` exports `_eglSetBlobCacheFuncsANDROID`, and bundled `libGLESv2.framework/libGLESv2` (`ANGLE 2.1.2440`, commit `6024e9c05548`) routes both `gl::MemoryShaderCache` (`src/libANGLE/Shader.cpp`, lines 705–713) and `gl::MemoryProgramCache` (`Program.cpp`, lines 962–975; `ProgramMtl.mm`, lines 206–226; `ProgramExecutableMtl.mm`, lines 439–453) through `egl::BlobCache` (`BlobCache.cpp`, lines 27–37 & 70–103). Real-world ANGLE measurements show major startup drops once `EGL_ANDROID_blob_cache` is backed by disk ([flutter/flutter#191860](https://github.com/flutter/flutter/issues/191860), [utmapp/UTM#8037](https://github.com/utmapp/UTM/issues/8037)).
- **Counter-argument & traps:** On Metal, `ProgramMtl::load()` caches translated MSL source and uniform/interface reflection — it still hands MSL to Apple Metal's `newLibraryWithSource:` (though iOS Metal keeps its own OS-level compiled binary cache for matching MSL strings, and ANGLE already enables `enableParallelMtlLibraryCompilation` in `DisplayMtl.mm:1287`). This will **not** raise steady 60 FPS once all shaders are warmed; it only cuts startup time and first-encounter shader hitches (first time water, rain, text, enchanting glint, or mod shaders appear). Cap cache disk usage (e.g. 24–32 MB LRU) and write files atomically (`.tmp` + `rename()`) so crashes never corrupt blobs; ANGLE already hashes its own version and `GL_RENDERER` into cache keys (`MemoryProgramCache.cpp:80-86`), so updates auto-invalidate safely.
- **Scores:** Gain 6/10 | Effort 4/10 | Risk 2/10
- **How sure:** `likely`
- **How to test on your iPad:** Launch Minecraft into the demo world once to warm `Library/Caches/angle_blob_cache` (verify files are written), force-quit Amethyst, then time tapping Play -> title screen -> entering the demo world and check worst frame time during the first 60 seconds of walking with the cache enabled vs cleared/disabled.
- **What you can learn:**
  On Amethyst-iOS, every Minecraft shader passes through three compilers (MobileGlues -> ANGLE -> Metal), and ANGLE's middle step has no disk cache unless the app provides save/load callbacks.
  Caching translated shaders on disk turns expensive startup and mid-game compile spikes into fast file reads on every run after the first.

### 4.3 Stop re-hashing ~4,000 already-installed assets into RAM on every Play tap + add `@autoreleasepool` (`MinecraftResourceDownloadTask.m`)

- **What it is:** Keep full SHA-1 verification right after every **fresh download**, but when tapping **Play** on an already-installed version, check file existence + exact expected byte size (`stat().st_size == size`, which `assets/indexes/*.json` and library metadata already provide) instead of reading all ~4,000 asset files and JARs (~500+ MB) into RAM and running `CC_SHA1` sequentially on every launch. Also wrap the library/asset verification loops in `@autoreleasepool` and attach the progress observer before starting verification.
- **Proof:** `Natives/PLPreferences.m` (line 16) defaults `check_sha` to `@YES`. Every Play tap (`Natives/LauncherNavigationController.m`, lines 307–323) calls `[self.task downloadVersion:object]` -> `downloadClientLibraries` + `downloadClientAssets` (`Natives/MinecraftResourceDownloadTask.m`, lines 168–247), which calls `createDownloadTask:` (line 35) -> `checkSHA:` -> `checkSHAIgnorePref:` (lines 339–359). Inside `downloadClientAssets` (lines 209–238), there is **no `@autoreleasepool`**, so `[NSData dataWithContentsOfFile:path]` (line 339) accumulates hundreds of MB of autoreleased file buffers in RAM on default `RELEASE=0` (`-O0`) builds (`Makefile`, lines 18 & 46) right before the JVM starts, while `LauncherNavigationController.m` (lines 316–323) does not even hook up `observedProgress` until after the whole scan finishes. Even the English label (`Localizable.strings:150`) says *"Check files after downloading"*, yet turning it off today also disables post-download verification (line 61).
- **Counter-argument & traps:** This does **not** improve in-game FPS or gameplay frame pacing — it strictly cuts Play-tap-to-JVM launch delay, removes a pointless pre-launch RAM spike, and fixes the frozen progress bar. A size-only check on existing files would miss in-place corruption that happens to keep the exact same byte count (rare on APFS flash storage; mitigate by keeping a manual *"Verify / Repair Files"* button or full-SHA toggle for troubleshooting, while always running `checkSHAIgnorePref:` on line 61 after any fresh download).
- **Scores:** Gain 6/10 | Effort 2/10 | Risk 1/10
- **How sure:** `proven` (every-launch full-file `NSData` read, single-threaded `CC_SHA1`, missing `@autoreleasepool`, and late progress observer are all directly verified in code; exact seconds saved depend on iOS page-cache warmth)
- **How to test on your iPad:** Reboot the iPad (or open several big apps to clear iOS file cache) so Minecraft's assets are cold on storage. Time from tapping **Play** to seeing the Mojang red splash screen (and check peak pre-JVM memory in `latestlog.txt` / Xcode Instruments) before and after this change, and also test deleting one asset file to confirm it still re-downloads and verifies SHA-1 cleanly.
- **What you can learn:**
  Reading 4,000 files into `NSData` without an `@autoreleasepool` inside a loop pins hundreds of megabytes of temporary RAM until the whole loop finishes.
  Verifying hashes once after download and checking fast `stat()` file sizes on repeat launches keeps safety without making every launch re-read half a gigabyte of storage.

---

## Round 5: New features and touch controls

*(Rejected during critique: controller-mod passthrough toggle for Controllify/MidnightControls (`AngelAuraMC/Amethyst-iOS#167`) — only helps external Bluetooth controller setups, not touch play; extra in-game live-settings drawer — Amethyst's existing Settings sheet already opens in-game via `Natives/SurfaceViewController+Navigation.m:150` and applies changes live in `Natives/LauncherPreferencesViewController.m:422`.)*

### 5.1 Fix & upgrade built-in iPad touch controls (`ControlJoystick.m`, `SurfaceViewController.m`)

- **What it is:** Fix real bugs in Amethyst's built-in touch controls and add four missing iPad touch essentials that work right away in vanilla and demo mode (no mods required): (1) fix the joystick dead-axis bug that stops you walking straight up/down/left/right and add `touchesCancelled:` so WASD never sticks after a notification or edge swipe; (2) add optional **auto-sprint on full forward joystick push** (holding `Left Control` past ~85% forward deflection, disabled while sneaking); (3) add a **separate touch-camera sensitivity slider** and an optional **right-half camera zone** so a slightly off-center left thumb doesn't steal `primaryTouch` and freeze camera aiming on the 11-inch screen; (4) add a **two-finger tap for Right-Click inside inventories/chests** (split stacks or place 1 item without reaching for a separate button), plus fix the typo `controll.hardware_hide` so unplugging a Bluetooth mouse restores touch controls.
- **Proof:** `Natives/customcontrols/ControlJoystick.m` (`callbackMoveX:Y:`, line 135 writes `if (xValue != 0 && yValue != 0)` instead of `||`, dropping straight-axis movement; no `touchesCancelled:` override anywhere in the file; lines 159–176 send only WASD with no sprint threshold). `Natives/SurfaceViewController.m` (`sendTouchPoint:`, lines 521–545 only multiplies `self.mouseSpeed` when `!isGrabbing && virtualMouseEnabled`, leaving in-game touch camera unscaled; `touchesBegan:`, line 995 lets any stray touch anywhere claim `primaryTouch`; `surfaceOnClick:` & `surfaceOnLongpress:`, lines 703–796 only send `GLFW_MOUSE_BUTTON_LEFT` in menus; line 223 typo `getPrefBool(@"controll.hardware_hide")`).
- **Counter-argument & traps:** Does not give Bedrock's tap-anywhere block breaking/placing (that needs Idea 5.3's Java-side mod). The two-finger menu tap must only fire when `!isGrabbing` and must be a quick tap so it does not conflict with the existing two-finger long-press keyboard toggle (`longPressTwoGesture`, line 163) or two-finger scroll (`scrollPanGesture`, line 170). Auto-sprint on full joystick push must be toggleable and automatically pause while Shift/Sneak is active so you don't sprint off bridges.
- **Scores:** Gain 7/10 | Effort 3/10 | Risk 2/10
- **How sure:** `proven` (every bug and missing control path is directly verified in `ControlJoystick.m` and `SurfaceViewController.m`)
- **How to test on your iPad:** In the demo world, push the joystick straight forward and pull down Notification Center mid-walk to confirm movement neither stalls on cardinal axes nor sticks after cancellation; push past 85% forward to verify auto-sprint (and confirm sneaking disables it); test aiming with your right thumb while tapping slightly outside the joystick with your left thumb; open a crafting table or chest and two-finger tap a stack to verify half-stack splitting.
- **What you can learn:**
  A single wrong boolean operator (`&&` instead of `||`) or a missing `touchesCancelled:` handler turns an otherwise solid touch joystick into frustrating stalls and stuck keys.
  Splitting camera look zones, look sensitivity, auto-sprint, and inventory right-click gestures bridges most of the gap between desktop mouse emulation and native tablet controls without needing mods.

### 5.2 Built-in Modrinth individual mod browser & per-instance mod manager (`ModrinthAPI.m`, `ModpackInstallViewController.m`)

- **What it is:** Reuse Amethyst's existing Modrinth API client to add a **Mods** tab/sheet per profile where you can search and download individual `.jar` mods (like Sodium, Lithium, EntityCulling, FerriteCore, VulkanMod) straight into that profile's `mods/` folder — auto-filtered by the profile's Minecraft version and loader — and toggle installed mods on/off (`.jar` <-> `.jar.disabled`) or delete them without leaving Amethyst for Safari and the Files app.
- **Proof:** `Natives/installer/modpack/ModrinthAPI.m` (line 16) already supports `project_type:mod` (`searchFilters[@"isModpack"].boolValue ? @"modpack" : @"mod"`) and parses `/v2/search` + `/project/<id>/version` download URLs and SHA-1 hashes, yet `Natives/installer/ModpackInstallViewController.m` (line 37) hardcodes `@"isModpack": @(YES)` and only installs full modpacks. Individual mod management is one of the highest-requested missing features on upstream Amethyst ([AngelAuraMC/Amethyst-iOS#198](https://github.com/AngelAuraMC/Amethyst-iOS/issues/198), [#275](https://github.com/AngelAuraMC/Amethyst-iOS/issues/275), PR [#142](https://github.com/AngelAuraMC/Amethyst-iOS/actions/runs/38294040823)).
- **Counter-argument & traps:** Does not raise FPS by itself, and its usefulness to you right now depends on confirming Fabric loads in demo mode (`PLAN.md` prerequisite). Installing individual mods without checking loader/version compatibility or required dependencies (like Fabric API) can crash the game at startup, so the browser must pass `["categories:<loader>"]` and `["versions:<mcVersion>"]` facets to Modrinth and inspect each version's `dependencies` array to prompt/install required libraries.
- **Scores:** Gain 7/10 | Effort 5/10 | Risk 2/10
- **How sure:** `proven` (existing `project_type:mod` API support and missing mod-manager UI are directly verified in code; practical value starts once Fabric runs on your iPad)
- **How to test on your iPad:** Once Fabric runs on your iPad, open the new Mods manager on a test profile, install one lightweight Fabric mod from Modrinth, verify the `.jar` lands in that profile's `mods/` folder with SHA-1 verified, launch to confirm it loads, then toggle it off (`.jar.disabled`) and confirm the next launch skips it cleanly.
- **What you can learn:**
  Checking what API code already exists in a codebase (`ModrinthAPI.m` already had `project_type:mod`) can cut a big feature's build time in half.
  Renaming `.jar` to `.jar.disabled` gives instant, reversible A/B mod testing on iPad without manually copying files back and forth in the Files app.

### 5.3 Add native `TouchController` iOS JNI bridge for true Bedrock-style touch controls

- **What it is:** Add a small C/JNI multi-touch ring buffer in Amethyst so the open-source **TouchController** Fabric/Forge mod can receive raw iPad finger positions (`AddPointerMessage` / `RemovePointerMessage`) — giving Minecraft Java Edition true Bedrock-style touch controls (tap or hold directly on any block on screen to break/place without aiming the center crosshair, native floating joystick, split-touch option, and touch-native inventory dragging).
- **Proof:** Verified `rg -i touchcontroller` has zero hits in Amethyst-iOS today. Proven working on iOS in [TouchController/TouchController#379](https://github.com/TouchController/TouchController/issues/379), where a community Amethyst-iOS fork bridged `IosSocketTransport` via an in-process JNI ring buffer (delaying each pointer remove by 1 render frame so fast taps never get dropped inside a single frame drain, plus a stale-touch sweep so buttons never stick).
- **Counter-argument & traps:** Requires a mod loader (Fabric/Forge/NeoForge) and the TouchController mod JAR, so it does **not** work in pure vanilla and depends on Fabric working in demo mode (`PLAN.md` prerequisite). It also couples the launcher to TouchController's message protocol across Minecraft/mod updates, making it higher effort and maintenance than Idea 5.1's launcher-native touch upgrades.
- **Scores:** Gain 8/10 | Effort 6/10 | Risk 4/10
- **How sure:** `likely` (already proven working on an Amethyst-iOS fork in `TouchController#379`, though not yet tested on this fork or in demo mode)
- **How to test on your iPad:** After confirming Fabric loads on your iPad, install the matching TouchController Fabric JAR into `mods/`, enable the TouchController bridge toggle in Control settings, enter the demo world, and test tapping directly on off-center blocks to break/place, quick-tapping HUD buttons (inventory/chat/pause), and dragging items in inventory without stuck touches.
- **What you can learn:**
  Launcher-side touch overlays can only fake desktop mouse and keyboard events, which is why vanilla Java forces you to aim the center crosshair at everything.
  Passing raw multi-touch pointer IDs into a lightweight Java mod via a shared ring buffer unlocks true mobile-native controls inside a desktop game engine.


