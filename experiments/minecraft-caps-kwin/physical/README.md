# Physical Caps candidate for KWin 6.8.3

Staged source only. The default selection is stock. This replaces the earlier
virtual patch, never stack the two. Do not install the test plugin or put
experimental library paths into a desktop environment.

## Rebuild and compare

Start with the verified upstream archives and dependencies in the parent README.
Work from the parent directory, with a clean KWin 6.8.3 tree. Instead of
applying caps-exact.patch, use these commands.

```sh
patch -p1 -d kwin-6.8.3 < physical/physical.patch
cp physical/caps_policy.h kwin-6.8.3/src/
bash configure.sh
ninja -C build -j2 kwin_wayland
mkdir -p physical/prod physical/seam
cp -L build/bin/libkwin.so.6 physical/prod/libkwin.so.6
echo 'set_source_files_properties(keyboard_input.cpp PROPERTIES COMPILE_DEFINITIONS CAPS_ISOLATED_WITNESS)' >> kwin-6.8.3/src/CMakeLists.txt
ninja -C build -j2 kwin_wayland
cp -L build/bin/libkwin.so.6 physical/seam/libkwin.so.6
g++ -std=c++20 -Wall -Werror physical/test.cpp -o physical/check
physical/check
python3 -B physical/preflight.py --test
python3 -B physical/preflight.py
```

The second build is virtual-only. Keep both out of system directories. Compile
the parent Java witnesses and parent dispatch plugin as in the parent README,
then run from the parent directory with PRISM_ROOT set and native/ populated.

```sh
for variant in stock prod seam exit; do bash physical/run.sh "$variant"; done
```

The RAM build reused the exact 6.8.3 build objects and compiler arguments,
recompiling keyboard_input.cpp and relinking each variant separately. The
full rebuild recipe above has not been run from scratch. The driver never
opens an input device. Its test-only branch requires a live direct test
child, the private virtual seat, exact Java executable, cwd and matching focus.

## Evidence

The policy passed all 2,048 eligibility masks and 4,096 press, repeat,
handoff and release sequences. The separate virtual KWin runs used LWJGL2,
GLFW and SDL test windows. Each got one press and release. The test seam
preserved lock state in registered windows and left ordinary toggling intact
in controls. Production code rejected synthetic input as intended. Three
simulated crashes while held left the lock bit unchanged on release in a
different window. Original actual Minecraft screenshots tested the previous
virtual prototype. No physical keyboard result is claimed for this revision.

## Opt-in specification and fallback

The candidate requires a direct child of /usr/bin/prismlauncher with a live
PID descriptor, a matching XRes or Wayland owner and one exact pair of
absolute paths. The proposed private session environment uses
KWIN_MC_CAPS_OPT_IN=6.8.3 and KWIN_MC_CAPS_PAIRS containing one absolute
Minecraft working directory and canonical Java executable per line, separated
by a single tab. Never publish personal paths. Missing identity, unsupported
layouts, inactive sessions, virtual devices or uncertain focus default to
ordinary Caps. This is a whole-focused-game rule including chat. It does not
read keystroke history, process arguments or account data.

The preflight is a read-only policy checker. It pins the stock 6.8.3-2.1
package and three binaries. No physical build is enrolled. The test covers
seven refusals and a hypothetical success, not a login or crash supervisor.
Keep the existing stock Plasma session and packaged wrapper untouched. A
future opt-in login must be separate, reject mismatched binaries before
launch, and default to stock after a failed attempt. Roll back by choosing
the unchanged stock session with no candidate environment. No service
override or loader setting is installed by this directory.

Before enrollment, use a separately approved physical test session. Verify
direct Prism parent and Java paths in each profile, check whether a remapper
presents only a virtual keyboard, verify both initial lock states, focus loss,
screen lock, suspend/resume, simultaneous keyboards and unplug while held.
Libinput aggregates first press and final release across keyboards. Removal
of the last keyboard clears the pair, but unplug while another keyboard
remains needs physical confirmation. Do not admit arbitrary emulated input
or relax process checks to work around an unsupported setup.
