#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

if [[ "$#" -eq 0 ]]; then
  echo "Usage: $0 <shared-library>..." >&2
  exit 2
fi
if ! command -v readelf >/dev/null; then
  echo 'Install binutils on the build host to verify NILRT libraries.' >&2
  exit 2
fi

status=0
for library in "$@"; do
  if [[ ! -f "$library" ]]; then
    printf 'Missing shared library: %s\n' "$library" >&2
    status=1
    continue
  fi
  if ! header="$(readelf -h -- "$library")" ||
     [[ "${header%%$'\n'*}" != 'ELF Header:' ]] ||
     ! grep -Eq 'Class:[[:space:]]+ELF64$' <<< "$header" ||
     ! grep -Eq 'Type:[[:space:]]+DYN([[:space:]]|$)' <<< "$header" ||
     ! grep -Eq 'Machine:[[:space:]]+Advanced Micro Devices X86-64$' <<< "$header"; then
    printf 'Expected an ELF64 x86-64 shared library: %s\n' "$library" >&2
    status=1
    continue
  fi
  dynamic="$(readelf -d -- "$library")"
  if grep -Eq '\(FLAGS_1\).*Flags:.*\bPIE\b|There is no dynamic section' <<< "$dynamic"; then
    printf 'Expected a dynamically linked shared library, not an executable: %s\n' "$library" >&2
    status=1
    continue
  fi

  # 只检查对外部库的版本需求，不把产物自己定义的版本算进去。
  versions="$(readelf --version-info --wide -- "$library")"
  required="$(awk '/^Version needs section/{needed=1; next}
    needed && !NF{needed=0}
    needed{for(i=1;i<NF;i++) if($i=="Name:") print $(i+1)}' <<< "$versions")"
  for baseline in GLIBC_2.17 GLIBCXX_3.4.20 CXXABI_1.3.8; do
    family="${baseline%_*}"
    highest=
    while IFS= read -r version; do
      [[ "$version" == "${family}_"* ]] || continue
      if [[ ! "${version#*_}" =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
        printf '%s: unsupported ABI version %s\n' "$library" "$version" >&2
        status=1
        continue
      fi
      highest="$(printf '%s\n' "$highest" "$version" | sort -V | tail -n 1)"
    done <<< "$required"
    if [[ -n "$highest" && "$(printf '%s\n' "$highest" "$baseline" | sort -V | tail -n 1)" != "$baseline" ]]; then
      printf '%s: %s exceeds %s\n' "$library" "$highest" "$baseline" >&2
      status=1
    else
      printf '%s: max %s (baseline %s)\n' "$library" "${highest:-none}" "$baseline"
    fi
  done
done
exit "$status"
