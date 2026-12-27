#!/usr/bin/env bash
# Shared sensitive data detection — sourced by pre-commit and pre-push hooks.

RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Pattern/label pairs. Patterns are EREs; keep them from matching this file
# itself (e.g. <Private[K]ey>) so the hooks can scan their own directory.
LABELS=(
	'BEGIN[[:space:]]+RSA[[:space:]]+PRIVATE[[:space:]]+KEY'      'private key block'
	'BEGIN[[:space:]]+DSA[[:space:]]+PRIVATE[[:space:]]+KEY'      'private key block'
	'BEGIN[[:space:]]+EC[[:space:]]+PRIVATE[[:space:]]+KEY'       'private key block'
	'BEGIN[[:space:]]+OPENSSH[[:space:]]+PRIVATE[[:space:]]+KEY'  'private key block'
	'BEGIN[[:space:]]+PGP[[:space:]]+PRIVATE[[:space:]]+KEY'      'private key block'
	'BEGIN[[:space:]]+PRIVATE[[:space:]]+KEY'                    'private key block'
	'BEGIN[[:space:]]+ENCRYPTED[[:space:]]+PRIVATE[[:space:]]+KEY' 'private key block'
	'<Private[K]ey>'                                             'KeeShare private key'
	'AKIA[0-9A-Z]{16}'                                           'AWS access key ID'
	'sk_live_[[:alnum:]]{24,}'                                   'Stripe live secret key'
	'ghp_[A-Za-z0-9_]{36}'                                       'GitHub personal access token'
	'gho_[A-Za-z0-9_]{36}'                                       'GitHub OAuth token'
	'ghs_[A-Za-z0-9_]{36}'                                       'GitHub server-to-server token'
	'glpat-[0-9a-zA-Z\-]{20,}'                                   'GitLab personal access token'
	'AIza[0-9A-Za-z\-_]{35}'                                     'Google API key'
	'sk-[a-zA-Z0-9]{48}'                                         'OpenAI API key'
	'xox[baprs]-[0-9a-zA-Z_-]{10,}'                              'Slack bot/user token'
	$'password[[:space:]]*[:=][[:space:]]*["\'][^"$[:space:]\'][^"[:space:]\']*["\']' 'hardcoded password'
	$'secret[[:space:]]*[:=][[:space:]]*["\'][^"$[:space:]\'][^"[:space:]\']*["\']'   'hardcoded secret'
	$'token[[:space:]]*[:=][[:space:]]*["\'][^"$[:space:]\'][^"[:space:]\']*["\']'    'hardcoded token'
	$'api_key[[:space:]]*[:=][[:space:]]*["\'][^"$[:space:]\'][^"[:space:]\']*["\']'  'hardcoded API key'
)

# scan_content <ref> <file>
# With an empty ref, reads the staged blob (:<file>).
scan_content() {
	local ref="$1" file="$2" found=0

	local grep_args=()
	local i
	for ((i = 0; i < ${#LABELS[@]}; i += 2)); do
		grep_args+=(-e "${LABELS[$i]}")
	done

	local matches
	matches=$(git show "${ref}:${file}" 2>/dev/null | grep -anE "${grep_args[@]}" 2>/dev/null || true)
	[ -z "$matches" ] && return 0

	local line lineno match label
	while IFS= read -r line; do
		[ -z "$line" ] && continue
		lineno="${line%%:*}"
		match="${line#*:}"

		label='sensitive data'
		for ((i = 0; i < ${#LABELS[@]}; i += 2)); do
			if printf '%s\n' "$match" | grep -aqE "${LABELS[$i]}" 2>/dev/null; then
				label="${LABELS[$((i + 1))]}"
				break
			fi
		done

		local snippet="${match:0:150}"
		snippet="${snippet#"${snippet%%[![:space:]]*}"}"
		printf '  %b%s:%s%b → %b%s%b\n' "$RED" "$file" "$lineno" "$NC" "$YELLOW" "$label" "$NC"
		printf '  %s\n' "$snippet"
		found=1
	done <<< "$matches"
	return "$found"
}

# scan_zfiles <ref> <nul-delimited-file-list>
scan_zfiles() {
	local ref="$1" zfile="$2" found=0 file
	while IFS= read -r -d '' file; do
		[ -z "$file" ] && continue
		scan_content "$ref" "$file" || found=1
	done < "$zfile"
	return "$found"
}

# scan_staged: scan blobs currently in the index.
scan_staged() {
	local tmp found=0
	tmp=$(mktemp) || return 1
	if ! git diff --cached --name-only --diff-filter=ACM -z >"$tmp"; then
		rm -f "$tmp"
		return 1
	fi
	scan_zfiles "" "$tmp" || found=1
	rm -f "$tmp"
	return "$found"
}

# scan_commit <commit>: scan every file changed by one commit.
scan_commit() {
	local commit="$1" tmp found=0
	tmp=$(mktemp) || return 1
	if ! git diff-tree --root --no-commit-id --name-only -r -m \
		--diff-filter=ACM -z "$commit" | sort -zu >"$tmp"; then
		rm -f "$tmp"
		return 1
	fi
	scan_zfiles "$commit" "$tmp" || found=1
	rm -f "$tmp"
	return "$found"
}
