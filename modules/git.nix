# Git configuration module.
#
# Usage:
#   imports = [ ./modules/git.nix ];
#
# This includes:
# - programs.git (identity/signing defaults below, overridable from config.nix)
# - programs.gh (GitHub CLI, telemetry disabled, git_protocol + aliases)
# - xdg git/ignore (global excludesfile, kept in sync with core.excludesfile)

{
  config,
  pkgs,
  lib,
  ...
}:

let
  configOpt = import ../config.nix;

  # Git identity and signing defaults — override per-machine in config.nix.
  gitName = configOpt.gitName or "Leonardo Faoro";
  gitEmail = configOpt.gitEmail or "me@leonardofaoro.com";
  gitGpgKey = configOpt.gitGpgKey or "E07A93374443E5CB";
  gitSignByDefault = configOpt.gitSignByDefault or false;
in
{
  programs.git = {
    enable = true;
    settings = {
      user.name = gitName;
      user.email = gitEmail;

      core.editor = "hx";
      # Points at the file deployed via xdg.configFile below.
      # (We no longer use the legacy ~/.gitignore_global path.)
      core.excludesfile = "${config.xdg.configHome}/git/ignore";

      alias.co = "checkout";
      alias.br = "branch";
      alias.ci = "commit";
      alias.st = "status";
      alias.lg = "log --oneline --graph --decorate --all";

      credential.helper = "cache --timeout=3600";
      color.ui = "auto";
      pull.rebase = "false";
      push.default = "simple";
    };

    signing = lib.optionalAttrs (gitGpgKey != "") {
      format = "openpgp";
      key = gitGpgKey;
      signByDefault = gitSignByDefault;
    };
  };

  programs.delta = {
    enable = true;
    enableGitIntegration = true;
    options = {
      syntax-theme = "Catppuccin Mocha";
      line-numbers = true;
      navigate = true;
      side-by-side = false;
      # PAGER=bat is exported globally and delta honors $PAGER, but bat renders
      # once and doesn't reflow on window resize. Delta does the syntax
      # highlighting itself (syntect, Catppuccin Mocha); less -R renders its
      # ANSI colors and reflows on resize.
      pager = "less -R";
    };
  };

  # GitHub CLI. gh ≥ v2.91 sends pseudonymous usage telemetry to GitHub
  # unless opted out (github.blog changelog 2026-04-22); `telemetry =
  # "disabled"` here is equivalent to `gh config set telemetry disabled`.
  # Env vars in home.nix (GH_TELEMETRY) additionally cover non-login shells.
  programs.gh = {
    enable = true;
    settings = {
      # Ported from the previously hand-managed ~/.config/gh/config.yml
      # (home-manager replaces that file once this is switched on).
      git_protocol = "https";
      aliases.co = "pr checkout";
      telemetry = "disabled";
    };
  };

  xdg.configFile."git/ignore".text = ''
    # Compiled source #
    ###################
    *.com
    *.class
    *.dll
    *.exe
    *.o
    *.so

    # Packages #
    ############
    *.7z
    *.dmg
    *.gz
    *.iso
    *.jar
    *.rar
    *.tar
    *.zip

    # Logs and databases #
    ######################
    *.log
    *.sql
    *.sqlite

    # OS generated files #
    ######################
    .DS_Store
    .DS_Store?
    Thumbs.db
    ehthumbs.db
    Desktop.ini
    .Spotlight-V100
    .Trashes
    ._.DS_Store
    ._*
  '';
}
