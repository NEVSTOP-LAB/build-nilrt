#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

workdir="$1"
archive="$workdir/nilrt-2017.tar.bz2"
curl --fail --location --retry 2 --max-time 180 --proto '=https' --proto-redir '=https' \
  --output "$archive" \
  'https://download.ni.com/support/softlib/labview/labview_rt/2017/Linux%20Toolchains/win32/oecore-i686-core2-64-toolchain-5.0.tar.bz2'
printf '%s  %s\n' 57eb8bc613cad9b34fc377860ee472999a92b7fd1d76bc100fe78a38ac8133ac "$archive" | sha256sum --check >&2

members="$workdir/nilrt-2017-members"
tar -tjf "$archive" > "$members"
mapfile -t roots < <(grep -E '(^|/)sysroots/core2-64-nilrt-linux/$' "$members")
if [[ ${#roots[@]} != 1 ]]; then
  echo 'Expected exactly one 2017 NILRT target sysroot in the SDK.' >&2
  exit 1
fi
extracted="$workdir/nilrt-2017"
mkdir "$extracted"
tar -xjf "$archive" -C "$extracted" "${roots[0]}"
sysroot="$(realpath -e "$extracted/${roots[0]}")"
if [[ ! -f "$sysroot/usr/include/features.h" ]]; then
  echo 'The extracted NILRT sysroot is missing usr/include/features.h.' >&2
  exit 1
fi
rm -- "$archive" "$members"
printf '%s\n' "$sysroot"
