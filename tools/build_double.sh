#!/usr/bin/env bash
# Build Godot double-precision editor / export template and install to
# ../godot-bin/double/<platform>/<arch>/ (canonical names for build_channel.sh).
#
# Usage (from godot/):
#   tools/build_double.sh all
#   tools/build_double.sh editor [--jobs 8] [--arch arm64]
#   tools/build_double.sh template | template-debug | deps | install | clean
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GODOT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
WORKSPACE_ROOT="$(cd "$GODOT_ROOT/.." && pwd)"
BIN_DIR="$GODOT_ROOT/bin"

ACTION="all"
JOBS=""
ARCH=""

die() {
  echo "[build_double] ERROR: $*" >&2
  exit 1
}

info() {
  echo "[build_double] $*"
}

host_os() {
  case "$(uname -s)" in
    Darwin) echo darwin ;;
    Linux) echo linux ;;
    MINGW*|MSYS*|CYGWIN*|Windows_NT) echo windows ;;
    *) die "unsupported OS: $(uname -s)" ;;
  esac
}

host_platform() {
  case "$(host_os)" in
    darwin) echo macos ;;
    linux) echo linux ;;
    windows) echo windows ;;
  esac
}

host_arch() {
  case "$(uname -m)" in
    arm64|aarch64) echo arm64 ;;
    x86_64|amd64) echo x86_64 ;;
    *) die "unsupported arch: $(uname -m)" ;;
  esac
}

resolve_jobs() {
  if [[ -n "$JOBS" && "$JOBS" -gt 0 ]]; then
    echo "$JOBS"
    return
  fi
  if command -v nproc >/dev/null 2>&1; then
    nproc
    return
  fi
  if command -v sysctl >/dev/null 2>&1; then
    local n
    n="$(sysctl -n hw.ncpu 2>/dev/null || true)"
    if [[ -n "$n" && "$n" -gt 0 ]]; then
      echo "$n"
      return
    fi
  fi
  echo 8
}

resolve_arch() {
  if [[ -n "$ARCH" ]]; then
    echo "$ARCH"
  else
    host_arch
  fi
}

find_python() {
  if command -v python3 >/dev/null 2>&1; then
    echo python3
  elif command -v python >/dev/null 2>&1; then
    echo python
  else
    die "Python 3 not found (install python3 + scons: python3 -m pip install scons)"
  fi
}

scons_platform() {
  case "$(host_os)" in
    darwin) echo macos ;;
    linux) echo linuxbsd ;;
    windows) echo windows ;;
  esac
}

run_scons() {
  local py jobs_n arch_n plat
  py="$(find_python)"
  jobs_n="$(resolve_jobs)"
  arch_n="$(resolve_arch)"
  plat="$(scons_platform)"
  local -a args=(
    -m SCons
    "platform=$plat"
    "precision=double"
    "arch=$arch_n"
    "-j${jobs_n}"
  )
  # Windows extras only when somehow run under mingw; native mac/linux skip.
  if [[ "$(host_os)" == "windows" ]]; then
    args+=(d3d12=yes angle=yes)
  fi
  args+=("$@")
  info "scons ${args[*]}  (cwd=$GODOT_ROOT)"
  (
    cd "$GODOT_ROOT"
    "$py" "${args[@]}"
  )
}

install_dir() {
  echo "$WORKSPACE_ROOT/godot-bin/double/$(host_platform)/$(resolve_arch)"
}

copy_one() {
  local from="$1" to="$2"
  [[ -f "$from" ]] || die "missing build artifact: $from"
  mkdir -p "$(dirname "$to")"
  cp -f "$from" "$to"
  # Preserve +x on Unix binaries
  chmod +x "$to" 2>/dev/null || true
  local bytes
  bytes="$(wc -c < "$from" | tr -d ' ')"
  info "install $to ($((bytes / 1024 / 1024)) MB)"
}

pack_macos_template_zip() {
  local bin_path="$1" inner_bin="$2" dest_zip="$3"
  [[ -f "$bin_path" ]] || die "missing macOS template binary: $bin_path"
  local templ="$GODOT_ROOT/misc/dist/macos_template.app"
  [[ -d "$templ" ]] || die "missing macos_template.app skeleton: $templ"
  local stage tmp_zip
  stage="$(mktemp -d)"
  cp -R "$templ" "$stage/macos_template.app"
  # 产品显示名口径（docs/EARTH.md §5.13）：CFBundleName / CFBundleDisplayName 写死「航天工坊」，
  # 绝不触碰 $binary 占位符（plist 含行级占位符，须走纯文本替换）。
  local plist="$stage/macos_template.app/Contents/Info.plist"
  if [[ -f "$plist" ]]; then
    sed -i '' 's|<string>\$name</string>|<string>航天工坊</string>|g' "$plist"
  fi
  mkdir -p "$stage/macos_template.app/Contents/MacOS"
  cp -f "$bin_path" "$stage/macos_template.app/Contents/MacOS/$inner_bin"
  chmod +x "$stage/macos_template.app/Contents/MacOS/$inner_bin"
  mkdir -p "$(dirname "$dest_zip")"
  tmp_zip="$stage/out.zip"
  (cd "$stage" && zip -q -r "$tmp_zip" macos_template.app)
  mv -f "$tmp_zip" "$dest_zip"
  rm -rf "$stage"
  local bytes
  bytes="$(wc -c < "$dest_zip" | tr -d ' ')"
  info "install $dest_zip ($((bytes / 1024 / 1024)) MB)"
}

find_macos_template_zip() {
  local inner_bin="${1:-godot_macos_release.universal}"
  local zip
  shopt -s nullglob
  local -a candidates=(
    "$BIN_DIR"/godot_macos_template_release*.zip
    "$BIN_DIR"/macos_template*.zip
    "$BIN_DIR"/*.zip
  )
  shopt -u nullglob
  for zip in "${candidates[@]}"; do
    [[ -f "$zip" ]] || continue
    if unzip -l "$zip" 2>/dev/null | grep -q "macos_template.app/Contents/MacOS/${inner_bin}"; then
      echo "$zip"
      return 0
    fi
  done
  return 1
}

install_editor() {
  local arch_n dest plat
  arch_n="$(resolve_arch)"
  dest="$(install_dir)"
  plat="$(host_platform)"
  case "$plat" in
    macos)
      copy_one "$BIN_DIR/godot.macos.editor.double.$arch_n" "$dest/godot"
      ;;
    linux)
      copy_one "$BIN_DIR/godot.linuxbsd.editor.double.$arch_n" "$dest/godot"
      ;;
    *)
      die "install_editor: unexpected platform $plat (use build_double.ps1 on Windows)"
      ;;
  esac
}

install_template() {
  local arch_n dest plat zip raw
  arch_n="$(resolve_arch)"
  dest="$(install_dir)"
  plat="$(host_platform)"
  case "$plat" in
    macos)
      raw="$BIN_DIR/godot.macos.template_release.double.$arch_n"
      if [[ -f "$raw" ]]; then
        pack_macos_template_zip "$raw" "godot_macos_release.universal" "$dest/godot_template_release.zip"
      elif zip="$(find_macos_template_zip godot_macos_release.universal)"; then
        copy_one "$zip" "$dest/godot_template_release.zip"
      else
        die "macOS release template not found under $BIN_DIR"
      fi
      ;;
    linux)
      copy_one "$BIN_DIR/godot.linuxbsd.template_release.double.$arch_n" "$dest/godot_template_release"
      ;;
    *)
      die "install_template: unexpected platform $plat (use build_double.ps1 on Windows)"
      ;;
  esac
}

install_template_debug() {
  local arch_n dest plat raw
  arch_n="$(resolve_arch)"
  dest="$(install_dir)"
  plat="$(host_platform)"
  case "$plat" in
    macos)
      raw="$BIN_DIR/godot.macos.template_debug.double.$arch_n"
      pack_macos_template_zip "$raw" "godot_macos_debug.universal" "$dest/godot_template_debug.zip"
      ;;
    linux)
      copy_one "$BIN_DIR/godot.linuxbsd.template_debug.double.$arch_n" "$dest/godot_template_debug"
      ;;
    *)
      die "install_template_debug: unexpected platform $plat (use build_double.ps1 on Windows)"
      ;;
  esac
}

install_all_present() {
  local arch_n plat any=0
  arch_n="$(resolve_arch)"
  plat="$(host_platform)"
  case "$plat" in
    macos)
      if [[ -f "$BIN_DIR/godot.macos.editor.double.$arch_n" ]]; then
        install_editor
        any=1
      fi
      if [[ -f "$BIN_DIR/godot.macos.template_release.double.$arch_n" ]] || find_macos_template_zip godot_macos_release.universal >/dev/null; then
        install_template
        any=1
      fi
      if [[ -f "$BIN_DIR/godot.macos.template_debug.double.$arch_n" ]]; then
        install_template_debug
        any=1
      fi
      ;;
    linux)
      if [[ -f "$BIN_DIR/godot.linuxbsd.editor.double.$arch_n" ]]; then
        install_editor
        any=1
      fi
      if [[ -f "$BIN_DIR/godot.linuxbsd.template_release.double.$arch_n" ]]; then
        install_template
        any=1
      fi
      if [[ -f "$BIN_DIR/godot.linuxbsd.template_debug.double.$arch_n" ]]; then
        install_template_debug
        any=1
      fi
      ;;
  esac
  [[ "$any" -eq 1 ]] || die "nothing to install under $BIN_DIR for $plat/$arch_n"
}

install_deps() {
  local py os
  py="$(find_python)"
  os="$(host_os)"
  case "$os" in
    darwin)
      info "install Vulkan SDK (official misc/scripts/install_vulkan_sdk_macos.sh)"
      bash "$GODOT_ROOT/misc/scripts/install_vulkan_sdk_macos.sh"
      ;;
    linux)
      info "Linux: ensure Vulkan loader / headers via distro packages (no bundled install script)"
      info "e.g. Debian/Ubuntu: sudo apt install libvulkan-dev vulkan-tools"
      ;;
    *)
      die "deps on this OS: use tools/build_double.ps1 deps"
      ;;
  esac
}

usage() {
  cat <<EOF
Usage: tools/build_double.sh <deps|editor|template|template-debug|all|install|clean> [--jobs N] [--arch x86_64|arm64]
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    deps|editor|template|template-debug|all|install|clean)
      ACTION="$1"
      shift
      ;;
    --jobs)
      [[ $# -ge 2 ]] || die "--jobs requires a value"
      JOBS="$2"
      shift 2
      ;;
    --arch)
      [[ $# -ge 2 ]] || die "--arch requires a value"
      ARCH="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
done

info "action=$ACTION jobs=$(resolve_jobs) platform=$(host_platform) arch=$(resolve_arch)"

case "$ACTION" in
  deps)
    install_deps
    ;;
  editor)
    run_scons "target=editor"
    install_editor
    ;;
  template)
    run_scons "target=template_release"
    install_template
    ;;
  template-debug)
    run_scons "target=template_debug"
    install_template_debug
    ;;
  all)
    run_scons "target=editor"
    run_scons "target=template_release"
    run_scons "target=template_debug"
    install_editor
    install_template
    install_template_debug
    ;;
  install)
    install_all_present
    ;;
  clean)
    run_scons --clean "target=editor"
    run_scons --clean "target=template_release"
    run_scons --clean "target=template_debug"
    ;;
esac

info "done ($ACTION)"
