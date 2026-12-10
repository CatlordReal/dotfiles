#!/bin/sh
# iSH/Alpine bootstrap. Run from a trusted checkout: sh install-ish.sh
set -eu

packages=1
dry_run=0
for arg do
    case "$arg" in
        --no-packages) packages=0 ;;
        --dry-run) dry_run=1 ;;
        -h|--help)
            printf '%s\n' 'Usage: sh install-ish.sh [--dry-run] [--no-packages]' \
                'Installs a small Neovim profile and the repo tmux config without overwriting either.' \
                'Installs Neovim, tmux and Git through Alpine apk unless --no-packages is set.' \
                'No desktop settings, plugins, SSH keys or credentials are imported.'
            exit 0 ;;
        *) printf 'Unknown option: %s\n' "$arg" >&2; exit 2 ;;
    esac
done

: "${HOME:?HOME is required}"
repo=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
config=${XDG_CONFIG_HOME:-$HOME/.config}
nvim=$config/nvim

if [ "$packages" -eq 1 ]; then
    if [ ! -f /etc/alpine-release ] || ! command -v apk >/dev/null 2>&1; then
        printf '%s\n' 'Package setup requires Alpine/iSH. Use --no-packages to install just the configs.' >&2
        exit 1
    fi
    if [ "$dry_run" -eq 1 ]; then
        printf '%s\n' 'Would run: apk add git neovim tmux'
    else
        if [ "$(id -u)" -ne 0 ]; then
            printf '%s\n' 'Run package setup as root, or use --no-packages if tools are installed.' >&2
            exit 1
        fi
        apk add git neovim tmux || {
            printf '%s\n' 'Package install failed. Check your iSH Alpine repositories first; no repositories or configs were changed by this script.' >&2
            exit 1
        }
    fi
fi

write_new() {
    if [ -e "$1" ] || [ -L "$1" ]; then
        printf 'Keeping existing %s\n' "$1"
    elif [ "$dry_run" -eq 1 ]; then
        printf 'Would write %s\n' "$1"
    else
        mkdir -p -- "$(dirname -- "$1")"
        (umask 077; set -C; cat > "$1")
        printf 'Installed %s\n' "$1"
    fi
}

# Preserve an existing Neovim profile, including one using init.vim or a symlink.
if [ -e "$nvim" ] || [ -L "$nvim" ]; then
    printf 'Keeping existing Neovim profile at %s\n' "$nvim"
else
    write_new "$nvim/init.lua" <<'LUA'
-- Lightweight iSH profile based on the repo's Neovim options and bindings.
-- No plugin manager or automatic downloads.
vim.g.mapleader = " "
vim.opt.termguicolors = true
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.cursorline = true
vim.opt.expandtab = true
vim.opt.shiftwidth = 4
vim.opt.tabstop = 4
vim.opt.softtabstop = 4
vim.opt.signcolumn = "yes"
vim.opt.scrolloff = 6
vim.opt.updatetime = 200
vim.opt.path:append("**")
vim.opt.wildmenu = true
pcall(vim.cmd, "colorscheme habamax")

local map = vim.keymap.set
map("n", "<leader>e", "<cmd>Explore<cr>", {desc = "File explorer"})
map("n", "<leader>nt", "<cmd>Explore<cr>", {desc = "File explorer"})
map("n", "<leader>ff", ":find ", {desc = "Find a file"})
map("n", "<leader>fb", "<cmd>buffers<cr>:buffer ", {desc = "Find a buffer"})
map("n", "<leader>fh", ":help ", {desc = "Find help"})
map("n", "<leader>tv", "<cmd>botright split | terminal<cr>", {desc = "Terminal"})
map("n", "<leader>us", function() vim.wo.spell = not vim.wo.spell end, {desc = "Toggle spellcheck"})
if vim.fn.executable("rg") == 1 then
    vim.opt.grepprg = "rg --vimgrep --smart-case"
    vim.opt.grepformat = "%f:%l:%c:%m"
    map("n", "<leader>fg", ":grep ", {desc = "Search project text"})
end

vim.api.nvim_create_autocmd("FileType", {
    pattern = { "markdown", "text" },
    callback = function() vim.opt_local.spelllang = "en_gb"; vim.opt_local.spell = true end,
})
LUA
fi

if [ -f "$repo/tmux.conf" ]; then
    # Honour tmux's standard alternative config locations as well.
    if [ -e "$config/tmux/tmux.conf" ] || [ -L "$config/tmux/tmux.conf" ]; then
        printf 'Keeping existing tmux profile at %s\n' "$config/tmux/tmux.conf"
    elif [ -e "$HOME/.tmux/tmux.conf" ] || [ -L "$HOME/.tmux/tmux.conf" ]; then
        printf 'Keeping existing tmux profile at %s\n' "$HOME/.tmux/tmux.conf"
    else
        write_new "$HOME/.tmux.conf" < "$repo/tmux.conf"
    fi
else
    printf '%s\n' 'tmux.conf not found. Run this script from the dotfiles checkout.' >&2
    exit 1
fi

if [ "$dry_run" -eq 0 ]; then
    printf '%s\n' 'Start nvim or tmux. Optional: apk add ripgrep for Space f g project search.'
fi
