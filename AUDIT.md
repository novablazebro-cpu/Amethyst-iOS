# Bug and performance audit, 26 December 2026

This covers `main` at `f98c413` and the MobileGlues version it pins (`f0fb4d3`). I also checked it against `PLAN.md` and `IDEAS.md` on the `nova/*` branches, so it lists what is new, what those files got wrong, and what I could prove by running code.

The audit itself changed no app code. The fixes came later and are listed in section 8. Nothing here was tested on an iPad, and there are no FPS claims. Timings come from a Linux x86 machine with a fake graphics driver, so only the ratios and counts mean anything.

How sure each item is:

- **Ran it**: I ran the real code, or a small copy of the exact lines, and saw the bug.
- **Read it**: the code is plainly wrong, but I did not run it.
- **Conditional**: the code is wrong, but it only matters in the situation described.

## 1. Sodium takes the slowest drawing path on iPad

This is the most important finding for high chunk distances. It also means step 3 of `PLAN.md` would do nothing as written.

Sodium draws chunks with one large call, `glMultiDrawElementsBaseVertex`. "Base vertex" is a number added to every index, so many chunk sections can share one buffer. MobileGlues picks how to run that call from what the driver offers. The driver here is ANGLE, which turns OpenGL into Apple's Metal.

`PLAN.md` says MobileGlues splits the batch into one `glDrawElementsBaseVertex` call per piece. It can't, because this ANGLE build does not offer that call:

- In the shipped `libGLESv2`, the Metal version of `drawElementsBaseVertex` is two instructions that return an error code. It draws nothing.
- The two base-vertex extension flags are never set in the binary. I matched ANGLE's source (`6024e9c05548`, the commit named inside the binary) to the byte offsets, and nine other flags land exactly where the source says they should.
- The highest OpenGL ES version it reports is 3.0, so indirect drawing is not available either.
- ANGLE hides its multi-draw extensions from normal apps because they are emulated on Metal.

With none of those available, MobileGlues falls back to its `DrawElements` mode (`settings.cpp`, `init_settings_post`). For every chunk section, on every frame, `multidraw.cpp` lines 146 to 218 create a buffer, read the section's indices back, add the base vertex on the CPU, upload a new copy, draw it and delete the buffer.

I ran that code on a batch of 2,000 sections with 1,536 indices each:

| | Current path |
|---|---|
| Driver calls per batch | 18,002 |
| Read back | 12.3 MB |
| Uploaded again | 12.3 MB |
| CPU time in MobileGlues, no optimization | about 3.4 ms |
| CPU time in MobileGlues, `-O3` | about 0.5 ms |

The time ANGLE and Metal spend on those 18,002 calls is not included, and it is probably larger. At 60 FPS a frame has 16.7 ms.

The newest MobileGlues (`e341beb`) stops creating and deleting the buffers, but it still reads back and uploads every section. Updating helps and does not solve it.

### Check it on the iPad first

This needs no new build. Start a 1.17 or newer version with the Auto or MobileGlues renderer, then search `latestlog.txt` for these lines:

```
Not Detected GL_EXT_multi_draw_indirect!
    -> DrawElements (Auto detected)
```

If the second line says anything else, this section is wrong and I would need to see the log.

### Fix

The Metal backend does have a working call for this, `glMultiDrawElementsInstancedBaseVertexBaseInstanceANGLE`. It adds the base vertex on the GPU, with no copying. ANGLE hides it unless a feature is switched on. Two changes have to ship in the same build:

1. In `init_loadDefaultEnv`, set `ANGLE_FEATURE_OVERRIDES_ENABLED` to `alwaysEnableEmulatedMultidrawExtensions`.
2. Patch MobileGlues to use that call when `GL_ANGLE_base_vertex_base_instance` is listed, and to ignore `GL_EXT_multi_draw_indirect` below ES 3.1.

Do not set that variable by itself, including in the app's environment variable setting. It also reveals `GL_EXT_multi_draw_indirect`, which the pinned MobileGlues then picks even though ES 3.0 can't use it. I simulated this and it crashes on the first Sodium draw by writing to address zero.

ANGLE still loops over the sections internally, so this removes the copying and most of the calls, not the drawing cost.

## 2. MobileGlues is built without optimization

Ran it. I ran the project's own cmake command. The build type is empty and every C++ file compiles with no `-O` flag. `--config RelWithDebInfo` does nothing with Makefiles. `PLAN.md` step 1 already fixes this correctly.

The expected gain depends on the game. Simple calls went from about 46 ns to 15 ns for a group of four. For vanilla, with 3,000 sections on screen, that is only about 0.1 ms per frame on my machine. Sodium's fallback path above gains more, about 3 ms per 2,000 sections. If step 1 barely changes vanilla, that is the expected result and not a failed build.

## 3. New bugs

These are not in `PLAN.md` or `IDEAS.md`.

| # | Bug | Where | How sure |
|---|---|---|---|
| 1 | A game that needs Java 25 is started with Java 17. The loop finds nothing new enough, but the old value is still set, so the "missing runtime" message never appears. Java 25 is bundled but missing from the default list. | `LauncherPreferences.m` 105-118, `PLPreferences.m` 57-59 | Ran the logic |
| 2 | `glfwGetCurrentContext()` always returns 0. The variable is `static` in a header, so each file has its own copy. Old-version code (`Display.isCurrent`) relies on it. | `ctxbridges/bridge_tbl.h` 25 | Ran it |
| 3 | After a tap, the wrong mouse button can be released. The code checks which mode the game is in again 33 ms later. Tapping a chest presses right, then releases left. I don't know if players can see an effect. | `SurfaceViewController.m` 706-711 | Read it |
| 4 | Controller walking can stop working after a menu. If you let go of the stick while a menu is open, the old direction is remembered, and pushing the same way again sends nothing. The camera can also drift, because each stick ignores being released in the other mode. | `input/ControllerInput.m` 143-186 | Read it |
| 5 | Passing null to a GLFW callback setter clears the Java side only. The native side keeps the old pointer, and an event after the callback is freed can crash. | `GLFW.java` 631-788 | Read it |
| 6 | At startup the window-size callback is never called. The code calls the framebuffer one twice. | `input_bridge_v3.m` 431-433 | Read it |
| 7 | Merging mod loader libraries compares name prefixes, so `asm` can replace `asm-tree`. It depends on the order of the list. The Java side compares correctly. | `MinecraftResourceUtils.m` 29 | Ran the logic |
| 8 | Hiding the session ID in the log can write up to 11 bytes past the buffer when the text falls at the end of a read. | `main.m` 175-178 | Ran it |
| 9 | Every `glClear` is sent twice. The current MobileGlues has already fixed this. ANGLE may merge the two, so the cost is unknown. | MobileGlues `gl/gl.cpp`, `glClear` | Read it |
| 10 | On a hardware keyboard, the apostrophe, End, Insert, numpad dot and Command keys are not mapped. Typing an apostrophe in chat still works. | `input/KeyboardInput.m` | Read it |
| 11 | Resize events use a Java environment saved from the loading thread. That is only valid on that thread, so versions that run the game on another thread could crash when resized. | `input_bridge_v3.m` 262 | Conditional |
| 12 | With Auto RAM on, the memory limit is still worked out from the manual slider and can end up below the heap size. This needs a private entitlement, so it affects TrollStore and jailbreak installs. | `SurfaceViewController.m` 299-310 | Conditional |

Bug 1 matters for the plan, because the Vulkan test in step 3 uses Minecraft 26.2, and as far as I know the 26.x versions need Java 25. Until it is fixed, open the Java runtime manager in settings and tap the Java 25 entry once.

## 4. Known bugs I confirmed by running them

These are already in `IDEAS.md`.

- **Lost touches and key releases.** With the real queue code and slow callbacks, 4% to 27% of events disappeared. My test was harsher than normal play, so expect far fewer, but a lost release is a stuck key. This is an input bug and will not raise FPS. The 7/10 gain in `IDEAS.md` is too high as a performance score.
- **`tinygl4angle` writes one byte too many** for shaders with no `#version` line. A memory checker caught it.
- **The Forge splash setting never changes.** The replacement is applied to the file path, not the file's text.
- **`libopenal.dylib` is an unoptimized build.** The compiled audio filter copies every value to memory and back, which is what `-O0` code looks like. Audio runs on its own thread, so replacing it saves heat and CPU more than render time.
- **The `controll.hardware_hide` typo** is real.

## 5. Corrections to the existing notes

- **`PLAN.md` step 3** describes the wrong current path, and its "only if the driver lists it" check would never pass. See section 1.
- **`IDEAS.md` 6.5** says opening ANGLE directly makes `GL_ANGLE_multi_draw` available. It doesn't, because ANGLE hides that extension too.
- **`IDEAS.md` bug 17** says adding `Release` gives the new MobileGlues `-O3`. The new version adds `-O2` afterwards, and the last flag wins. The difference is small, but the check in `nova-build.yml` would report `-O3` when the real level is `-O2`.
- **`IDEAS.md` bug 1** (`getEntitlementValue`) is a real mistake, but for true/false entitlements the system objects are never freed. It is unlikely to be behind random crashes.

## 6. More performance ideas

Neither is proven to help on an iPad.

**Smaller Java objects.** The launcher always passes `-XX:-UseCompressedClassPointers`, because reserving the space it needs fails on free developer accounts. On desktop Java 21, turning it off made a test full of small objects use 21% more heap (143 MB against 173 MB). It also disabled Java's shared class archive, which speeds up startup. The default reservation is 1 GB, and `-XX:CompressedClassSpaceSize=128m` cut it to 128 MB in my test. It might fit on iOS at that size. It could also refuse to start, and the code says the flag is currently broken on Java 25. Try it on Java 21, on its own branch. More free heap means fewer pauses at 16 chunks, not a higher peak FPS.

**Mipmaps.** The launcher sets `mipmapLevels:0` on new installs. Mipmaps are smaller copies of textures for distant blocks, and GPUs usually read them more cheaply. Set it to 4 in the game's video settings and compare GPU time at 16 chunks. This needs no build, and it won't help if the CPU is the limit.

## 7. Suggested order

1. Check the two log lines from section 1.
2. Get iPad numbers for the two builds that already exist (steps 0 and 1). Everything else depends on them.
3. Do step 2, the MobileGlues update.
4. Do step 3 with the fix from section 1. This is the change I expect to matter most with Sodium.
5. Fix the input queue and bugs 1, 3 and 4 as separate small commits.
6. Continue with steps 2b and 4 onwards.

## 8. What is fixed on this branch

One commit per topic, so a bad one can be reverted alone. None of it has run on an iPad yet.

| Commit | Covers | How it was checked |
|---|---|---|
| Stop losing input | Lost touches and keys | The real queue code with three senders and two windows, under a race checker. 0 lost and 0 doubled, against 4% to 27% lost before |
| Make the GLFW stand-in behave like GLFW | Bugs 5, 6, 11, and `IDEAS.md` 9, 10, 11 | Compiled only |
| Fix launcher Java bugs | Forge splash, JNA check, JNA agent, Vulkan leaks, build race | Agent and file reading ran on Java 8. The jars have the same contents as before |
| Fix stuck and wrong touch and controller input | Bugs 3, 4, 12, both joystick bugs, the mouse typo, unmapped buttons | Compiled only |
| Map missing hardware keys | Bug 10 | Compiled only |
| Use Java 25 when a game needs it | Bug 1 | Compiled only |
| Compare full library names | Bug 7 | Compiled only |
| Share the current GL context | Bug 2 and the Zink resize crash | Compiled only |
| Fix the clipboard crash and broken emoji | `IDEAS.md` 2 | Compiled only |
| Stop the log from stalling the game | Bug 8 and the forced writes | Compiled only |
| Fix memory errors in the ANGLE shader wrapper | `IDEAS.md` 6 | The real file under a memory checker. The old one fails, the new one is clean |
| Clean up unsafe system calls | `IDEAS.md` 1, 4, 5, 7 | Compiled only |
| Draw Sodium chunks with one driver call | Section 1 and bug 9 | Real MobileGlues code with a fake driver. Both paths draw the same vertices, with 1 call where there were 18,002 |

"Compiled only" means exactly that. Those need a look on the iPad.

### Comparing the Sodium fix in a single build

Add this line to the custom environment variables in the app to turn the new path off, and remove it to turn it back on:

```
ANGLE_FEATURE_OVERRIDES_ENABLED=
```

When the new path is in use, `latestlog.txt` says `glMultiDrawElementsBaseVertex uses the ANGLE batch call` the first time Sodium draws. If chunks are missing or flicker, turn it off and tell me.

### Not fixed

- `libopenal.dylib` needs a fresh optimized build of OpenAL Soft for iOS.
- `glfwWaitEventsTimeout` is still empty, so FPS caps keep a core busy. Step 4b of the plan wants that behind a switch and after step 4.
- The fake controller that is always reported as connected. It is unclear whether something depends on it.
- The new MobileGlues builds with `-O2`. That only matters after step 2.

Step 2 will replace the MobileGlues files, so the patch in `patches/mobileglues` will stop applying and the build will say so. The batch call then has to be ported to the new version.
