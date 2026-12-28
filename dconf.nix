# Generated via dconf2nix: https://github.com/gvolpe/dconf2nix
{ config, lib, ... }:

with lib.hm.gvariant;

{
  dconf.settings = {
    "org.gnome.shell.keybindings" = {
      show-screenshot-ui = [ "<Alt><Control>3" ];
      screenshot-window = [ "<Alt><Control>4" ];
    };

    "ca/desrt/dconf-editor" = {
      show-warning = false;
    };

    # update-notifier auto-opens update-manager every N days (checks
    # apt/release servers). Large interval = effectively never; security
    # patching stays available via the manual `upgrade()` in .aliasrc.
    "com/ubuntu/update-notifier" = {
      regular-auto-launch-interval = 3650;
      release-check-time = mkUint32 1690739393;
    };

    "org/gnome/calculator" = {
      accuracy = 9;
      angle-units = "degrees";
      base = 10;
      button-mode = "basic";
      number-format = "automatic";
      show-thousands = false;
      show-zeroes = false;
      source-currency = "DZD";
      source-units = "degree";
      target-currency = "DZD";
      target-units = "radian";
      word-size = 64;
    };

    "org/gnome/desktop/background" = {
      color-shading-type = "vertical";
      picture-options = "zoom";
      picture-uri = "file://${config.home.homeDirectory}/skel/dotfiles/backgrounds/warrior.jpg";
      picture-uri-dark = "file://${config.home.homeDirectory}/skel/dotfiles/backgrounds/warrior.jpg";
      primary-color = "#292C33";
      secondary-color = "#434854";
    };

    "org/gnome/desktop/calendar" = {
      show-weekdate = true;
    };

    "org/gnome/desktop/input-sources" = {
      per-window = false;
      sources = [
        (mkTuple [
          "xkb"
          "us"
        ])
      ];
      # Caps→Ctrl inside GNOME sessions (the installer prompt's
      # caps2ctrl.sh only covers TTY/X11 via /etc/default/keyboard).
      xkb-options = [ "ctrl:nocaps" ];
    };

    "org/gnome/desktop/interface" = {
      clock-show-seconds = false;
      clock-show-weekday = true;
      color-scheme = "prefer-dark";
      cursor-size = 32;
      cursor-theme = "Yaru";
      enable-animations = false;
      font-hinting = "slight";
      font-name = "Hack Nerd Font Propo 11";
      gtk-key-theme = "Emacs";
      gtk-theme = "Yaru-dark";
      icon-theme = "Yaru";
      show-battery-percentage = true;
    };

    "org/gnome/desktop/peripherals/keyboard" = {
      delay = mkUint32 232;
      repeat = true;
      repeat-interval = mkUint32 32;
    };

    "org/gnome/desktop/peripherals/mouse" = {
      accel-profile = "adaptive";
      natural-scroll = false;
      speed = -0.20588235294117652;
    };

    "org/gnome/desktop/peripherals/touchpad" = {
      click-method = "fingers";
      speed = 0.4558823529411764;
      two-finger-scrolling-enabled = true;
    };

    "org/gnome/desktop/privacy" = {
      old-files-age = mkUint32 30;
      recent-files-max-age = 1;
      remember-recent-files = false;
      remove-old-temp-files = true;
      remove-old-trash-files = true;
    };

    "org/gnome/desktop/search-providers" = {
      disable-external = true;
    };

    "org/gnome/desktop/session" = {
      idle-delay = mkUint32 600;
    };

    "org/gnome/desktop/sound" = {
      allow-volume-above-100-percent = true;
      event-sounds = true;
    };

    "org/gnome/desktop/wm/keybindings" = {
      switch-group = [ "<Super>grave" ];
      switch-group-backward = [ "<Shift><Super>grave" ];
      switch-to-workspace-left = [ ];
      switch-to-workspace-right = [ ];
    };

    "org/gnome/desktop/wm/preferences" = {
      button-layout = ":close";
      num-workspaces = 1;
    };

    # GNOME Shell's vendor override forces dynamic workspaces, which
    # makes wm/preferences.num-workspaces a no-op. Static single
    # workspace to match the cleared switch-to-workspace-* bindings.
    "org/gnome/mutter" = {
      dynamic-workspaces = false;
    };

    "org/gnome/settings-daemon/plugins/power" = {
      idle-dim = false;
      power-button-action = "suspend";
      power-saver-profile-on-low-battery = true;
      sleep-inactive-ac-timeout = 7200;
      sleep-inactive-ac-type = "suspend";
      sleep-inactive-battery-type = "suspend";
    };

    "org/gnome/shell/extensions/dash-to-dock" = {
      dash-max-icon-size = 48;
      dock-fixed = false;
      dock-position = "RIGHT";
      extend-height = false;
      multi-monitor = true;
      show-mounts-network = false;
      show-mounts-only-mounted = true;
    };

    "org/gnome/system/location" = {
      enabled = false;
    };

  };
}
