#!/usr/bin/env bash
# Pico Dev · Sculta standalone installer.
# Downloads the native Sculta release for this phone's CPU and installs `sculta` and `sculta-mcp`.
#
#   bash install_sculta.sh [--bin DIR]
#
# The app's Settings → Device tools → Sculta · 3D Modeling page runs sculta-setup.sh instead (it also keeps the setup
# files updated and knows Pico Dev's Ubuntu chroot). This script is for installing by hand in a terminal.
set -euo pipefail

say() { printf '==> %s\n' "$*"; }
ok()  { printf '✓ %s\n' "$*"; }
die() { printf '✗ %s\n' "$*" >&2; exit 1; }

BIN_DIR="${BIN_DIR:-}"
while [ $# -gt 0 ]; do
    case "$1" in
        --bin) [ $# -ge 2 ] || die "--bin needs a folder"; BIN_DIR="$2"; shift 2 ;;
        --bin=*) BIN_DIR="${1#--bin=}"; shift ;;
        -h | --help)
            printf 'Usage: bash install_sculta.sh [--bin DIR]\n'
            printf 'Installs sculta and sculta-mcp into DIR (default: $PREFIX/bin, or /usr/local/bin).\n'
            exit 0 ;;
        *) die "Unknown option: $1" ;;
    esac
done

if [ -z "$BIN_DIR" ]; then
    if [ -n "${PREFIX:-}" ] && [ -d "$PREFIX/bin" ]; then
        BIN_DIR="$PREFIX/bin"
    elif [ -d /usr/local/bin ] && { [ -w /usr/local/bin ] || [ "$(id -u)" = 0 ]; }; then
        BIN_DIR=/usr/local/bin
    else
        BIN_DIR="${HOME:-/root}/.local/bin"
    fi
fi
mkdir -p "$BIN_DIR" || die "Cannot create $BIN_DIR"

case "$(uname -m)" in
    aarch64 | arm64) SCULTA_ARCH=aarch64 ;;
    x86_64 | amd64) SCULTA_ARCH=x86_64 ;;
    *) die "Unsupported CPU for Sculta: $(uname -m)" ;;
esac
URL="https://github.com/wrong-nebula/sculta/releases/latest/download/sculta-linux-${SCULTA_ARCH}-musl.tar.gz"

say "Installing Sculta (${SCULTA_ARCH}) into $BIN_DIR…"
TMP="$(mktemp -d "${PREFIX:-${TMPDIR:-/tmp}}/sculta-install.XXXXXX" 2>/dev/null || mktemp -d)" || die "Cannot create a temporary folder"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT

download() {
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 3 -o "$2" "$1"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O "$2" "$1"
    else
        die "curl or wget is needed to download Sculta"
    fi
}

download "$URL" "$TMP/sculta.tar.gz" || die "Could not download $URL (check the network)"
tar -xzf "$TMP/sculta.tar.gz" -C "$TMP" || die "Could not extract $URL"
SRC="$TMP/sculta"
MCP="$TMP/sculta-mcp"
[ -f "$SRC" ] || SRC="$(find "$TMP" -maxdepth 2 -type f -name sculta | head -1)"
[ -f "$MCP" ] || MCP="$(find "$TMP" -maxdepth 2 -type f -name sculta-mcp | head -1)"
[ -f "$SRC" ] && [ -f "$MCP" ] || die "The Sculta archive does not contain sculta and sculta-mcp"

cp -f "$SRC" "$BIN_DIR/sculta" && cp -f "$MCP" "$BIN_DIR/sculta-mcp" || die "Cannot write into $BIN_DIR"
chmod 755 "$BIN_DIR/sculta" "$BIN_DIR/sculta-mcp" || die "Cannot make the Sculta binaries executable"

VERSION="$("$BIN_DIR/sculta" --version 2>&1)" || die "sculta was installed but does not run: $VERSION"
"$BIN_DIR/sculta-mcp" --help >/dev/null 2>&1 || die "sculta-mcp was installed but does not run"
ok "Sculta installed: $VERSION"
ok "  $BIN_DIR/sculta"
ok "  $BIN_DIR/sculta-mcp"
case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) printf 'Note: %s is not in PATH. Add it before running sculta from this shell.\n' "$BIN_DIR" ;;
esac
