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
