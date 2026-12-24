#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

build="$1"
sysroot="$2"
runtime="$(dirname "$3")/cxx-runtime"
c="$build/libnilrt_smoke_c.so"
cpp="$build/libnilrt_smoke_cpp.so"

for lib in "$c" "$cpp"; do
  header="$(readelf -h "$lib")"
  grep -E 'Class: +ELF64$' <<< "$header"
  grep -E 'Type: +DYN ' <<< "$header"
  grep -E 'Machine: +Advanced Micro Devices X86-64$' <<< "$header"
done
grep -Fx "$sysroot/lib/libc.so.6" "$build/link.log"
grep -Fx "$runtime/libstdc++.so" "$build/link.log"
bash scripts/check_linux_glibc.sh 2.17 "$c" "$cpp"
bash scripts/check_linux_runtime_deps.sh "$c"
readelf -d "$cpp" | grep -E '\(NEEDED\).*\[libstdc\+\+\.so\.6\]'

# 比较探针的实际版本需求和 SDK 运行库的版本定义，而非宿主机运行库。
version_names() {
  readelf --version-info --wide "$1" |
    sed -n "/Version $2 section/,/^$/p" |
    grep -oE '(GLIBCXX|CXXABI)_[0-9]+(\.[0-9]+)*' | sort -u
}
required="$(version_names "$cpp" needs)"
provided="$(version_names "$runtime/libstdc++.so.6" definition)"
for family in GLIBCXX CXXABI; do
  required_family="$(grep "^${family}_" <<< "$required")"
  provided_family="$(grep "^${family}_" <<< "$provided")"
  printf '%s: required %s; SDK maximum %s\n' "$family" \
    "$(paste -sd, <<< "$required_family")" "$(sort -V <<< "$provided_family" | tail -n 1)"
done
missing="$(comm -23 <(printf '%s\n' "$required") <(printf '%s\n' "$provided"))"
if [[ -n "$missing" ]]; then
  printf 'Missing SDK C++ ABI versions:\n%s\n' "$missing" >&2
  exit 1
fi

stage="$build/sdk-runtime"
mkdir "$stage"
cp -L "$runtime/libstdc++.so.6" "$runtime/libgcc_s.so.1" "$stage/"
docker run --rm -v "$(realpath "$build"):/probe:ro" -e LD_LIBRARY_PATH=/probe/sdk-runtime \
  quay.io/pypa/manylinux2014_x86_64 /opt/python/cp311-cp311/bin/python -c '
import ctypes
import os

assert os.confstr("CS_GNU_LIBC_VERSION") == "glibc 2.17"
c = ctypes.CDLL("/probe/libnilrt_smoke_c.so", mode=os.RTLD_NOW)
cpp = ctypes.CDLL("/probe/libnilrt_smoke_cpp.so", mode=os.RTLD_NOW)
assert c.nilrt_c_tick() == 0
cpp.nilrt_cpp_at.argtypes = [ctypes.c_char_p, ctypes.c_uint]
assert cpp.nilrt_cpp_at(b"NILRT", 1) == ord("I")
assert cpp.nilrt_cpp_at(b"NILRT", 5) == -1
with open("/proc/self/maps") as maps:
    loaded = maps.read()
assert "/probe/sdk-runtime/libstdc++.so.6" in loaded
assert "/probe/sdk-runtime/libgcc_s.so.1" in loaded
print("C and C++ probes ran with glibc 2.17 and the SDK C++ runtime")
'
