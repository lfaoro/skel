#!/usr/bin/env bash
# Isolated regression tests for the Git secret-scanning hooks.
#
# All credentials are fake and generated at runtime so this test file does
# not itself trip the scanner. No network access or system changes.

set -euo pipefail

ROOT="$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOKS_DIR="$ROOT/hooks"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

REMOTE="$TMP/remote.git"
WORK="$TMP/work"

pass=0
fail=0
ok() { printf '  [PASS] %s\n' "$1"; pass=$((pass + 1)); }
no() { printf '  [FAIL] %s\n' "$1"; fail=$((fail + 1)); }

git_work() {
	git -C "$WORK" -c user.name='Hook Test' -c user.email='hook-test@example.invalid' "$@"
}

expect_success() {
	local desc="$1"
	shift
	if "$@" >"$TMP/out" 2>&1; then
		ok "$desc"
	else
		no "$desc"
		sed 's/^/    /' "$TMP/out"
	fi
}

expect_failure() {
	local desc="$1"
	shift
	if "$@" >"$TMP/out" 2>&1; then
		no "$desc"
		sed 's/^/    /' "$TMP/out"
	else
		ok "$desc"
	fi
}

reset_work() {
	git_work reset -q --hard HEAD
	git_work clean -q -fd
}

# Fake secrets assembled at runtime; the literal patterns never appear here.
fake_aws="AKIA$(printf 'A%.0s' {1..16})"
fake_pw='correct-horse-fake'
aws_line="aws_key = \"${fake_aws}\""
pw_line_sq="password = '${fake_pw}'"
pw_line_dq="password = \"${fake_pw}\""

printf '%s\n' '== pre-commit =='
git init --bare -q "$REMOTE"
git init -q "$WORK"
git -C "$WORK" config core.hooksPath "$HOOKS_DIR"
git -C "$WORK" branch -M main
git_work remote add origin "$REMOTE"

printf 'clean\n' >"$WORK/README.txt"
git_work add README.txt
git_work commit -q -m 'initial clean commit'
git_work push -q -u origin main

printf 'clean\n' >"$WORK/clean.txt"
git_work add clean.txt
expect_success 'allows a clean staged file' git_work commit -q -m 'clean file'

printf '%s\n' "$pw_line_sq" >"$WORK/secret.txt"
git_work add secret.txt
expect_failure 'blocks a single-quoted password' git_work commit -q -m 'single-quoted secret'
reset_work

printf '%s\n' "$pw_line_dq" >"$WORK/secret.txt"
git_work add secret.txt
expect_failure 'blocks a double-quoted password' git_work commit -q -m 'double-quoted secret'
reset_work

printf '%s\n' "$aws_line" >"$WORK/aws.txt"
git_work add aws.txt
expect_failure 'blocks an AWS access key ID' git_work commit -q -m 'aws key'
reset_work

mkdir -p "$WORK/hooks"
printf '%s\n' "$pw_line_dq" >"$WORK/hooks/notes.sh"
git_work add hooks/notes.sh
expect_failure 'scans files under hooks/ too' git_work commit -q -m 'hook dir secret'
reset_work

printf '%s\n' '== pre-push: new branches =='
git_work checkout -q -b feature
printf '%s\n' "$aws_line" >"$WORK/feature.txt"
git_work add feature.txt
git_work commit -q --no-verify -m 'feature with secret'
expect_failure 'blocks a secret on a new branch' git_work push -q origin feature
git_work checkout -q main
git_work branch -q -D feature

git_work checkout -q -b clean-feature
printf 'feature\n' >"$WORK/feature.txt"
git_work add feature.txt
git_work commit -q --no-verify -m 'clean feature'
expect_success 'allows a clean new branch' git_work push -q origin clean-feature
git_work checkout -q main

printf '%s\n' '== pre-push: existing branch =='
printf '%s\n' "$aws_line" >"$WORK/tip.txt"
git_work add tip.txt
git_work commit -q --no-verify -m 'tip secret'
expect_failure 'blocks a secret at the branch tip' git_work push -q origin main
git_work reset -q --hard origin/main

printf '%s\n' "$aws_line" >"$WORK/transient.txt"
git_work add transient.txt
git_work commit -q --no-verify -m 'add transient secret'
git_work rm -q transient.txt
git_work commit -q --no-verify -m 'remove transient secret'
expect_failure 'blocks a secret removed before push' git_work push -q origin main
git_work reset -q --hard origin/main

git_work checkout -q -b space-branch
printf '%s\n' "$pw_line_sq" >"$WORK/secret file.txt"
git_work add -- 'secret file.txt'
git_work commit -q --no-verify -m 'secret in spaced filename'
expect_failure 'scans filenames containing spaces' git_work push -q origin space-branch
git_work checkout -q main
git_work branch -q -D space-branch

printf 'more\n' >>"$WORK/README.txt"
git_work add README.txt
git_work commit -q --no-verify -m 'clean update'
expect_success 'allows clean commits on an existing branch' git_work push -q origin main

printf '%s\n' '== pre-push: root commit on a new repository =='
REMOTE2="$TMP/remote2.git"
WORK2="$TMP/work2"
git init --bare -q "$REMOTE2"
git init -q "$WORK2"
git -C "$WORK2" config core.hooksPath "$HOOKS_DIR"
git -C "$WORK2" branch -M main
git -C "$WORK2" -c user.name='Hook Test' -c user.email='hook-test@example.invalid' \
	remote add origin "$REMOTE2"
printf '%s\n' "$aws_line" >"$WORK2/root-secret.txt"
git -C "$WORK2" add root-secret.txt
git -C "$WORK2" -c user.name='Hook Test' -c user.email='hook-test@example.invalid' \
	commit -q --no-verify -m 'root secret'
expect_failure 'blocks a secret in a root commit' \
	git -C "$WORK2" -c user.name='Hook Test' -c user.email='hook-test@example.invalid' \
	push -q origin main

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
