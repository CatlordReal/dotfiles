# Hyprlust session tools

For the existing Hyprlust Lua configuration.

```sh
python3 hyprlust/session-tools/install.py --dry-run
python3 hyprlust/session-tools/install.py
```

- Super+C: open or focus ChatGPT without altering a fullscreen editor.
- Super+Alt+P / **Desktop Sessions**: switch to or end an inactive graphical session. Ending one requires confirmation and rechecks the active session before acting.
- Theme changes still finish when SwayNC is unavailable; the cursor and Kitty update independently.
- Apple Music TUI uses the bundled Chromium Qt X11 backend in Hyprland. Firefox and all other applications are unaffected.

Use **Log out**, rather than switching users, to avoid retaining an unwanted previous session. The session menu never terminates the active desktop. The installer backs up changed files, refuses divergent configuration and doesn't restart the session.

- Includes the official [Catppuccin KDE Latte Lavender](https://github.com/catppuccin/kde) colour scheme from commit `6606b5179cfc1e9ba5c3b6b70e15c468e2dddca2`; installation does not apply it. Its upstream licence is included.

Light palettes override the previously black bar and update the Hyprlust-only GTK preference and XSettings. Stock Catppuccin wallpaper families follow the selected flavour (preserving rings or waves); custom wallpapers stay unchanged. ChatGPT's saved appearance changes with the theme; the running app needs to be reopened.
