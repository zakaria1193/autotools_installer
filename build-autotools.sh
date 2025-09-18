#!/usr/bin/env bash
set -euo pipefail

# Usage:
#   ./build-autotools.sh autoconf:2.71 automake:1.16.5 [autoconf:2.69 ...]
#
# Result (in current dir):
#   autoconf-2.71/                # unpacked source
#   autoconf-2.71-builddir/       # out-of-tree build dir
#   autoconf-2.71-bindir/         # install prefix (bin/, share/, etc.)
#   automake-1.16.5/
#   automake-1.16.5-builddir/
#   automake-1.16.5-bindir/
#
# Then you can select a version by:
#   export PATH="$PWD/autoconf-2.71-bindir/bin:$PATH"
#   export PATH="$PWD/automake-1.16.5-bindir/bin:$PATH"

# ---------- config ----------
GNU_BASE="https://ftp.gnu.org/gnu"   # Alt mirror: https://ftpmirror.gnu.org
PARALLEL="${PARALLEL:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)}"

have() { command -v "$1" >/dev/null 2>&1; }
fetch() {
  local url="$1" out="$2"
  if have curl; then
    curl -LfsS "$url" -o "$out"
  elif have wget; then
    wget -q "$url" -O "$out"
  else
    echo "Need curl or wget to download: $url" >&2
    exit 1
  fi
}

color() { printf "\033[%sm%s\033[0m" "$1" "$2"; }  # e.g. color "1;32" "OK"
say()   { echo -e "[$(color '1;34' INFO)] $*"; }
ok()    { echo -e "[$(color '1;32' OK  )] $*"; }
err()   { echo -e "[$(color '1;31' ERR )] $*" >&2; }

need_tools() {
  local missing=()
  for t in tar make gcc perl m4; do
    have "$t" || missing+=("$t")
  done
  if ((${#missing[@]})); then
    err "Missing required tools: ${missing[*]} (install with your package manager)"
    exit 1
  fi
}

# $1=name (autoconf|automake)
# $2=version
# Handles .tar.xz primary; falls back to .tar.gz if needed
download_and_unpack() {
  local name="$1" ver="$2"
  local dir="$PWD"
  local subdir="$name"
  local base="$GNU_BASE/$subdir/$name-$ver"
  local tarxz="$name-$ver.tar.xz"
  local targz="$name-$ver.tar.gz"

  if [[ ! -d "$name-$ver" ]]; then
    say "Downloading $name-$ver source…"
    if fetch "$base.tar.xz" "$tarxz"; then
      :
    else
      say "Falling back to .tar.gz for $name-$ver…"
      fetch "$base.tar.gz" "$targz"
    fi

    if [[ -f "$tarxz" ]]; then
      tar -xf "$tarxz"
    else
      tar -xf "$targz"
    fi
  else
    say "Source dir $name-$ver already exists, skipping download/unpack."
  fi
}

build_install() {
  local name="$1" ver="$2"
  local src="$PWD/$name-$ver"
  local bld="$PWD/$name-$ver-builddir"
  local dst="$PWD/$name-$ver-bindir"

  mkdir -p "$bld" "$dst"
  pushd "$bld" >/dev/null

  say "Configuring $name-$ver (out-of-tree) → prefix=$dst"
  "$src/configure" --prefix="$dst" >/dev/null

  say "Building $name-$ver (make -j$PARALLEL)…"
  make -j"$PARALLEL" >/dev/null

  say "Installing $name-$ver…"
  make install >/dev/null

  popd >/dev/null
  ok "$name-$ver installed to $dst"
  echo "Add to PATH:"
  echo "  export PATH=\"$dst/bin:\$PATH\""
}

build_one() {
  local spec="$1"
  if [[ "$spec" != *:* ]]; then
    err "Spec must be name:version (e.g., autoconf:2.71)"
    exit 1
  fi
  local name="${spec%%:*}"
  local ver="${spec##*:}"

  case "$name" in
    autoconf|automake) ;;
    *)
      err "Unsupported package: $name (supported: autoconf, automake)"
      exit 1
      ;;
  esac

  download_and_unpack "$name" "$ver"
  build_install "$name" "$ver"
}

main() {
  if (($# == 0)); then
    cat >&2 <<'EOF'
Usage:
  ./build-autotools.sh autoconf:2.71 automake:1.16.5 [...]

Notes:
  - Builds out-of-tree and installs in per-version *-bindir under the current directory.
  - You select a version by adding its bin dir to PATH.
  - Set PARALLEL=N to control make -j.

Examples:
  ./build-autotools.sh autoconf:2.71 automake:1.16.5
  PARALLEL=8 ./build-autotools.sh autoconf:2.69 automake:1.15.1
EOF
    exit 2
  fi

  need_tools

  for spec in "$@"; do
    build_one "$spec"
  done
}

main "$@"
