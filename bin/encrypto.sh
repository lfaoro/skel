#!/usr/bin/env bash
# shellcheck shell=bash
#
# Encrypt/decrypt a tarball with age (authenticated, passphrase-based).
#
# Usage (direct):  ./encrypto.sh encrypt <dir>
#                  ./encrypto.sh decrypt <file.tgz.age>
# Usage (sourced): encrypt <dir>
#                  decrypt <file.tgz.age>
#
# encrypt: tarball -> .tgz.age; age prompts for a new passphrase.
# decrypt: .tgz.age -> tgz -> extract -> cleanup; age prompts for the
#          passphrase. Legacy .enc files are decrypted with a prompted
#          password, never an argv argument.

encrypt() {
  local input="${1-}"
  local base tarball encrypted_file tmpdir

  if [[ -z "$input" ]]; then
    printf 'Error: input directory or file required.\n' >&2
    return 1
  fi
  if [[ ! -e "$input" ]]; then
    printf "Error: input '%s' does not exist.\n" "$input" >&2
    return 1
  fi
  if ! command -v age >/dev/null 2>&1; then
    printf 'Error: age is required.\n' >&2
    return 1
  fi
  if ! command -v tar >/dev/null 2>&1; then
    printf 'Error: tar is required.\n' >&2
    return 1
  fi

  base="${input##*/}"
  encrypted_file="${base}.tgz.age"
  tmpdir=$(mktemp -d) || {
    printf 'Error: could not create a temporary directory.\n' >&2
    return 1
  }
  tarball="${tmpdir}/${base}.tgz"

  printf 'Creating tarball for %s\n' "$input"
  if ! tar -czf "$tarball" "$input"; then
    rm -rf "$tmpdir"
    printf 'Error: failed to create tarball.\n' >&2
    return 1
  fi

  printf 'Encrypting to %s (age will prompt for a passphrase)\n' "$encrypted_file"
  if ! age --passphrase --output "$encrypted_file" "$tarball"; then
    rm -rf "$tmpdir"
    rm -f "$encrypted_file"
    printf 'Error: encryption failed.\n' >&2
    return 1
  fi

  rm -rf "$tmpdir"
  printf 'Encrypted file: %s\n' "$encrypted_file"
  printf 'Decrypt with: decrypt %s\n' "$encrypted_file"
}

decrypt() {
  local encrypted_file="${1-}"
  local tarball tmpdir password

  if [[ -z "$encrypted_file" ]]; then
    printf 'Error: encrypted file required.\n' >&2
    return 1
  fi
  if [[ ! -e "$encrypted_file" ]]; then
    printf "Error: encrypted file '%s' does not exist.\n" "$encrypted_file" >&2
    return 1
  fi
  if ! command -v tar >/dev/null 2>&1; then
    printf 'Error: tar is required.\n' >&2
    return 1
  fi

  tmpdir=$(mktemp -d) || {
    printf 'Error: could not create a temporary directory.\n' >&2
    return 1
  }
  tarball="${tmpdir}/payload.tgz"

  case "$encrypted_file" in
    *.age)
      if ! command -v age >/dev/null 2>&1; then
        rm -rf "$tmpdir"
        printf 'Error: age is required.\n' >&2
        return 1
      fi
      printf 'Decrypting %s (age will prompt for the passphrase)\n' "$encrypted_file"
      if ! age --decrypt --output "$tarball" "$encrypted_file"; then
        rm -rf "$tmpdir"
        printf 'Error: decryption failed.\n' >&2
        return 1
      fi
      ;;
    *.enc)
      # Legacy: unauthenticated AES-CBC. Only kept so existing archives can
      # be read; new archives must use age. The password is prompted, never
      # accepted via argv.
      if ! command -v openssl >/dev/null 2>&1; then
        rm -rf "$tmpdir"
        printf 'Error: openssl is required for legacy .enc files.\n' >&2
        return 1
      fi
      printf 'Warning: %s is a legacy unauthenticated archive.\n' "$encrypted_file" >&2
      if [[ -n "${ZSH_VERSION:-}" ]]; then
        read -rs "password?Legacy password: "
      else
        read -rsp 'Legacy password: ' password
      fi
      printf '\n'
      if ! printf '%s\n' "$password" | openssl enc -aes-256-cbc -pbkdf2 -d \
        -pass stdin -in "$encrypted_file" -out "$tarball" 2>/dev/null; then
        unset password
        rm -rf "$tmpdir"
        printf 'Error: legacy decryption failed.\n' >&2
        return 1
      fi
      unset password
      ;;
    *)
      rm -rf "$tmpdir"
      printf 'Error: input must be a .age file (or legacy .enc).\n' >&2
      return 1
      ;;
  esac

  printf 'Extracting %s\n' "$encrypted_file"
  if ! tar -xzf "$tarball"; then
    rm -rf "$tmpdir"
    printf 'Error: failed to extract tarball.\n' >&2
    return 1
  fi

  rm -rf "$tmpdir"
  printf 'Decryption and extraction complete.\n'
}

# Direct execution only — nothing below leaks into shell when sourced
if [[ "${BASH_SOURCE[0]:-}" == "${0}" ]]; then
  set -euo pipefail

  usage() {
    cat >&2 <<-EOF
	Usage (direct):  $0 encrypt <directory_or_file>
	                 $0 decrypt <file.tgz.age>
	Usage (sourced): encrypt <directory_or_file>
	                 decrypt <file.tgz.age>
	  encrypt: Create a tarball and encrypt it with age (passphrase prompted).
	  decrypt: Decrypt and extract a .tgz.age file (passphrase prompted).
	           Legacy .enc files are supported for reading only.
	EOF
    exit 1
  }

  if [[ $# -ne 2 ]]; then
    usage
  fi

  case "${1-}" in
    encrypt) encrypt "${2-}" ;;
    decrypt) decrypt "${2-}" ;;
    *) usage ;;
  esac
fi