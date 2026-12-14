# Slate :3 in Apple Terminal

Apple Terminal doesn't have Kitty's per-character font map. This opt-in generator
copies an already installed JetBrains Mono Nerd Font family and adds the three
Slate glyphs at U+EFFD, U+EFFE and U+EFFF to the renamed copy. Normal letters keep the
original outlines and spacing. The colon and three are closer together without
changing the two-column advance. Stock fonts, Kitty, shell configuration and
Terminal defaults are not edited.

Requires macOS, Python 3, FontTools, the four installed
`JetBrainsMonoNerdFont-{Regular,Bold,Italic,BoldItalic}.ttf` files, and the
Powerlevel10k prompt-face hook already used by the dotfiles. Run the builder:

```sh
python3 macos/terminal-prompt/build.py --profile Pro --output ~/Downloads/slate-terminal-profile
```

Install the four generated fonts with Font Book and import the generated
`.terminal` file. The profile uses a pale solid block cursor and starts zsh with
the existing glyph capability flag. Other profiles keep the previous settings.
Switch with `prompt-face cat`, `prompt-face :3`, or `prompt-face off`. In
Neovim use Space → c → c → Prompt or Space → c → Shift+P to cycle styles. If an earlier
Slate Terminal Mono revision is already loaded, reopen Terminal when convenient
to pick up the replacement glyphs. The SVG is the artwork preview; the font contains the single-cell cat glyph.
