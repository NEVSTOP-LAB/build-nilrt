#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

sysroot="$(realpath -e -- "$1")"
if [[ "$(basename -- "$sysroot")" != core2-64-nilrt-linux || ! -f "$sysroot/usr/include/features.h" ]]; then
  echo 'Expected the validated NILRT x64 target sysroot.' >&2
  exit 1
fi

scratch="$(mktemp -d "${RUNNER_TEMP:?RUNNER_TEMP is required}/nilrt-repack.XXXXXXXX")"
trap 'rm -rf -- "$scratch"' EXIT
archive="$scratch/nilrt-2017-x64-sysroot.tar.xz"

# 只归档目标目录，统一元数据，同时保留文件权限及软、硬链接。
pack() {
  tar --sort=name --format=gnu --owner=0 --group=0 --numeric-owner --mtime=@0 \
    -cf - -C "$(dirname -- "$1")" -- "$(basename -- "$1")"
}
pack "$sysroot" | xz -T1 -6 > "$archive"
printf 'Target sysroot archive: %s bytes\n' "$(stat -c %s -- "$archive")"
printf 'Target sysroot SHA-256: %s\n' "$(sha256sum < "$archive" | cut -d ' ' -f 1)"

# 后续构建使用重新解包的目录，原有工具链和运行库链接不需要改变。
mkdir "$scratch/replay"
tar -xJf "$archive" -C "$scratch/replay" --same-permissions --no-same-owner
replay="$scratch/replay/core2-64-nilrt-linux"
original_digest="$(xz -dc -- "$archive" | sha256sum)"
replay_digest="$(pack "$replay" | sha256sum)"
if [[ "$original_digest" != "$replay_digest" ]]; then
  echo 'Repacked sysroot changed file contents, types, permissions or links.' >&2
  exit 1
fi
mv -- "$sysroot" "$scratch/original"
mv -- "$replay" "$sysroot"
printf 'Repacked target sysroot round-tripped without file or link changes.\n'
