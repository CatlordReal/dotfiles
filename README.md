# Dotfiles

macOS: [Celeste Wallpapers](macos/celeste-wallpapers/) provides a menu bar slideshow, strawberry cursors, fades, and a native Focus Filter. Its installer is separate from Linux setup.

Neovim supports [time-based Catppuccin rotation, C++ runners, and a dotfiles updater](docs/neovim-controls.md). The leader key is Space. [Tree-sitter uses the new API](docs/treesitter-main-migration.md), requiring Neovim 0.12+ and Tree-sitter CLI 0.26.1+.

`linux-setup.sh` installs every Linux-supported configuration in this repository on Kali Linux. It installs missing APT packages, a verified JetBrainsMono Nerd Font when a terminal is selected, configuration files, and Neovim plugins.

```sh
git clone https://github.com/CatlordReal/dotfiles.git
cd dotfiles
./linux-setup.sh --dry-run
./linux-setup.sh
```

Default components: Neovim, Kitty, Alacritty, CAVA, btop, Lazygit, Yazi, Zsh, tmux, Powerlevel10k configuration, Starship, and Espanso. Optional packages unavailable in configured APT repositories are reported and skipped; their configuration is still installed.

CAVA uses the default playback output (not the microphone) with a Catppuccin gradient. Install only its config with `./linux-setup.sh --components cava`. Hyprlust-specific desktop palette coordination is managed separately in the Hyprlust source overlay.

## Existing dotfiles

Existing targets stay untouched by default. Use `--backup-existing` to move each existing target to a timestamped sibling before installing its replacement. A failed configuration install restores every moved target.

```sh
./linux-setup.sh --components nvim,kitty --backup-existing
./linux-setup.sh --no-packages --no-neovim-bootstrap
```

Use `./linux-setup.sh --help` for all options.

## Existing Neovim colourschemes

Both import modes require the `nvim` component. When `~/.config/nvim` already exists, they also require `--backup-existing` so the source is preserved before replacement.

Copy complete runtime roots into Neovim's data directory for a local snapshot:

```sh
./linux-setup.sh --components nvim --backup-existing --copy-existing-colorschemes
```

Reference existing configuration and Lazy plugin runtime roots without copying them:

```sh
./linux-setup.sh --components nvim --backup-existing --register-existing-colorschemes
```

`--theme-source-config PATH` and `--theme-source-data PATH` select non-default sources. Copy mode preserves symlinks inside each runtime root; register mode keeps absolute source paths. Missing or stale registered roots are skipped safely when Neovim starts.

Imported themes appear under **Imported** in the persistent picker. `<leader>cc`, `<leader>uC`, `:ColorTheme`, and `:ColorThemeSet THEME` change Neovim's colour scheme and sync Kitty's colours. They do not control opacity, wallpaper, a window manager, a top bar, or any other desktop setting.

## Tests

```sh
bash -n linux-setup.sh tests/test-linux-setup.sh tests/test-nvim-colorschemes.sh tests/test-nvim-treesitter-cli.sh
tests/test-linux-setup.sh
tests/test-nvim-treesitter-cli.sh
tests/test-nvim-colorschemes.sh
luac -p nvim/init.lua nvim/lua/imported_colorschemes.lua
zsh -n zshrc
nvim --headless -u NONE -i NONE -l tests/test-treesitter-migration.lua
nvim --headless -u NONE -i NONE -l tests/test-theme-rotation.lua
nvim --headless -u NONE -i NONE -l tests/test-cpp-runner.lua
nvim --headless -u NONE -i NONE -l tests/test-cpp-terminal.lua
python3 tests/test-dotfiles-update.py
nvim --headless -u NONE -i NONE -l tests/test-dotfiles-update.lua
```

Automatic package installation intentionally supports Kali only. `--no-packages` provides a configuration-only path on other Linux distributions. The installer refuses macOS; Neovim and Kitty configuration remains portable and can be installed separately there.

## Shell listings and writing tools

`ls` uses eza icons when eza is installed. `ll` adds details and Git status,
`la` includes hidden files, `lla` combines both, and `lt` shows a two-level tree.
Use `command ls` for the system command. Restart the shell after updating.
macOS: `brew install eza`; the Linux installer attempts the optional eza package.
A Nerd Font is needed to display the icons.

Neovim enables British English spellcheck for `.txt` and Markdown. Toggle it
with `<leader>us`; use `z=` for suggestions. `<leader>wc` or `:WritingCount`
opens counts for characters, whitespace-delimited words, paragraphs and lines.
Visual mode counts selected whole lines. See [writing tools](nvim/docs/writing-tools.md).
Kitty uses its native cursor trail; Neovim's extra cursor animation remains on
in other terminals. Literal braces work in `:%s/{}//g`; repetition uses
Vim's default-magic escaped form, for example `:%s/a\{2}/X/g`.

The [portable Codex bundle](codex/INSTALL.md) includes global instructions,
custom skills, settings and a tool inventory. Review and merge it when installing;
it excludes authentication, conversations, caches and machine-specific trust.

## Shell prompt face

The Powerlevel10k prompt uses `:3` by default. In Neovim normal mode, press `Space` then `3` to toggle it. WhichKey shows **Toggle :3 prompt** under Space. Run `prompt-face on`, `prompt-face off`, `prompt-face toggle`, or `prompt-face status` in zsh. Neovim provides the same controls through `:PromptFace on`, `:PromptFace off`, `:PromptFace toggle`, and `:PromptFace status`. The setting is shared through `${XDG_STATE_HOME:-$HOME/.local/state}/prompt-face/state`; an open shell picks up changes at its next prompt.

### Aligned prompt face in Kitty

The original two-cell companion font is in [`kitty/slate-prompt-face`](kitty/slate-prompt-face). Opt in on Linux or macOS with Python 3.8 or newer (independent of the Linux package installer):

```sh
python3 kitty/slate-prompt-face/install.py --dry-run
python3 kitty/slate-prompt-face/install.py
python3 tests/test-slate-prompt-face.py
```

The installer copies the bundled font into the user's font directory (`$XDG_DATA_HOME/fonts/SlatePromptFace`, defaulting to `~/.local/share/fonts/SlatePromptFace`, or `~/Library/Fonts` on macOS), and adds the companion include to Kitty's configuration (`$KITTY_CONFIG_DIRECTORY`, or `$XDG_CONFIG_HOME/kitty`, defaulting to `~/.config/kitty`). It preserves existing settings and leaves identical files untouched; conflicting assets and symlinked Kitty profiles are refused. For linked profiles, manually install `SlatePromptFace-Regular.ttf` as a user font and add `include slate-prompt-face/kitty-face.conf` before existing settings. To disable the feature, remove the include line (or set the ASCII override below). Open a new Kitty tab after reloading its configuration. Only the two prompt glyphs use the companion. Other terminals keep ASCII `:3`. Set `SLATE_PROMPT_FACE_GLYPHS=ascii` to use ASCII in a supported terminal too. For tmux sessions shared between different terminal apps, use ASCII if any client lacks the companion font.
