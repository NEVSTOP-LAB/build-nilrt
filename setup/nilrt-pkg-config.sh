#!/usr/bin/env bash
set -euo pipefail

if ! command -v pkg-config >/dev/null; then
  echo 'Install pkg-config or pkgconf on the build host to query NILRT packages.' >&2
  exit 1
fi
root="$(realpath -e -- "$(dirname -- "${BASH_SOURCE[0]}")/sysroot")"

# 不读取宿主机默认目录或调用方遗留的 PKG_CONFIG_PATH。
unset PKG_CONFIG_PATH
export PKG_CONFIG_SYSROOT_DIR="$root"
export PKG_CONFIG_LIBDIR="$root/usr/lib/pkgconfig:$root/usr/share/pkgconfig:$root/lib/pkgconfig"
exec pkg-config "$@"
