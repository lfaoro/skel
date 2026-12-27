#!/usr/bin/env bash
# shellcheck shell=bash
set -eo pipefail

trap 'echo "!! bin/install.sh failed at line $LINENO — fix and re-run (it is idempotent)" >&2' ERR

yes_no() { [[ "${1,,}" == y || "${1,,}" == yes ]]; }

# git clone https://github.com/lfaoro/skel --recurse-submodules
# git clone git@github.com:lfaoro/skel.git --recurse-submodules

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$SCRIPT_DIR"

# system deps first: git (submodules, hooks) and zsh (chsh) are needed below
sudo apt-get update
sudo apt-get install -y curl git zsh make gcc

git submodule update --init --recursive 2>/dev/null || true
git config core.hooksPath "$SCRIPT_DIR/hooks"

sudo chsh -s "$(command -v zsh)" "$USER"

sudo chown -R "$USER:$USER" .

curl -sSL https://raw.githubusercontent.com/alacritty/alacritty/master/extra/alacritty.info | tic -x - 2>/dev/null || true
command -v localectl &>/dev/null && sudo localectl set-locale LANG=en_US.UTF-8 2>/dev/null || true

mkdir -p ~/.sec && touch ~/.sec/keys && chmod 600 ~/.sec/keys

git_name=$(git config --global user.name 2>/dev/null || echo "$USER")
git_email=$(git config --global user.email 2>/dev/null || echo "${USER}@$(hostname 2>/dev/null || echo localhost)")

if [[ ! -e "./config.nix" ]]; then
  if [[ -t 0 ]]; then
    echo "==> configure your environment"
    # `|| true`: read exits 1 on EOF (Ctrl-D) — an empty answer defaults to No
    read -r -p "Install developer tools (Go, Rust, Zig, Node, LSPs)? [y/N]: " cfg_dev || true
    read -r -p "Apply GNOME dconf settings? [y/N]: " cfg_dconf || true
    read -r -p "Install GUI applications? [y/N]: " cfg_gui || true
    read -r -p "Install network scanning tools (nmap, tshark, etc.)? [y/N]: " cfg_net || true
    read -r -p "Install miscellaneous CLI tools (jump, lynx, etc.)? [y/N]: " cfg_misc || true
    read -r -p "Remap Caps Lock to Ctrl? [y/N]: " cfg_caps || true
  else
    cfg_dev="n"; cfg_dconf="n"; cfg_gui="n"; cfg_net="n"; cfg_misc="n"; cfg_caps="n"
  fi

  cat > ./config.nix <<EOF
{
    username = "$USER";
    homedir = "$HOME";
    useDevTools = $(yes_no "$cfg_dev" && echo "true" || echo "false");
    useDconf = $(yes_no "$cfg_dconf" && echo "true" || echo "false");
    useGUI = $(yes_no "$cfg_gui" && echo "true" || echo "false");
    useNetworkTools = $(yes_no "$cfg_net" && echo "true" || echo "false");
    useMisc = $(yes_no "$cfg_misc" && echo "true" || echo "false");

    gitName = "$git_name";
    gitEmail = "$git_email";
    gitGpgKey = "";
    gitSignByDefault = false;
}
EOF

  if yes_no "$cfg_caps"; then
    ./bin/caps2ctrl.sh || :
  fi
fi

gui_enabled() { grep -q 'useGUI\s*=\s*true' config.nix 2>/dev/null; }

if gui_enabled; then
  sudo mkdir -p /etc/brave/policies/managed
  sudo cp ./etc/chromium-policy.json /etc/brave/policies/managed/policy.json
fi

# ── Nix ─────────────────────────────────────────────────────────────────────
# Single-user installs sandbox builds with unprivileged user namespaces, which
# Ubuntu (23.10+, stricter on 26.04) restricts via AppArmor. When they are
# blocked, fall back to the multi-user install: builds run under the root
# daemon and don't need unprivileged namespaces.
userns_ok=true
unshare -Ur true 2>/dev/null || userns_ok=false

install_nix() {
  local installer
  installer=$(mktemp)
  curl -fsSL https://nixos.org/nix/install -o "$installer"
  sh "$installer" "$@"
  rm -f "$installer"
}

if [[ ! -d /nix ]]; then
  if $userns_ok; then
    sudo install -d -m755 -o "$(id -u)" -g "$(id -g)" /nix
    install_nix --no-daemon --no-channel-add
  else
    echo "==> unprivileged user namespaces are restricted (Ubuntu AppArmor)"
    echo "    installing Nix multi-user (root daemon does the building)"
    install_nix --daemon --yes --no-channel-add
  fi
fi

if ! $userns_ok; then
  # the daemon only honours substituters (go-overlay's Cachix) from trusted users
  if ! sudo grep -q '^trusted-users' /etc/nix/nix.conf 2>/dev/null; then
    echo "trusted-users = root $USER" | sudo tee -a /etc/nix/nix.conf >/dev/null
  fi
fi

# make nix usable in this shell — also on re-runs where /nix already exists
if [[ -r "$HOME/.nix-profile/etc/profile.d/nix.sh" ]]; then
  # shellcheck disable=SC1091
  . "$HOME/.nix-profile/etc/profile.d/nix.sh"
fi
command -v nix-channel &>/dev/null || {
  echo "nix-channel not on PATH — start a fresh shell (or source ~/.nix-profile/etc/profile.d/nix.sh) and re-run bin/install.sh" >&2
  exit 1
}

nix-channel --add https://channels.nixos.org/nixpkgs-unstable nixpkgs 2>/dev/null || true
nix-channel --add \
  https://github.com/nix-community/home-manager/archive/master.tar.gz \
  home-manager 2>/dev/null || true
nix-channel --add \
  https://github.com/purpleclay/go-overlay/archive/main.tar.gz \
  go-overlay 2>/dev/null || true

if gui_enabled; then
  nix-channel --add https://github.com/nix-community/nixGL/archive/main.tar.gz nixgl 2>/dev/null || true
fi

mkdir -p ~/.config/home-manager
ln -sf "$SCRIPT_DIR/home.nix" ~/.config/home-manager/home.nix

if [[ -f ~/.bashrc ]]; then
  bak=~/.bashrc.bak
  [[ -f "$bak" ]] && bak=~/.bashrc."$(date +%s)".bak
  cp ~/.bashrc "$bak"
fi

nix-channel --update
nix-shell '<home-manager>' -A install

# install tmux plugins (belt-and-suspenders: also auto-installed by tmux at startup)
if command -v git &>/dev/null && [[ ! -d ~/.tmux/plugins/tpm || -z "$(ls -A ~/.tmux/plugins/tpm 2>/dev/null)" ]]; then
  rm -rf ~/.tmux/plugins/tpm
  git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
  ~/.tmux/plugins/tpm/bin/install_plugins
fi

echo
echo "==> done — log out & back in (or run 'exec zsh -l') to pick up zsh and Nix"
