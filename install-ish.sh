#!/bin/sh
# iSH/Alpine bootstrap. Run from a trusted checkout: sh install-ish.sh
set -eu

packages=1
dry_run=0
mode=full
for arg do
    case "$arg" in
        --slim) [ "$mode" = full ] || { echo 'Choose one installer mode.' >&2; exit 2; }; mode=slim ;;
        --zsh-only) [ "$mode" = full ] || { echo 'Choose one installer mode.' >&2; exit 2; }; mode=zsh ;;
        --no-packages) packages=0 ;;
        --dry-run) dry_run=1 ;;
        -h|--help)
            printf '%s\n' 'Usage: sh install-ish.sh [--slim | --zsh-only] [--dry-run] [--no-packages]' \
                'Default: link the complete repository Neovim profile, with tmux and Alpine zsh.' \
                '--slim: use the legacy-compatible Neovim profile, with tmux and zsh.' \
                '--zsh-only: install and configure zsh without changing Neovim or tmux.' \
                'Custom configs, Alpine repositories and the login shell are not changed.'
            exit 0 ;;
        *) printf 'Unknown option: %s\n' "$arg" >&2; exit 2 ;;
    esac
done

: "${HOME:?HOME is required}"
repo=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
config=${XDG_CONFIG_HOME:-$HOME/.config}
nvim=$config/nvim
zdot=${ZDOTDIR:-$HOME}

case "$mode" in
    full) set -- git 'neovim>=0.12.0' 'tree-sitter-cli>=0.26.1' tmux zsh ripgrep curl tar build-base unzip ;;
    slim) set -- git neovim tmux zsh ;;
    zsh) set -- zsh ;;
esac

if [ "$packages" -eq 1 ]; then
    if [ ! -f /etc/alpine-release ] || ! command -v apk >/dev/null 2>&1; then
        printf '%s\n' 'Package setup requires Alpine/iSH. Use --no-packages to install just the configs.' >&2
        exit 1
    fi
    if [ "$dry_run" -eq 1 ]; then
        printf 'Would install with apk:'; printf ' %s' "$@"; printf '\n'
    else
        if [ "$(id -u)" -ne 0 ]; then
            printf '%s\n' 'Run package setup as root, or use --no-packages if tools are installed.' >&2
            exit 1
        fi
        if [ "$mode" = full ] && ! apk add --simulate "$@"; then
            printf '%s\n' 'Full mode requires Neovim 0.12+ and Tree-sitter CLI 0.26.1+ from a compatible environment.' \
                'No packages or configs installed. Do not mix Alpine branches in this iSH filesystem.' \
                'Use --slim or --zsh-only here, or --no-packages with a verified newer toolchain.' >&2
            exit 1
        fi
        apk add "$@" || {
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


at_least() {
    "$1" --version 2>/dev/null | awk -v m="$2" -v p="$3" '
        NR == 1 && match($0, /[0-9]+\.[0-9]+\.[0-9]+/) {
            split(substr($0, RSTART, RLENGTH), v, ".")
            ok = (v[1]+0 > 0 || v[2]+0 > m || (v[2]+0 == m && v[3]+0 >= p))
        }
        END { exit !ok }'
}

full_profile() {
    target=$repo/nvim
    if [ ! -f "$target/init.lua" ] || [ ! -d "$target/lua" ] || [ ! -f "$target/lazy-lock.json" ]; then
        echo 'Full Neovim profile missing from checkout.' >&2
        exit 1
    fi
    if [ "$dry_run" -eq 0 ]; then
        if ! at_least nvim 12 0 || ! at_least tree-sitter 26 1; then
            echo 'Full profile needs runnable Neovim 0.12+ and Tree-sitter CLI 0.26.1+. Existing Neovim config unchanged.' >&2
            exit 1
        fi
        for tool in git curl tar cc rg; do
            command -v "$tool" >/dev/null 2>&1 || { printf 'Full profile requires %s.\n' "$tool" >&2; exit 1; }
        done
    fi
    if [ -L "$nvim" ] && [ "$(readlink "$nvim")" = "$target" ]; then
        printf 'Full Neovim profile already linked at %s\n' "$nvim"
        return
    fi
    if [ -e "$nvim" ] || [ -L "$nvim" ]; then
        # Only migrate the exact installer-created slim profile, with no extra files.
        stock=0
        if [ -d "$nvim" ] && [ ! -L "$nvim" ] && command -v sha256sum >/dev/null 2>&1; then
            set -- "$nvim"/* "$nvim"/.[!.]* "$nvim"/..?*
            if [ "$#" -eq 3 ] && [ "$1" = "$nvim/init.vim" ] && [ -f "$1" ] && [ ! -L "$1" ] &&
               [ ! -e "$2" ] && [ ! -L "$2" ] && [ ! -e "$3" ] && [ ! -L "$3" ]; then
                sum=$(sha256sum < "$1")
                [ "${sum%% *}" != 9d024e2307c2521b4ca296c951f509470c24988cfec6ad95f352089d858b03fe ] || stock=1
            fi
        fi
        if [ "$stock" -ne 1 ]; then
            printf 'Kept existing profile at %s. Back it up to another path before enabling full mode.\n' "$nvim" >&2
            exit 1
        fi
        if [ "$dry_run" -eq 1 ]; then
            printf 'Would back up the installer-created slim profile at %s\n' "$nvim"
        else
            saved=$(mktemp -d "$config/nvim.slim-backup.XXXXXX")
            mv -- "$nvim" "$saved/profile"
            if ! ln -sT -- "$target" "$nvim"; then
                if [ ! -e "$nvim" ] && [ ! -L "$nvim" ]; then mv -- "$saved/profile" "$nvim"; fi
                printf 'Could not link full profile. Check %s for your backup.\n' "$saved" >&2
                exit 1
            fi
            printf 'Installed full Neovim profile. Slim backup: %s/profile\n' "$saved"
            return
        fi
    fi
    if [ "$dry_run" -eq 1 ]; then
        printf 'Would link %s to %s\n' "$nvim" "$target"
    else
        mkdir -p -- "$config"
        ln -sT -- "$target" "$nvim"
        printf 'Installed full Neovim profile at %s\n' "$nvim"
    fi
}

if [ "$mode" = full ]; then
    full_profile
fi

if [ "$mode" = zsh ] || [ "$dry_run" -eq 1 ] || command -v zsh >/dev/null 2>&1; then
    if [ "$dry_run" -eq 0 ] && ! command -v zsh >/dev/null 2>&1; then
        echo 'zsh not found; rerun without --no-packages to install it.' >&2
        exit 1
    fi
    write_new "$zdot/.zshrc" <<'ZSH'
# Portable iSH shell; no Homebrew or macOS-only tools.
export SHELL=${commands[zsh]:-/bin/zsh}
if (( $+commands[nvim] )); then
    export EDITOR=nvim VISUAL=nvim
    alias vim=nvim
fi
HISTFILE=${ZDOTDIR:-$HOME}/.zsh_history
HISTSIZE=5000
SAVEHIST=5000
setopt append_history hist_ignore_dups
bindkey -e
autoload -Uz compinit
compinit
alias ll='ls -lh'
alias la='ls -A'
PROMPT='%n:%~%# '
ZSH
    [ "$dry_run" -eq 1 ] || printf '%s\n' 'Run exec zsh to switch this session. The system login shell was not changed.'
fi
[ "$mode" != zsh ] || exit 0

if [ "$mode" = slim ]; then
# Switching back from this installer's full link never touches the repo itself.
switch_to_slim=0
if [ -L "$nvim" ] && [ "$(readlink "$nvim")" = "$repo/nvim" ]; then
    switch_to_slim=1
    if [ "$dry_run" -eq 1 ]; then
        printf 'Would back up the full profile link at %s\n' "$nvim"
    else
        saved=$(mktemp -d "$config/nvim.full-link-backup.XXXXXX")
        mv -- "$nvim" "$saved/full-link"
        printf 'Saved full profile link as %s/full-link\n' "$saved"
    fi
fi
# Only migrate the exact init.lua generated by the first version of this script.
# Never replace a custom init, an existing init.vim, or a symlinked profile.
legacy=$nvim/init.lua
backup=$nvim/init.lua.pre-ish-vimscript
migrate=0
if [ -d "$nvim" ] && [ ! -L "$nvim" ] &&
   [ -f "$legacy" ] && [ ! -L "$legacy" ] &&
   [ ! -e "$nvim/init.vim" ] && [ ! -L "$nvim/init.vim" ] &&
   [ ! -e "$backup" ] && [ ! -L "$backup" ] &&
   command -v sha256sum >/dev/null 2>&1; then
    sum=$(sha256sum < "$legacy")
    if [ "${sum%% *}" = ff7644405d51ee4c876d8479873575813616ea46de5588d4c8b45663991dde96 ]; then
        migrate=1
    fi
fi
if [ "$migrate" -eq 1 ]; then
    if [ "$dry_run" -eq 1 ]; then
        printf 'Would save legacy profile as %s\n' "$backup"
    else
        # Hard-link first so the backup cannot clobber an existing path.
        ln -- "$legacy" "$backup"
    fi
fi
if [ "$switch_to_slim" -eq 0 ] && [ "$migrate" -eq 0 ] && { [ -e "$nvim" ] || [ -L "$nvim" ]; } &&
   { [ ! -d "$nvim" ] || [ -L "$nvim" ] || [ -e "$legacy" ] || [ -L "$legacy" ] || [ -e "$nvim/init.vim" ] || [ -L "$nvim/init.vim" ]; }; then
    printf 'Keeping existing Neovim profile at %s\n' "$nvim"
else
    slim_file=$nvim/init.vim
    if [ "$switch_to_slim" -eq 1 ] && [ "$dry_run" -eq 1 ]; then
        printf 'Would write %s\n' "$slim_file"
    else
    write_new "$slim_file" <<'VIM'
" Lightweight iSH profile compatible with older Alpine Neovim.
" No plugin manager or automatic downloads.
let mapleader = ' '
set termguicolors number relativenumber cursorline expandtab
set shiftwidth=4 tabstop=4 softtabstop=4 signcolumn=yes scrolloff=6 updatetime=200
set path+=** wildmenu
silent! colorscheme habamax

nnoremap <silent> <leader>e :Explore<CR>
nnoremap <silent> <leader>nt :Explore<CR>
nnoremap <leader>ff :find<Space>
nnoremap <leader>fb :buffers<CR>:buffer<Space>
nnoremap <leader>fh :help<Space>
nnoremap <silent> <leader>tv :botright split <Bar> terminal<CR>
nnoremap <silent> <leader>us :setlocal spell!<CR>
if executable('rg')
    set grepprg=rg\ --vimgrep\ --smart-case
    set grepformat=%f:%l:%c:%m
    nnoremap <leader>fg :grep<Space>
endif

filetype plugin indent on
augroup ish_writing
    autocmd!
    autocmd FileType markdown,text setlocal spelllang=en_gb spell
augroup END
VIM
    fi
    if [ "$migrate" -eq 1 ] && [ "$dry_run" -eq 0 ]; then
        rm -- "$legacy"
        printf 'Saved legacy profile as %s\n' "$backup"
    fi
fi

fi # slim mode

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
    if [ "$mode" = slim ]; then
        printf '%s\n' 'Start nvim or tmux. Optional: apk add ripgrep for Space f g project search.'
    else
        printf '%s\n' 'Start nvim to bootstrap the full profile. macOS-only tools are not available in iSH.'
    fi
fi
