#!/data/data/com.termux/files/usr/bin/bash
# Pico Dev · Sculta 3D Modeling setup.
# Pico Dev's Settings → Device tools → Sculta · 3D Modeling runs these steps; you (or an agent) can run them in the
# terminal too.
#
#   bash sculta-setup.sh help       list the steps
#   bash sculta-setup.sh install    download sculta and sculta-mcp (native Rust binaries, no container needed)
#   bash sculta-setup.sh doctor     verify sculta --version and sculta-mcp --help
#
# Agents connect with: sculta-mcp --root <project folder> (stdio MCP server).
# Source: Pico-Dev-RSS/sculta/skills/sculta/scripts/ (Pico Dev downloads this folder into $PREFIX/share/picodev-sculta/).
set -uo pipefail

say() { printf '==> %s\n' "$*"; }
ok()  { printf '✓ %s\n' "$*"; }
die() { printf '✗ %s\n' "$*" >&2; exit 1; }
head1() { local s="${1:-}"; printf '%s\n' "${s%%$'\n'*}"; }

# Where the tools run. In Pico Dev's terminal (Termux) they install into Pico Dev's own $PREFIX/bin. In Pico Dev's
# Ubuntu chroot (rooted phones) the agents run inside the chroot, so the script is run there as root with
# PICODEV_RUNTIME=chroot and installs into /usr/local/bin. The optional `uv` step (used by other MCP presets such as
# Unity and the Python presets) installs uv/uvx into the shared Ubuntu container, or into the chroot.
HOST=termux
if [ -f /etc/os-release ] && [ -x /usr/bin/apt-get ]; then
    HOST=chroot
    tp=$(sed -n 's/^TracerPid:[[:space:]]*//p' /proc/self/status 2>/dev/null)
    if [ -n "$tp" ] && [ "$tp" != 0 ] && grep -qi proot "/proc/$tp/comm" 2>/dev/null; then HOST=proot; fi
fi
[ "$HOST" = proot ] && die "This is inside the proot-distro container. Run the script in Pico Dev's terminal (Termux), outside the container: type exit first."
RUNTIME="${PICODEV_RUNTIME:-${PICO_DEV_RUNTIME:-$HOST}}"
case "$RUNTIME" in
    chroot | termux) ;;
    *) die "Unknown runtime '$RUNTIME': use chroot (Pico Dev's Ubuntu chroot) or termux" ;;
esac
[ "$RUNTIME" = chroot ] && [ "$HOST" = termux ] && die "Asked for the chroot runtime, but this is Termux (Pico Dev's own environment), not the Ubuntu chroot. Run it inside the chroot, or without it here."
[ "$RUNTIME" = termux ] && [ "$HOST" = chroot ] && die "Asked for the termux runtime, but this is the Ubuntu chroot. Run it here as: sudo env PICODEV_RUNTIME=chroot bash $0 ${*:-help}"

C=ubuntu
IMAGE=ubuntu:24.04
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ "$RUNTIME" = chroot ]; then
    [ "$(id -u)" = 0 ] || die "In the Ubuntu chroot this script runs as root: sudo env PICODEV_RUNTIME=chroot bash $0 ${*:-help}"
    U="${PICODEV_USER:-${PICO_DEV_USER:-${SUDO_USER:-}}}"
    UH=""
    [ -n "$U" ] && UH=$(getent passwd "$U" | cut -d: -f6)
    [ -n "$UH" ] || { U=""; UH=/root; }
    export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin DEBIAN_FRONTEND=noninteractive
    ROOTFS=""
    SHARE=/opt/picodev/share/picodev-sculta
    LEGACY_SHARE=/opt/picodev/share/picodev-blender
    P=""
    H="$UH"
    BIN=/usr/local/bin
else
    # Pico Dev's terminal sets PREFIX and HOME to its own folders, Termux to com.termux's. If PREFIX is missing, the
    # folder this script was downloaded into ($PREFIX/share/picodev-sculta) tells where the prefix is.
    P="${PREFIX:-}"
    if [ -z "$P" ] || [ ! -x "$P/bin/bash" ]; then
        case "$HERE" in
            */share/picodev-sculta) P="${HERE%/share/picodev-sculta}" ;;
        esac
    fi
    [ -n "$P" ] || P=/data/data/com.termux/files/usr
    H="${HOME:-}"
    [ -n "$H" ] || H=/data/data/com.termux/files/home
    export PREFIX="$P" PATH="$P/bin:$PATH" TMPDIR="${TMPDIR:-$P/tmp}" DEBIAN_FRONTEND=noninteractive
    ROOTFS="$P/var/lib/proot-distro/containers/$C/rootfs"
    U=""
    UH=/root
    SHARE="$P/share/picodev-sculta"
    LEGACY_SHARE="$P/share/picodev-blender"
    BIN="$P/bin"
fi
export PATH="$BIN:$PATH"

case "$(uname -m)" in
    aarch64 | arm64) SCULTA_ARCH=aarch64 ;;
    x86_64 | amd64) SCULTA_ARCH=x86_64 ;;
    *) die "Unsupported CPU for Sculta: $(uname -m)" ;;
esac
SCULTA_URL_BASE="${SCULTA_URL_BASE:-https://github.com/wrong-nebula/sculta/releases/latest/download}"
SCULTA_URL="$SCULTA_URL_BASE/sculta-linux-${SCULTA_ARCH}-musl.tar.gz"

# Astral's uv release for this CPU (aarch64 / x86_64). UV_VERSION pins a release tag instead of the latest one.
case "$(uname -m)" in
    x86_64 | amd64) UV_ARCH=x86_64 ;;
    aarch64 | arm64) UV_ARCH=aarch64 ;;
    *) die "Unsupported CPU for uv: $(uname -m)" ;;
esac
if [ -n "${UV_VERSION:-}" ]; then
    UV_URL="https://github.com/astral-sh/uv/releases/download/$UV_VERSION/uv-$UV_ARCH-unknown-linux-gnu.tar.gz"
else
    UV_URL="https://github.com/astral-sh/uv/releases/latest/download/uv-$UV_ARCH-unknown-linux-gnu.tar.gz"
fi

# ---------------- download helper ----------------

ensure_downloader() {
    command -v curl >/dev/null 2>&1 && return 0
    command -v wget >/dev/null 2>&1 && return 0
    if [ "$RUNTIME" = chroot ] || [ -x "$ROOTFS/usr/bin/apt-get" ] || command -v apt-get >/dev/null 2>&1; then
        say "Installing curl…"
        if [ "$RUNTIME" = chroot ]; then
            dpkg --configure -a >/dev/null 2>&1 || true
            apt-get update -q || die "apt-get update failed (check the network)"
            apt-get install -y -q --no-install-recommends curl ca-certificates || die "Could not install curl"
        else
            dpkg --configure -a >/dev/null 2>&1 || true
            apt-get update -q || die "apt-get update failed in Termux (check the network, or run: pkg upgrade)"
            apt-get install -y -q curl ca-certificates || die "Could not install curl in Termux"
        fi
    fi
    command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1 || die "curl or wget is needed to download Sculta"
}

download_file() { # download_file URL OUT
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 3 -o "$2" "$1"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O "$2" "$1"
    else
        return 1
    fi
}

# ---------------- container and Ubuntu helpers (for uv) ----------------

has_container() { [ "$RUNTIME" = chroot ] && return 0; [ -x "$ROOTFS/usr/bin/apt-get" ]; }
need_container() {
    [ "$RUNTIME" = chroot ] && return 0
    if ! command -v proot-distro >/dev/null 2>&1 || ! has_container; then
        step_container || die "The '$C' Ubuntu container could not be prepared"
    fi
}

inside() {
    if [ "$RUNTIME" = chroot ]; then
        /usr/bin/env -i HOME=/root TERM=dumb LANG=C.UTF-8 DEBIAN_FRONTEND=noninteractive "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" /bin/bash -c "$1"
        return
    fi
    proot-distro login "$C" --shared-tmp -b "$H:$H" -- /usr/bin/env -i HOME=/root TERM=dumb LANG=C.UTF-8 \
        DEBIAN_FRONTEND=noninteractive "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" /bin/bash -c "$1"
}

IN_UPDATED=""
ubuntu_install() {
    need_container
    local update=""
    [ -z "$IN_UPDATED" ] && update="apt-get update -q && "
    inside "dpkg --configure -a >/dev/null 2>&1; ${update}apt-get install -y -q --no-install-recommends ca-certificates curl $*" || die "Could not install $* in Ubuntu"
    IN_UPDATED=1
}

step_container() {
    if [ "$RUNTIME" = chroot ]; then
        ok "Running in Pico Dev's Ubuntu chroot: $(grep -m1 '^PRETTY_NAME=' /etc/os-release 2>/dev/null | cut -d'"' -f2)"
        return 0
    fi
    command -v proot-distro >/dev/null 2>&1 || {
        dpkg --configure -a >/dev/null 2>&1 || true
        apt-get update -q || die "apt-get update failed in Termux (check the network, or run: pkg upgrade)"
        apt-get install -y -q proot-distro || die "Could not install proot-distro in Termux"
    }
    if has_container; then
        ok "Container '$C' is installed: $(grep -m1 '^PRETTY_NAME=' "$ROOTFS/etc/os-release" 2>/dev/null | cut -d'"' -f2)"
        return 0
    fi
    if [ -d "$P/var/lib/proot-distro/containers/$C" ]; then
        die "A container named '$C' exists but is not an apt-based distribution. Remove it (proot-distro remove $C) first."
    fi
    say "Installing $IMAGE as container '$C' (about 30 MB download)…"
    if [ "$C" = ubuntu ]; then proot-distro install "$IMAGE"; else proot-distro install -n "$C" "$IMAGE"; fi
    has_container || die "proot-distro could not create the container"
    ok "Container '$C' installed"
}

# Termux: uvx / uv wrapper that runs the binary inside Ubuntu's /usr/local/bin. Marked PICO-UV-WRAPPER.
write_uv_wrapper() { # write_uv_wrapper uv|uvx
    local name="$1" target="$BIN/$1"
    cat > "$target" <<EOF
#!$P/bin/bash
# PICO-UV-WRAPPER: Pico Dev wrote this wrapper; it runs $name from Astral's uv in the '$C' Ubuntu container.
P="$P"
H="$H"
export PREFIX="\$P" PATH="\$P/bin:\$PATH" TMPDIR="\${TMPDIR:-\$P/tmp}"
C="\${SCULTA_CONTAINER:-$C}"
[ -d "\$P/var/lib/proot-distro/containers/\$C/rootfs/usr" ] || {
    echo "$name: the '\$C' Ubuntu container is not installed. Set it up in Pico Dev Settings → Device tools → Sculta · 3D Modeling (or run: bash \$P/share/picodev-sculta/sculta-setup.sh uv)" >&2
    exit 1
}
exec "\$P/bin/proot-distro" login "\$C" --shared-tmp -b "\$H:\$H" -- \\
    /usr/bin/env -i HOME=/root TERM=dumb LANG=C.UTF-8 PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \\
    "/usr/local/bin/$name" "\$@"
EOF
    chmod 755 "$target" || die "Cannot write $target"
}

# ---------------- steps ----------------

step_install() {
    ensure_downloader
    mkdir -p "$BIN" || die "Cannot create $BIN"
    local tmp
    tmp=$(mktemp -d "${TMPDIR:-/tmp}/sculta.XXXXXX" 2>/dev/null || mktemp -d) || die "Cannot create a temporary folder"
    say "Installing Sculta and sculta-mcp ($SCULTA_ARCH) into $BIN…"
    say "Downloading $SCULTA_URL"
    if ! download_file "$SCULTA_URL" "$tmp/sculta.tar.gz"; then
        rm -rf "$tmp"
        die "Could not download $SCULTA_URL (check the network)"
    fi
    if ! tar -xzf "$tmp/sculta.tar.gz" -C "$tmp"; then
        rm -rf "$tmp"
        die "Could not extract the Sculta archive"
    fi
    local src="$tmp/sculta" mcp="$tmp/sculta-mcp"
    [ -f "$src" ] || src=$(find "$tmp" -maxdepth 2 -type f -name sculta | head -1)
    [ -f "$mcp" ] || mcp=$(find "$tmp" -maxdepth 2 -type f -name sculta-mcp | head -1)
    if [ ! -f "$src" ] || [ ! -f "$mcp" ]; then
        rm -rf "$tmp"
        die "The Sculta archive does not contain sculta and sculta-mcp"
    fi
    if ! cp -f "$src" "$BIN/sculta" || ! cp -f "$mcp" "$BIN/sculta-mcp" || ! chmod 755 "$BIN/sculta" "$BIN/sculta-mcp"; then
        rm -rf "$tmp"
        die "Cannot write into $BIN"
    fi
    rm -rf "$tmp"
    local out
    if ! out=$("$BIN/sculta" --version 2>&1); then
        die "sculta was installed but does not run: $(head1 "$out")"
    fi
    if ! "$BIN/sculta-mcp" --help >/dev/null 2>&1; then
        die "sculta-mcp was installed but does not run"
    fi
    mkdir -p "$SHARE" 2>/dev/null || true
    printf '%s\n' "$(head1 "$out")" > "$SHARE/sculta.version" 2>/dev/null || true
    ok "Sculta installed: $(head1 "$out")"
    ok "  $BIN/sculta"
    ok "  $BIN/sculta-mcp"
    ok "Agents connect with: sculta-mcp --root <project folder>"
}

step_uv() {
    [ "$RUNTIME" = termux ] && ensure_downloader
    need_container
    say "Installing uv and uvx in Ubuntu ($UV_ARCH)…"
    ubuntu_install python3
    inside "
set -e
tmp=\$(mktemp -d)
trap 'rm -rf \"\$tmp\"' EXIT
curl -fsSL --retry 3 -o \"\$tmp/uv.tar.gz\" '$UV_URL'
tar -xzf \"\$tmp/uv.tar.gz\" -C \"\$tmp\"
d=\"\$tmp/uv-$UV_ARCH-unknown-linux-gnu\"
[ -x \"\$d/uv\" ] && [ -x \"\$d/uvx\" ] || { echo 'The uv archive does not contain uv and uvx' >&2; exit 1; }
install -m 755 \"\$d/uv\" /usr/local/bin/uv
install -m 755 \"\$d/uvx\" /usr/local/bin/uvx
/usr/local/bin/uv --version
/usr/local/bin/uvx --version
" || die "Could not install uv in Ubuntu"
    if [ "$RUNTIME" = chroot ]; then
        ok "uv and uvx installed in /usr/local/bin"
        return 0
    fi
    local n skipped=""
    for n in uv uvx; do
        if [ -e "$BIN/$n" ] || [ -L "$BIN/$n" ]; then
            if ! grep -q -e 'UV-WRAPPER' -e '# picodev-blender-uvx' -e 'PICO-BLENDER-UV-WRAPPER' "$BIN/$n" 2>/dev/null; then
                say "Note: $BIN/$n already exists and was not installed by Pico Dev; leaving it as it is."
                skipped=1
                continue
            fi
        fi
        write_uv_wrapper "$n"
    done
    if [ -n "$skipped" ]; then
        ok "uv and uvx installed in Ubuntu (Termux wrappers left where a file already existed)"
    else
        ok "uv and uvx installed in Ubuntu, with uv and uvx wrappers in $BIN"
    fi
}

step_doctor() {
    local fail=0 out sculta_bin mcp_bin
    say "Checking Sculta and the Sculta MCP server…"
    sculta_bin=$(command -v sculta 2>/dev/null || true)
    mcp_bin=$(command -v sculta-mcp 2>/dev/null || true)
    if [ -n "$sculta_bin" ] && [ -x "$sculta_bin" ] && out=$("$sculta_bin" --version 2>&1); then
        ok "sculta: $(head1 "$out") ($sculta_bin)"
    else
        printf '✗ sculta: %s\n' "${out:-not found in PATH (run: sculta-setup.sh install)}"
        fail=$((fail + 1))
    fi
    if [ -n "$mcp_bin" ] && [ -x "$mcp_bin" ] && "$mcp_bin" --help >/dev/null 2>&1; then
        ok "sculta-mcp: $mcp_bin"
    else
        printf '✗ sculta-mcp: not found in PATH (run: sculta-setup.sh install)\n'
        fail=$((fail + 1))
    fi
    if [ -n "$sculta_bin" ] && [ -x "$sculta_bin" ]; then
        if out=$("$sculta_bin" doctor 2>&1); then
            ok "sculta doctor: $(printf '%s\n' "$out" | tail -n 1)"
        else
            printf '✗ sculta doctor: %s\n' "$(head1 "$out")"
            fail=$((fail + 1))
        fi
    fi
    [ "$fail" = 0 ] || die "$fail check(s) failed"
    ok "Sculta doctor passed"
}

step_status() {
    local sculta_bin="" mcp_bin="" uv_state=no
    sculta_bin=$(command -v sculta 2>/dev/null || true)
    mcp_bin=$(command -v sculta-mcp 2>/dev/null || true)
    echo "sculta=$( [ -n "$sculta_bin" ] && [ -x "$sculta_bin" ] && [ -n "$mcp_bin" ] && [ -x "$mcp_bin" ] && echo yes || echo no)"
    echo "sculta_mcp=$( [ -n "$mcp_bin" ] && [ -x "$mcp_bin" ] && echo yes || echo no)"
    echo "sculta_path=$sculta_bin"
    echo "sculta_mcp_path=$mcp_bin"
    echo "sculta_version=$([ -n "$sculta_bin" ] && "$sculta_bin" --version 2>/dev/null | head -1 | sed 's/^[^0-9]*//' || true)"
    if [ "$RUNTIME" = chroot ]; then
        [ -x /usr/local/bin/uv ] && [ -x /usr/local/bin/uvx ] && uv_state=yes
    else
        [ -x "$ROOTFS/usr/local/bin/uv" ] && [ -x "$ROOTFS/usr/local/bin/uvx" ] && [ -x "$BIN/uv" ] && [ -x "$BIN/uvx" ] && uv_state=yes
    fi
    echo "uv=$uv_state"
}

# Removes old 3D-tool MCP server entries from agent config files (JSON and Codex TOML) when python3 is available.
cleanup_legacy_mcp_configs() { # cleanup_legacy_mcp_configs HOME_DIR
    local home="$1"
    [ -d "$home" ] || return 0
    command -v python3 >/dev/null 2>&1 || return 0
    python3 - "$home" <<'PYCLEAN' >/dev/null 2>&1 || true
import json, os, re, sys
home = sys.argv[1]
def bad(v):
    if not isinstance(v, dict): return False
    c = v.get('command')
    if isinstance(c, list) and any('mcp-for-blender' in str(x) for x in c): return True
    if isinstance(c, str) and 'mcp-for-blender' in c: return True
    a = v.get('args')
    if isinstance(a, list) and any('mcp-for-blender' in str(x) for x in a): return True
    return False
def walk(x):
    changed = False
    if isinstance(x, dict):
        for k in list(x.keys()):
            v = x[k]
            if bad(v) or (isinstance(k, str) and 'mcp-for-blender' in k):
                del x[k]; changed = True
            elif walk(v):
                changed = True
    elif isinstance(x, list):
        keep = [v for v in x if not bad(v)]
        if len(keep) != len(x):
            x[:] = keep; changed = True
        for v in keep:
            if walk(v): changed = True
    return changed
files = [
    '.claude.json', '.picodev_bridge/opencode/mcp_servers.json',
    '.picodev_bridge/opencode/crew.json', '.picodev_bridge/opencode/opencode.json',
    '.config/opencode/opencode.json', '.dsh/config.json',
    '.gemini/config/mcp_config.json', '.gemini/antigravity/mcp_config.json',
    '.gemini/antigravity-cli/mcp_config.json',
]
for rel in files:
    path = os.path.join(home, rel)
    try:
        if not os.path.isfile(path) or os.path.getsize(path) > 4_000_000: continue
        with open(path, encoding='utf-8') as f: data = json.load(f)
        if walk(data):
            with open(path, 'w', encoding='utf-8') as f:
                json.dump(data, f, ensure_ascii=False, indent=2); f.write('\n')
    except Exception:
        pass
path = os.path.join(home, '.codex/config.toml')
try:
    if os.path.isfile(path):
        with open(path, encoding='utf-8') as f: text = f.read()
        if 'mcp-for-blender' in text:
            parts = re.split(r'(?m)^(?=\[)', text)
            kept = []
            for part in parts:
                head = part.lstrip()
                if head.startswith('[mcp_servers.') and 'mcp-for-blender' in part:
                    continue
                kept.append(part)
            new = ''.join(kept).rstrip()
            if new:
                with open(path, 'w', encoding='utf-8') as f: f.write(new + '\n')
except Exception:
    pass
PYCLEAN
}

# Removes what older Pico Dev versions left behind for the previous 3D tool (setup files, uv wrappers and agent MCP
# entries, plus the container's add-on script). Kept best effort: uninstalling Sculta must not leave those behind.
legacy_cleanup() {
    rm -rf "$LEGACY_SHARE" 2>/dev/null || true
    if [ "$RUNTIME" = termux ]; then
        local n
        for n in uv uvx; do
            if [ -f "$BIN/$n" ] && grep -q -e '# picodev-blender-uvx' -e 'PICO-BLENDER-UV-WRAPPER' "$BIN/$n" 2>/dev/null; then rm -f "$BIN/$n"; fi
        done
        rm -rf "$H/.config/picodev-blender" 2>/dev/null || true
        cleanup_legacy_mcp_configs "$H"
        if has_container; then
            inside "rm -rf /root/.config/picodev-blender /root/start_blender_mcp.py /root/.config/blender/*/scripts/addons/blender_mcp.py /root/.config/blender/*/extensions/user_default/blender_mcp.py; true" >/dev/null 2>&1 || true
        fi
    else
        rm -rf /root/.config/picodev-blender "$UH"/.config/picodev-blender 2>/dev/null || true
        cleanup_legacy_mcp_configs /root
        [ "$UH" = /root ] || cleanup_legacy_mcp_configs "$UH"
        rm -f /root/start_blender_mcp.py "$UH"/start_blender_mcp.py 2>/dev/null || true
        rm -f /root/.config/blender/*/scripts/addons/blender_mcp.py "$UH"/.config/blender/*/scripts/addons/blender_mcp.py 2>/dev/null || true
        rm -f /root/.config/blender/*/extensions/user_default/blender_mcp.py "$UH"/.config/blender/*/extensions/user_default/blender_mcp.py 2>/dev/null || true
    fi
}

step_uninstall() {
    say "Removing Sculta and the Sculta MCP server…"
    local removed=0 n
    for n in sculta sculta-mcp; do
        if [ -e "$BIN/$n" ] || [ -L "$BIN/$n" ]; then
            rm -f "$BIN/$n" && ok "Removed $BIN/$n" && removed=1
        fi
    done
    local other
    other=$(command -v sculta-mcp 2>/dev/null || true)
    if [ -n "$other" ] && [ -x "$other" ]; then
        ok "Another sculta-mcp is still in PATH: $other"
    fi
    rm -f "$SHARE/sculta.version" 2>/dev/null || true
    legacy_cleanup
    # The setup files in $SHARE stay (status keeps working and files.json keeps its version).
    if [ "$removed" = 1 ]; then
        ok "Sculta removed. Your files stay."
    else
        ok "Sculta was not installed in $BIN. Your files stay."
    fi
}

usage() {
    cat <<EOF
Pico Dev Sculta setup. Sculta is a lightweight native Rust 3D modeling engine; agents connect with:
sculta-mcp --root <project folder>

Usage: bash sculta-setup.sh STEP [STEP...]

Steps (each can be rerun to repair or update)
  install     download sculta and sculta-mcp for this CPU into $BIN
  uv          uv and uvx (Astral) in Ubuntu for other MCP presets that run uvx; in Termux also wrappers in $BIN

Other
  doctor      check sculta --version, sculta-mcp --help and sculta doctor
  status      what is installed (key=value lines, for Pico Dev)
  uninstall   remove sculta and sculta-mcp (keeps the setup files and your files)
  help        this text
EOF
}

run_step() {
    case "$1" in
        all) step_install ;;
        install | uv | doctor | status | uninstall) "step_$1" ;;
        help | -h | --help) usage ;;
        *) usage; die "Unknown step: $1" ;;
    esac
}

[ $# -gt 0 ] || { usage; exit 0; }
for step in "$@"; do run_step "$step" || exit $?; done
