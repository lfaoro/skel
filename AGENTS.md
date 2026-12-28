# AGENTS.md

## Project

Personal dotfiles managed via [home-manager](https://nix-community.github.io/home-manager/) on Nix. Declaratively configures shell (Zsh), editors (Helix), terminals (Alacritty/Ghostty), tmux, GNOME, systemd services, and 150+ CLI/GUI packages.

## Key workflows

```bash
nixfmt home.nix dconf.nix           # format Nix files
home-manager switch -n               # dry-run before any Nix change
home-manager switch                  # apply configuration
shellcheck bin/*.sh shell/.aliasrc    # lint shell scripts
bash tests/security-regression.sh    # hook regression tests (fake creds, isolated)
nix-locate <pkg-or-file>            # fast offline Nix package search (~40MB index)
```

## Critical conventions

- **Agent never runs `home-manager switch`** — dry-run (`-n`) only. User applies changes manually.
- **Aliases** go in `shell/.aliasrc`, **not** in `home.nix`'s `shellAliases` — no `home-manager switch` needed
- `modules/` contains opt-in Home Manager modules (browsers, git, packages, dotfiles, etc.). Import them from `home.nix` when needed. See individual files for usage comments.
- **`bin/encrypto.sh`** is dual-use (sourced or executed). When sourced, only `encrypt()` and `decrypt()` enter the shell environment. Never export `usage()` or `die()`. Encryption uses `age` with an interactively prompted passphrase; legacy `.enc` files are read-only and also prompt (never pass passwords via argv).
- **Nix package installation** is done via `modules/packages/` (imported from home.nix) — never `nix-env -i` or `nix profile install`. Native Ubuntu packages that need host GPU drivers (Alacritty/Ghostty) are installed by `bin/install.sh` when `useGUI = true`
- **`config.nix`** is gitignored per-user settings — do not commit, do not hardcode values (exception: git identity/signing defaults are baked into `modules/git.nix` and overridable from `config.nix`)
- **Go comes from [go-overlay](https://github.com/purpleclay/go-overlay)** (`pkgs.go-bin.latestStable.withDefaultTools`), not nixpkgs' `go` — overlay + Cachix cache in `home.nix`, channel in `bin/install.sh`; remaining Go tools (`goimports`, `golines`, `gosec`, `garble`) via `bin/i-gotools.sh`; protobuf LSP is `buf lsp serve` (from `buf` in `modules/packages/dev.nix`)
- **Tilish default** is `main-vertical` layout, `enforce` is `none`
- **tmux prefix** is `M-;` (Alt+;), not C-b
- **tmux reload**: `prefix :source-file ~/.tmux.conf`

## Before committing

1. `nixfmt home.nix dconf.nix`
2. `home-manager switch -n` must pass
3. `shellcheck bin/*.sh shell/.aliasrc`
4. `bash tests/security-regression.sh`
5. Git hooks (`hooks/pre-commit`, `hooks/pre-push`) auto-scan for secrets — don't bypass them
