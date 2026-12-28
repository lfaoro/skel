# [~/skel](https://www.linfo.org/etc_skel.html)

Personal dotfiles managed via [home-manager](https://nix-community.github.io/home-manager/) on Nix.
Declaratively configures 150+ packages: shell, editors, terminals, tmux, fonts, GNOME, systemd.

## Quick Start

```bash
git clone https://github.com/lfaoro/skel --recurse-submodules
cd skel
./bin/install.sh
```

The installer will prompt you for feature toggles to generate `config.nix`:

```
==> configure your environment
Install developer tools (Go, Rust, Zig, Node, LSPs)? [y/N]:
Apply GNOME dconf settings? [y/N]:
Install GUI applications? [y/N]:
Install network scanning tools (nmap, tshark, etc.)? [y/N]:
Install miscellaneous CLI tools (jump, lynx, etc.)? [y/N]:
Remap Caps Lock to Ctrl? [y/N]:
```

All defaults are conservative (off). You can re-run or edit `config.nix` anytime later. Noninteractive runs (e.g. piped) silently default to all-off. When GUI is enabled, the installer also installs Alacritty and Ghostty from Ubuntu's native repositories (using the host graphics stack without nixGL), registers the nixGL channel, and applies the Brave browser policy.

## What's Configured

- **Shell**: Zsh with aliases, autosuggestion, syntax highlighting, fzf, zoxide
- **Editor**: Helix with LSPs (Go, Rust, Python, TS/JS, JSON, TOML, YAML, Markdown, Protobuf)
- **Terminal**: Alacritty (primary), Ghostty
- **Multiplexer**: tmux with tilish layout (`M-;` prefix, `main-vertical`)
- **Git**: delta diff, lazygit, GPG signing
- **File manager**: yazi
- **System**: systemd user services (cron jobs, mosh, syncthing)
- **Fonts**: Hack Nerd Font, Fira Code Nerd Font, Noto Emoji
- **Security**: pre-commit/pre-push secret scanning, age encryption, gocryptfs

## Customization

Edit `config.nix` (gitignored) before applying:

```nix
{
  username     = "user";
  homedir      = "/home/user";
  useDevTools  = true;  # Go, Rust, Zig, Node, LSPs
  useDconf     = true;  # GNOME dconf settings
  useGUI         = true;  # GUI apps + native Alacritty/Ghostty
  useNetworkTools = false; # nmap, tshark, etc.
  useMisc        = false; # jump, lynx, etc.

  # Git identity — optional overrides; defaults live in modules/git.nix
  # (Leonardo Faoro / me@leonardofaoro.com / E07A93374443E5CB, no signing)
  gitName          = "Your Name";
  gitEmail         = "you@example.com";
  gitGpgKey        = "";   # e.g. "ABCD1234..." or leave empty to disable
  gitSignByDefault = false;
}
```

Then:

```bash
home-manager switch -n  # dry-run
home-manager switch     # apply
```

## Daily Maintenance

```bash
hm          # home-manager (aliased: unsets __HM_SESS_VARS_SOURCED first)
upgrade     # full update: snap + apt + nix-channel + home-manager switch
clean       # journals, apt cache, nix generations older than 30d, disabled snaps
note        # take a note
note todo   # todo list
```

## Security Hardening

- `hooks/pre-commit` scans staged blobs; `hooks/pre-push` scans every commit being pushed (including new branches and secrets removed before push). Run `bash tests/security-regression.sh` for the isolated regression suite.
- `bin/privacy.sh` applies optional Ubuntu privacy tweaks with sudo. It leaves the machine ID, hostname, and automatic security updates alone, uses drop-ins under `*.conf.d/` for resolved/timesyncd/coredump, and stores crash dumps locally via `systemd-coredump` (no online reporting).
- `bin/encrypto.sh` uses `age` with an interactively prompted passphrase. Source it to get `encrypt`/`decrypt`; passwords are never passed via argv. Legacy `.enc` files can still be decrypted (prompted) but are unauthenticated.
- Optional browser hardening lives in `modules/brave.nix` and `modules/librewolf.nix`; neither is imported by default.

## Adding Packages / Dotfiles
For new symlinked config directories, add an entry in `modules/dotfiles.nix`:

```nix
".config/newapp" = "dotfiles/newapp";  # ~/.config/newapp -> ~/skel/dotfiles/newapp
```

For aliases, add to `shell/.aliasrc` (no `home-manager switch` needed).

For packages, add to the appropriate list in `modules/packages/<category>.nix`, then `home-manager switch`.

Never use `nix-env -i` or `nix profile install`.

## Repository Structure

```
skel/
├── home.nix            # main home-manager config (mostly wiring)
├── dconf.nix           # GNOME dconf settings
├── config.nix          # gitignored per-user settings
├── modules/            # extracted Home Manager modules
│   ├── packages/       # dev, gui, network, misc, core packages
│   ├── dotfiles.nix    # symlink management
│   ├── git.nix
│   ├── syncthing.nix
│   └── ...
├── dotfiles/           # symlinked config directories
├── shell/              # Zsh/Bash source files
├── bin/                # utility scripts
├── hooks/              # git hooks (pre-commit, pre-push)
├── etc/                # system-level config
└── scratch/            # experimental (gitignored)
```

## License

MIT — see LICENSE.md
