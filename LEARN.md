# LEARN

What we found, why it matters, and how to check it yourself. Newest lessons go at the bottom.

**For agents:** after each step, add one lesson in this format. Use plain words, explain every new term, and keep it under 200 words. Write what really happened, including failures.

> ### Title
> **What we found:**
> **Why it matters:**
> **How we found it:** the exact command or file, so Nova can repeat it
> **Try it yourself:** one small thing to do
> **Question:** one question, with the answer hidden in a `<details>` block

---

### 1. Frame time beats FPS
**What we found:** at 60 Hz, each frame has 16.7 ms. A 17 ms frame misses its slot and waits until 33.3 ms, which is 30 FPS.

**Why it matters:** being slightly late can halve your FPS. That is why Sodium can fall from 60 straight to 30.

**How we found it:** 1000 ms ÷ 60 = 16.7 ms.

**Try it yourself:** turn on the Performance HUD and watch frame time instead of FPS.

**Question:** with vsync on, what FPS does a 34 ms frame give?

<details><summary>Answer</summary>20 FPS. It misses the 33.3 ms slot and waits for 50 ms.</details>

### 2. The compiler was not trying
**What we found:** MobileGlues, which translates the game's drawing commands for the iPad, is built without optimization.

**Why it matters:** `-O0` turns code into machine code almost line by line. `-O3` rewrites it to run faster. Same code, different speed.

**How we found it:** read `dep_mg` in the `Makefile`. It never sets `CMAKE_BUILD_TYPE`, and CMake adds no `-O` flag without one.

**Try it yourself:** in the step 1 build, open the step called "Check MobileGlues optimization". (An earlier version of this lesson said to search the build log. That was wrong: the log hides the flags.)

**Question:** why build the unchanged app first?

<details><summary>Answer</summary>So you have a baseline. Without it, you cannot tell what the change did.</details>

### 3. Why Sodium struggles on iPad
**What we found:** Sodium sends hundreds of chunk pieces in one batch. On iPad, that batch is split into one driver call per piece.

**Why it matters:** every call costs CPU time, and one thread makes them all. This is our main suspect, not proven yet.

**How we found it:** read `init_settings_post` in the MobileGlues `config/settings.cpp`, then the ANGLE source, which offers only OpenGL ES 3.0 on Metal.

**Try it yourself:** compare FPS with and without Sodium in the same spot.

**Question:** if one thread does all the drawing, why won't 5 cores give 5 times the FPS?

<details><summary>Answer</summary>The other cores cannot share that thread's work, so the slowest thread sets the speed.</details>

### 4. Chunks grow with the square
**What we found:** a render distance of `r` loads `(2r + 1)²` chunk columns: 289 at 8, 625 at 12 and 1,089 at 16.

**Why it matters:** going from 8 to 16 is almost 4 times the work, not 2 times.

**How we found it:** you are in the middle of a square that is `2r + 1` chunks wide.

**Try it yourself:** work out the number for 10 chunks.

**Question:** which costs less, raising render distance or simulation distance?

<details><summary>Answer</summary>It depends on the limit. Render distance mostly costs drawing and memory. Simulation distance costs CPU, because mobs and crops keep running.</details>

### 5. Speed is not ping
**What we found:** a fast hotspot can still show 93 ms to Mumbai.

**Why it matters:** speed is how wide the road is. Ping is how long the drive takes. Minecraft needs little speed.

**How we found it:** about 1,700 km each way at roughly 200,000 km per second in fibre is 17 ms at the very least. Cable detours and the mobile network add the rest.

**Try it yourself:** run Speedtest against a Mumbai server on the phone, then on the iPad.

**Question:** would 10 times more speed lower your ping?

<details><summary>Answer</summary>Barely, unless something was already filling the connection.</details>

### 6. "Unchanged" does not mean "works"
**What we found:** the original code did not compile on GitHub's Mac. The app uses an iOS 26 feature, but that Mac defaulted to Xcode 16.4, whose SDK stops at iOS 18.5. An SDK is Apple's list of everything an app may use. The code was fine and the tools were too old.

**Why it matters:** if we had skipped this build, step 1 would have hit the same error and we would have blamed our own change.

**How we found it:** the first try failed with no log, because GitHub had no free Mac. The second try reached the compiler. In its log we searched for `error:`. The first error was a missing header in `JavaLauncher.m`. Fixing it revealed the second, `sharesBackground` not found, which showed the real cause.

**Try it yourself:** open a failed run on the Actions tab, open "Build", and search for `error:`. Read the first one, not the last. Later errors are often caused by the first.

**Question:** a job fails with no steps and no log. Is your code broken?

<details><summary>Answer</summary>You cannot tell. Nothing ran, so nothing was tested. Run it again.</details>

### 7. One line to wake up the compiler
**What we found:** adding `-DCMAKE_BUILD_TYPE=Release` to `dep_mg` takes MobileGlues from 0 of 30 C++ files with `-O3` to 30 of 30.

**Why it matters:** this code runs on every drawing command. Faster code there could shorten frame time, but only if the CPU is the limit. We have no iPad numbers yet, so we do not know the gain.

**How we found it:** CMake writes every compile command to `compile_commands.json`. We counted `-O3` in that file before and after.

**Hidden bugs:** C++ lets the compiler assume your code never breaks certain rules, such as forgetting a `return`. Breaking one is called undefined behaviour. It can seem fine at `-O0` and fail at `-O3`. We turned the warnings on and found old mistakes, but none that `-O3` clearly makes worse.

**Try it yourself:** in the build, open "Check MobileGlues optimization" and read the count.

**Question:** the GPU is the limit and you make the CPU code twice as fast. What happens to FPS?

<details><summary>Answer</summary>Almost nothing. The CPU just waits longer for the GPU.</details>

### 8. One number instead of 18,000 calls
**What we found:** Sodium keeps many chunk sections in one big buffer. Each section's index list starts counting at 0, so the driver has to add an offset, called the base vertex. The iPad's driver offers no simple call for that, so MobileGlues rewrote every index on the CPU, every frame.

**Why it matters:** in a test with 2,000 sections, that took 18,002 driver calls and about 25 MB of copying. Asking the GPU to do the addition took 1 call and no copying.

**How we found it:** the plan assumed the driver could do it. We opened the driver file we ship and found that the function only returns an error.

**Try it yourself:** search `latestlog.txt` for `ANGLE batch call` after entering a world with Sodium.

**Question:** we counted calls with a fake driver. Why is that not proof of more FPS?

<details><summary>Answer</summary>The fake driver does no drawing. The real one still loops over every section, and the GPU still has the same work. Only the iPad can say how much time is saved.</details>
