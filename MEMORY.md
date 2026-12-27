# MEMORY.md

## Process rules

- To inspect the Helix runtime setup (config file, runtime directories, per-language LSP/grammar/formatter status), run `hx --health` / `hx --health <lang>`. Do **not** search `/nix/store` for the helix runtime — that trips the permission gate.
- Do **not** run `hx --grammar fetch/build` — it dumps grammars into `dotfiles/helix/runtime` (via the `~/.config/helix` out-of-store symlink), where they shadow nixpkgs' prebuilt `helix-runtime` grammars. Nix ships all grammars + queries; the repo runtime dir must stay deleted.

## Tool friction

- `fetch op=gh` with a guessed file path 404s with only a "list the repo root" hint. Monorepos (e.g. alacritty/alacritty keeps the crate in `alacritty/`) need a parent-dir listing instead. Proposed fix: on 404, fall back to listing the requested path's parent directory (or suggest it in the hint).
- Also: `query` only works with `op=gh`; passing it with `repo` but no `op` errors with "url is required for op=page".
- `fetch op=gh` rejects `path: "/"` with `invalid path "/"` — the repo root must be requested by omitting `path` entirely. Proposed fix: treat `"/"` (or empty path) as a root alias, or make the error hint say "omit path to list the repo root".
- `bash curl` to public URLs (e.g. raw.githubusercontent.com) is denied by the permission gate, while `fetch op=page` succeeds for the same URL and saves the full body to a session artifact. Fallback: use `fetch op=page` (add `raw: true` for raw text), then read/grep the saved artifact path — not curl+sed. Proposed fix: allow-list curl for public hosts, or mention the artifact fallback in the deny message.
- This sandbox cannot run nix at all: even `nix-instantiate --parse` and `home-manager switch -n` fail with "opening lock file '/nix/var/nix/db/big-lock': Permission denied" (no daemon access). Fallback for Nix changes: `nixfmt --check <file>` (full parse) and leave the dry-run to the user.
- `dotfiles/tmux/.tmux.conf` is tracked via gitignore negation (`dotfiles/tmux/*` + `!dotfiles/tmux/.tmux.conf`). The old-path pattern must stay anchored: `/tmux/`, never `tmux/` — unanchored it excludes `dotfiles/tmux`, and git's re-inclusion rule then makes the negation ineffective: `git add` refuses (reporting the dir as ignored) while `git check-ignore` says the file is fine. Workaround if it recurs: `git add -f`.
