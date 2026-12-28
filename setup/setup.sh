#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

if [[ "$(uname -s):$(uname -m)" != Linux:x86_64 || ! -x /usr/bin/gcc || ! -x /usr/bin/g++ ]]; then
  echo 'NILRT setup requires an x86_64 Linux runner with /usr/bin/gcc and /usr/bin/g++.' >&2
  exit 1
fi

setup_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
workdir="$(mktemp -d "${RUNNER_TEMP:?RUNNER_TEMP is required}/nilrt-2017.XXXXXXXX")"
trap 'rm -rf -- "$workdir"' EXIT

sdk_archive="${NILRT_SDK_ARCHIVE_INPUT:-${NILRT_SDK_ARCHIVE:-}}"
sysroot="$(bash "$setup_dir/../scripts/prepare_nilrt_sysroot.sh" "$workdir" "$sdk_archive")"
crt_dir="$sysroot/usr/lib"
if [[ ! -f "$crt_dir/crti.o" || ! -f "$sysroot/lib/libc.so.6" ]]; then
  echo 'The NILRT sysroot is missing crti.o or libc.so.6.' >&2
  exit 1
fi
for compiler in /usr/bin/gcc /usr/bin/g++; do
  if [[ "$("$compiler" --sysroot="$sysroot" "-B$crt_dir/" -print-file-name=crti.o)" != "$crt_dir/crti.o" ]]; then
    echo "$compiler did not select the NILRT startup object." >&2
    exit 1
  fi
done

# 将 SDK 运行库的 SONAME 和链接名放在同一目录，不修改 sysroot。
mkdir "$workdir/cxx-runtime"
for soname in libstdc++.so.6 libgcc_s.so.1; do
  # 只从目标动态加载器的标准目录选库，排除 SDK 内其他副本。
  candidate="$sysroot/lib/$soname"
  if [[ ! -e "$candidate" ]]; then
    candidate="$sysroot/usr/lib/$soname"
  fi
  if [[ ! -f "$candidate" ]]; then
    echo "Missing $soname in the NILRT sysroot's lib and usr/lib directories." >&2
    exit 1
  fi
  library="$(realpath -e "$candidate")"
  if [[ "$library" != "$sysroot/"* || ! -f "$library" ]]; then
    echo "Invalid $soname in the NILRT sysroot: $library" >&2
    exit 1
  fi
  printf 'NILRT runtime: %s -> %s\n' "$soname" "${library#"$sysroot/"}"
  ln -s "$library" "$workdir/cxx-runtime/$soname"
  ln -s "$soname" "$workdir/cxx-runtime/${soname%.*}"
done

ln -s "$sysroot" "$workdir/sysroot"
toolchain_file="$workdir/nilrt-x64.cmake"
cp "$setup_dir/nilrt-x64.cmake" "$toolchain_file"
pkg_config="$workdir/nilrt-pkg-config"
install -m 755 "$setup_dir/nilrt-pkg-config.sh" "$pkg_config"
printf 'sysroot=%s\ntoolchain-file=%s\npkg-config=%s\n' "$sysroot" "$toolchain_file" "$pkg_config" \
  >> "${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
trap - EXIT
