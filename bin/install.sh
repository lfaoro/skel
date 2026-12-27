#!/usr/bin/env bash
# shellcheck shell=bash
set -eo pipefail

trap 'echo "!! bin/install.sh failed at line $LINENO (exit $?) — fix and re-run (it is idempotent)" >&2' ERR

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
  # Native Ubuntu packages use the host graphics stack directly, avoiding
  # nixGL wrappers for GPU-accelerated terminals.
  sudo apt-get install -y software-properties-common
  sudo add-apt-repository -y -n universe
  sudo apt-get update
  sudo apt-get install -y alacritty ghostty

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

nix_daemon_installed() { [[ -e /nix/var/nix/daemon-socket ]]; }

install_nix() {
  local installer
  installer=$(mktemp)
  curl -fsSL https://nixos.org/nix/install -o "$installer"
  sh "$installer" "$@"
  rm -f "$installer"
}

# an empty /nix (e.g. created by an aborted earlier run) counts as absent
if [[ ! -d /nix || -z "$(ls -A /nix 2>/dev/null)" ]]; then
  if $userns_ok; then
    sudo install -d -m755 -o "$(id -u)" -g "$(id -g)" /nix
    install_nix --no-daemon --no-channel-add
  else
    echo "==> unprivileged user namespaces are restricted (Ubuntu AppArmor)"
    echo "    installing Nix multi-user (root daemon does the building)"
    install_nix --daemon --yes --no-channel-add
  fi
elif ! $userns_ok && ! nix_daemon_installed; then
  # single-user install from an earlier run: its build sandbox needs the very
  # user namespaces this system blocks, so Nix cannot build anything here
  echo "==> found a single-user Nix install, but this system blocks the user"
  echo "    namespaces its build sandbox needs — Nix can't build on this box."
  convert=""
  if [[ -t 0 ]]; then
    read -r -p "Reinstall Nix multi-user (removes /nix and ~/.nix-*)? [Y/n]: " convert || true
  fi
  if [[ "${convert,,}" == n* ]]; then
    echo "Aborted — re-run and accept the reinstall to continue." >&2
    exit 1
  fi
  sudo rm -rf /nix "$HOME/.nix-profile" "$HOME/.nix-defexpr" "$HOME/.nix-channels" "${XDG_STATE_HOME:-$HOME/.local/state}/nix"
  install_nix --daemon --yes --no-channel-add
fi

if nix_daemon_installed; then
  # the daemon only honours substituters (go-overlay's Cachix) from trusted users
  if ! sudo grep -q "^trusted-users.*\\b$USER\\b" /etc/nix/nix.conf 2>/dev/null; then
    sudo mkdir -p /etc/nix
    echo "trusted-users = root $USER" | sudo tee -a /etc/nix/nix.conf >/dev/null
  fi
fi

# make nix usable in this shell — also on re-runs and after a multi-user install
for nix_sh in "$HOME/.nix-profile/etc/profile.d/nix.sh" \
  /nix/var/nix/profiles/default/etc/profile.d/nix.sh; do
  if [[ -r "$nix_sh" ]]; then
    # shellcheck disable=SC1090,SC1091
    . "$nix_sh"
  fi
done
command -v nix-channel &>/dev/null || {
  echo "nix-channel not on PATH — open a fresh shell and re-run bin/install.sh" >&2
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
