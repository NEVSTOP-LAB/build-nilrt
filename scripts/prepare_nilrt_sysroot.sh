#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

workdir="$1"
archive="${2:-}"
downloaded="$workdir/nilrt-2017.tar.bz2"
if [[ -z "$archive" ]]; then
  archive="$downloaded"
  curl --fail --location --retry 2 --max-time 180 --proto '=https' --proto-redir '=https' \
    --output "$archive" \
    'https://download.ni.com/support/softlib/labview/labview_rt/2017/Linux%20Toolchains/win32/oecore-i686-core2-64-toolchain-5.0.tar.bz2'
elif [[ ! -f "$archive" || ! -r "$archive" ]]; then
  printf 'SDK archive is not a readable file: %s\n' "$archive" >&2
  exit 1
fi
# 两种来源使用同一个固定校验值，不改动调用方提供的归档。
actual_checksum="$(sha256sum < "$archive")"
if [[ "${actual_checksum%% *}" != 57eb8bc613cad9b34fc377860ee472999a92b7fd1d76bc100fe78a38ac8133ac ]]; then
  printf 'SDK archive failed SHA-256 verification: %s\n' "$archive" >&2
  exit 1
fi
printf 'Verified original SDK archive: %s bytes\n' "$(stat -c %s -- "$archive")" >&2

members="$workdir/nilrt-2017-members"
tar --force-local -tjf "$archive" > "$members"
mapfile -t roots < <(grep -E '(^|/)sysroots/core2-64-nilrt-linux/$' "$members")
if [[ ${#roots[@]} != 1 ]]; then
  echo 'Expected exactly one 2017 NILRT target sysroot in the SDK.' >&2
  exit 1
fi
extracted="$workdir/nilrt-2017"
mkdir "$extracted"
tar --force-local -xjf "$archive" -C "$extracted" "${roots[0]}"
sysroot="$(realpath -e "$extracted/${roots[0]}")"
if [[ ! -f "$sysroot/usr/include/features.h" ]]; then
  echo 'The extracted NILRT sysroot is missing usr/include/features.h.' >&2
  exit 1
fi
if [[ -z "${2:-}" ]]; then
  rm -- "$downloaded"
fi
rm -- "$members"
printf '%s\n' "$sysroot"
