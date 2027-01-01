# Minecraft Caps Lock experiment for KWin 6.8.3

**Private virtual seat only. No desktop installer.** This test checks whether a
single Caps press can change camera perspective without changing capitalization.
The patch requires a virtual output, a named private socket, zero input devices
and synthetic events. It deliberately ignores real keyboards.

## Rebuild in a disposable directory

Use matching KDE development headers, Qt 6, GCC with C++23, Ninja, CMake,
plasma-wayland-protocols and the upstream KWin build dependencies. The test
used the Arch Linux layout with OpenJDK 27, XWayland, Mesa software rendering,
Bubblewrap and a private D-Bus session. No game or Java binaries are included.
Download the unmodified sources from KDE's stable Plasma and Frameworks archives.

```sh
echo 'fd5cb783f220ea4526a9afee2f72b582c3e87ef7f91b19bc5c7a6662ffe7fbdc  kwin-6.8.3.tar.xz' | sha256sum -c -
echo '305f4e2b82eb073be6ac3e50ace85578b3c0c409be262ccc51d445449e3d9312  extra-cmake-modules-6.32.0.tar.xz' | sha256sum -c -
tar xf kwin-6.8.3.tar.xz
tar xf extra-cmake-modules-6.32.0.tar.xz
patch -d kwin-6.8.3 -p1 < caps-exact.patch
bash configure.sh
ninja -C build -j2 kwin_wayland
bash compile-id.sh
export PRISM_ROOT=/path/to/PrismLauncher
export PRISM_LIB="$PRISM_ROOT/libraries"
source java-lib.sh
javac --release 21 -cp "$legacy:$modern:$next" Bind.java Legacy.java Modern.java Next.java
```

Extract the matching Linux LWJGL 2 native libraries into a local native/
directory. Run from this directory on a machine with adequate free space.
The scripts use local build and dependency prefixes. Do not install KWin,
replace a system library or export the test plugin path to a login session.

```sh
bash compare.sh stock
bash compare.sh private
```

Check six successful exits and one press/release per window. Stock toggles
the lock bit for every window. In the private build only registered windows
preserve the bit. Each control uses the same Java executable without a lease.
The game-test folder holds the separate virtual-seat driver source used for
offline game checks. It requires a purpose-built disposable launcher environment
with only a synthetic world, the exact verified launcher child, and reviewed
menu positions. Never load this driver on a desktop. No game files, credentials,
account configuration or private launcher scripts belong here.

## Evidence and limits

In isolated offline game copies, 1.8.9 Pylon, 1.21.11 GLFW and 26.4 SDL each
cycled first person, rear, front, first person on three simulated presses.
Caps stayed off throughout. Legacy used key 58 without Replay Mod. The modern
copies used key.keyboard.caps.lock, overriding F5 only in the 26.4 test copy.
The rule covers the focused game including chat. Physical keyboard handling,
a real lock screen and production crash recovery have not been verified.

## Activation and rollback

The default is stock Plasma. There is no production activation in this backup.
Exit the isolated test to discard its session. Check the normal login still
uses the packaged plasma-kwin_wayland.service and kwin_wayland_wrapper without
a custom drop-in. No reboot or desktop restart is needed for these tests.

A production revision must validate the exact compositor build, bind a trusted
launcher process lifetime to the focused game surface, pair events by device,
and test unplug, focus, lock, crash and two keyboards. Keep stock login available
as a separate choice. On any mismatch use stock. Never remove the virtual checks
to turn the test into a desktop remap. Rebuild and retest for each KWin update.

KWin source and its patch follow GPL-2.0-or-later. No redistribution of game
assets or proprietary software is intended.
