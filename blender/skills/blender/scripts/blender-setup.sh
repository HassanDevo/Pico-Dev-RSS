#!/data/data/com.termux/files/usr/bin/bash
# Pico Dev · Blender 3D Modeling setup for Termux + proot-distro Ubuntu.
# Pico Dev's Settings → Blender runs these steps; you (or an agent) can run them in the terminal too.
#
#   bash blender-setup.sh help             list the steps
#   bash blender-setup.sh all              install uv, Blender + Xvfb, and the Blender MCP add-on
#   bash blender-setup.sh uv blender addon any steps, in the order given
#
# Source: Pico-Dev-RSS/blender/skills/blender/scripts/ (Pico Dev downloads this folder into $PREFIX/share/picodev-blender/).
set -uo pipefail

say() { printf '==> %s\n' "$*"; }
ok()  { printf '✓ %s\n' "$*"; }
die() { printf '✗ %s\n' "$*" >&2; exit 1; }

# Where Blender runs. In Pico Dev's terminal (Termux): a proot-distro Ubuntu container. In Pico Dev's Ubuntu chroot
# (rooted phones): that Ubuntu itself, no container. There Pico Dev runs this script inside the chroot as root with
# PICODEV_RUNTIME=chroot and PICODEV_USER=<the chroot's user>.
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
    *) die "Unknown PICODEV_RUNTIME '$RUNTIME': use chroot (Pico Dev's Ubuntu chroot) or termux (proot-distro container)" ;;
esac
[ "$RUNTIME" = chroot ] && [ "$HOST" = termux ] && die "PICODEV_RUNTIME=chroot, but this is Termux (Pico Dev's own environment), not the Ubuntu chroot. Run it inside the chroot, or without PICODEV_RUNTIME here to use the proot container."
[ "$RUNTIME" = termux ] && [ "$HOST" = chroot ] && die "PICODEV_RUNTIME=termux, but this is the Ubuntu chroot. Run it here as: sudo env PICODEV_RUNTIME=chroot bash $0 ${*:-help}"

C="${BLENDER_CONTAINER:-ubuntu}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PORT="${BLENDER_PORT:-9876}"
HOST_BIND="${BLENDER_HOST:-localhost}"

if [ "$RUNTIME" = chroot ]; then
    [ "$(id -u)" = 0 ] || die "In the Ubuntu chroot this script runs as root: sudo env PICODEV_RUNTIME=chroot bash $0 ${*:-help}"
    U="${PICODEV_USER:-${PICO_DEV_USER:-${SUDO_USER:-}}}"
    UH=""
    [ -n "$U" ] && UH=$(getent passwd "$U" | cut -d: -f6)
    [ -n "$UH" ] || { U=""; UH=/root; }
    export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin DEBIAN_FRONTEND=noninteractive
    ROOTFS=""
    SHARE=/opt/picodev/share/picodev-blender
    BIN=/usr/local/bin
    CONF="$UH/.config/picodev-blender"
else
    P=/data/data/com.termux/files/usr
    H=/data/data/com.termux/files/home
    export PREFIX="$P" PATH="$P/bin:$PATH" TMPDIR="${TMPDIR:-$P/tmp}" DEBIAN_FRONTEND=noninteractive
    ROOTFS="$P/var/lib/proot-distro/containers/$C/rootfs"
    SHARE="$P/share/picodev-blender"
    BIN="$P/bin"
    CONF="$H/.config/picodev-blender"
fi

SERVER_PID_FILE="$SHARE/server.pid"
SERVER_LOG_FILE="$SHARE/server.log"
START_SCRIPT_NAME="start_blender_mcp.py"
KEEP="-o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold"

has_container() { [ -x "$ROOTFS/usr/bin/apt-get" ]; }
need_container() { has_container || die "The '$C' Ubuntu container is not installed yet. Install it in Pico Dev Settings → Terminal / Ubuntu, then run this again."; }

# Runs a bash script inside the container (in the chroot: right here, as root), with a clean environment.
inside() {
    if [ "$RUNTIME" = chroot ]; then
        /usr/bin/env -i HOME=/root TERM=dumb LANG=C.UTF-8 DEBIAN_FRONTEND=noninteractive PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin /bin/bash -c "$1"
        return
    fi
    proot-distro login "$C" --shared-tmp -b "$H:/data/user/0/com.termux/files/home" -- /usr/bin/env -i HOME=/root TERM=dumb LANG=C.UTF-8 \
        DEBIAN_FRONTEND=noninteractive PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin /bin/bash -c "$1"
}

# In the chroot: runs a command as the chroot's user (their HOME). In Termux: as is.
as_user() {
    if [ "$RUNTIME" = chroot ] && [ -n "$U" ]; then
        runuser -u "$U" -- /usr/bin/env HOME="$UH" LANG=C.UTF-8 "PATH=$PATH" "$@"
    else
        "$@"
    fi
}

IN_UPDATED=""
ubuntu_install() {
    need_container
    local update=""
    [ -z "$IN_UPDATED" ] && update="apt-get update -q && "
    inside "dpkg --configure -a >/dev/null 2>&1; ${update}apt-get install -y -q --no-install-recommends $KEEP $*" || die "Could not install $* in Ubuntu"
    IN_UPDATED=1
}

uv_arch() {
    case "$(uname -m)" in
        x86_64|amd64) echo "x86_64-unknown-linux-gnu" ;;
        aarch64|arm64) echo "aarch64-unknown-linux-gnu" ;;
        *) die "Unsupported CPU architecture: $(uname -m)" ;;
    esac
}

write_termux_uv_wrapper() {
    local name="$1" target="$2" marker="# picodev-blender-uvx"
    local dst="$BIN/$name"
    if [ -e "$dst" ] && ! grep -q "$marker" "$dst" 2>/dev/null; then
        say "Keeping existing $dst (not a Pico Dev Blender wrapper)"
        return 0
    fi
    cat > "$dst" <<WRAP
#!/data/data/com.termux/files/usr/bin/bash
$marker
exec proot-distro login "$C" --shared-tmp -b "$H:/data/user/0/com.termux/files/home" -- /usr/bin/env -i HOME=/root TERM=dumb LANG=C.UTF-8 PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin $target "\$@"
WRAP
    chmod 755 "$dst"
}

step_uv() {
    say "Installing uv / uvx in Ubuntu…"
    need_container
    local arch url tmp
    arch=$(uv_arch)
    url="https://github.com/astral-sh/uv/releases/latest/download/uv-${arch}.tar.gz"
    ubuntu_install ca-certificates curl python3 tar
    tmp="/tmp/picodev-uv-$$"
    inside "set -e
mkdir -p '$tmp'
curl -fL --retry 3 -o '$tmp/uv.tar.gz' '$url'
tar -xzf '$tmp/uv.tar.gz' -C '$tmp'
uvbin=\$(find '$tmp' -type f -name uv | head -1)
uvxbin=\$(find '$tmp' -type f -name uvx | head -1)
[ -n \"\$uvbin\" ] || { echo 'uv binary not found in archive' >&2; exit 1; }
install -m 755 \"\$uvbin\" /usr/local/bin/uv
if [ -n \"\$uvxbin\" ]; then install -m 755 \"\$uvxbin\" /usr/local/bin/uvx; else ln -sf /usr/local/bin/uv /usr/local/bin/uvx; fi
rm -rf '$tmp'
/usr/local/bin/uv --version
/usr/local/bin/uvx --version || true
" || die "Could not install uv / uvx"
    if [ "$RUNTIME" = termux ]; then
        mkdir -p "$BIN"
        write_termux_uv_wrapper uv /usr/local/bin/uv
        write_termux_uv_wrapper uvx /usr/local/bin/uvx
        ok "uvx wrapper installed in $BIN (runs uvx inside the '$C' container)"
    fi
    ok "uv / uvx installed"
}

step_blender() {
    say "Installing Blender and Xvfb in Ubuntu…"
    need_container
    ubuntu_install blender xvfb xauth libgl1-mesa-dri libegl1 libglib2.0-0
    inside "blender --version | head -1" || die "Blender was installed but does not run"
    inside "command -v xvfb-run >/dev/null" || die "xvfb-run is missing"
    ok "Blender and Xvfb installed"
}

blender_version_major_minor() {
    local ver=""
    if [ "$RUNTIME" = chroot ]; then
        ver=$(blender --version 2>/dev/null | head -1 | awk '{print $2}')
    else
        ver=$(inside "blender --version 2>/dev/null | head -1 | awk '{print \$2}'" 2>/dev/null | tail -1)
    fi
    echo "$ver" | sed -n 's/^\([0-9]\+\.[0-9]\+\).*/\1/p'
}

addon_target_dir() {
    local home="$1" ver="$2"
    echo "$home/.config/blender/$ver/scripts/addons"
}

step_addon() {
    say "Installing the mcp-for-blender add-on…"
    need_container
    local ver
    ver=$(blender_version_major_minor)
    [ -n "$ver" ] || die "Could not detect the Blender version. Install the 'blender' step first."
    say "Blender version: $ver"

    if [ "$RUNTIME" = chroot ]; then
        local dir
        dir=$(addon_target_dir "$UH" "$ver")
        mkdir -p "$dir"
        chown -R "$U:$(id -gn "$U" 2>/dev/null || echo "$U")" "$UH/.config/blender" 2>/dev/null || true
        say "Installing add-on into $dir"
        as_user env BLENDERMCP_ADDONS_DIR="$dir" BLENDER_USER_ADDONS="$dir" /usr/local/bin/uvx mcp-for-blender install-addon --addons-dir "$dir" \
            || die "uvx mcp-for-blender install-addon failed"
        [ -f "$dir/blender_mcp.py" ] || die "The add-on file was not created at $dir/blender_mcp.py"
        chown "$U:$(id -gn "$U" 2>/dev/null || echo "$U")" "$dir/blender_mcp.py" 2>/dev/null || true
        ok "Blender MCP add-on installed for user $U ($dir/blender_mcp.py)"
    else
        inside "set -e
VER='$ver'
DIR=\"\$HOME/.config/blender/\$VER/scripts/addons\"
mkdir -p \"\$DIR\"
BLENDERMCP_ADDONS_DIR=\"\$DIR\" BLENDER_USER_ADDONS=\"\$DIR\" /usr/local/bin/uvx mcp-for-blender install-addon --addons-dir \"\$DIR\"
[ -f \"\$DIR/blender_mcp.py\" ] || { echo 'The add-on file was not created' >&2; exit 1; }
echo \"addon=\$DIR/blender_mcp.py\"
" || die "Could not install the mcp-for-blender add-on"
        ok "Blender MCP add-on installed"
    fi
}

write_start_script() {
    mkdir -p "$SHARE"
    if [ "$RUNTIME" = chroot ]; then
        local dst="$UH/$START_SCRIPT_NAME"
        cat > "$dst" <<'PY'
import os, sys, traceback

def log(msg):
    print(msg, flush=True)

try:
    import bpy, addon_utils
except Exception as e:
    print("ERROR: Blender Python modules not available:", e, flush=True)
    sys.exit(2)

log("Enabling blender_mcp add-on...")
try:
    addon_utils.enable("blender_mcp", default_set=True, persistent=True)
except Exception:
    traceback.print_exc()

def start_server():
    try:
        try:
            addon_utils.enable("blender_mcp", default_set=True, persistent=True)
        except Exception:
            pass
        log("Starting MCP for Blender server...")
        result = bpy.ops.blendermcp.start_server()
        log(f"blendermcp.start_server result: {result}")
    except Exception:
        traceback.print_exc()
    return None

try:
    bpy.app.timers.register(start_server, first_interval=1.5)
    log("Scheduled MCP server start.")
except Exception:
    traceback.print_exc()
    start_server()
PY
        chmod 644 "$dst"
        chown "$U:$(id -gn "$U" 2>/dev/null || echo "$U")" "$dst" 2>/dev/null || true
        echo "$dst"
    else
        need_container
        local dst="$ROOTFS/root/$START_SCRIPT_NAME"
        cat > "$dst" <<'PY'
import os, sys, traceback

def log(msg):
    print(msg, flush=True)

try:
    import bpy, addon_utils
except Exception as e:
    print("ERROR: Blender Python modules not available:", e, flush=True)
    sys.exit(2)

log("Enabling blender_mcp add-on...")
try:
    addon_utils.enable("blender_mcp", default_set=True, persistent=True)
except Exception:
    traceback.print_exc()

def start_server():
    try:
        try:
            addon_utils.enable("blender_mcp", default_set=True, persistent=True)
        except Exception:
            pass
        log("Starting MCP for Blender server...")
        result = bpy.ops.blendermcp.start_server()
        log(f"blendermcp.start_server result: {result}")
    except Exception:
        traceback.print_exc()
    return None

try:
    bpy.app.timers.register(start_server, first_interval=1.5)
    log("Scheduled MCP server start.")
except Exception:
    traceback.print_exc()
    start_server()
PY
        chmod 644 "$dst"
        echo "/root/$START_SCRIPT_NAME"
    fi
}

is_server_pid() {
    local pid="$1"
    [ -n "$pid" ] || return 1
    [ -d "/proc/$pid" ] || return 1
    local cmd
    cmd=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)
    [ -n "$cmd" ] || return 1
    printf '%s' "$cmd" | grep -Eq 'blender|xvfb-run|start_blender_mcp|proot-distro|runuser'
}

step_start() {
    need_container
    mkdir -p "$SHARE"
    local existing=""
    [ -f "$SERVER_PID_FILE" ] && existing=$(cat "$SERVER_PID_FILE" 2>/dev/null | tr -dc '0-9')
    if [ -n "$existing" ] && is_server_pid "$existing"; then
        ok "Blender MCP server is already running (PID $existing)"
        echo "server=yes"
        echo "server_pid=$existing"
        return 0
    fi
    rm -f "$SERVER_PID_FILE"

    local ver
    ver=$(blender_version_major_minor)
    [ -n "$ver" ] || die "Blender is not installed. Run the 'blender' step first."
    # ensure addon exists (best effort check)
    if [ "$RUNTIME" = chroot ]; then
        addon_file_for_home "$UH" "$ver" >/dev/null 2>&1 || die "The Blender MCP add-on is not installed. Run the 'addon' step first."
    else
        addon_file_for_home "$ROOTFS/root" "$ver" >/dev/null 2>&1 || die "The Blender MCP add-on is not installed. Run the 'addon' step first."
    fi

    local script_path
    script_path=$(write_start_script)
    say "Starting Blender with the MCP add-on (log: $SERVER_LOG_FILE)…"

    if [ "$RUNTIME" = chroot ]; then
        : > "$SERVER_LOG_FILE"
        chown "$U:$(id -gn "$U" 2>/dev/null || echo "$U")" "$SERVER_LOG_FILE" 2>/dev/null || true
        # Run as the chroot user so Blender config/addons belong to them.
        setsid runuser -u "$U" -- /usr/bin/env HOME="$UH" TERM=dumb LANG=C.UTF-8 \
            PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
            BLENDER_HOST="$HOST_BIND" BLENDER_PORT="$PORT" BLENDERMCP_NO_UPDATE_CHECK=1 \
            xvfb-run -a blender --python "$script_path" </dev/null >> "$SERVER_LOG_FILE" 2>&1 &
        echo $! > "$SERVER_PID_FILE"
    else
        : > "$SERVER_LOG_FILE"
        setsid proot-distro login "$C" --shared-tmp -b "$H:/data/user/0/com.termux/files/home" -- /usr/bin/env -i HOME=/root TERM=dumb LANG=C.UTF-8 \
            PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
            BLENDER_HOST="$HOST_BIND" BLENDER_PORT="$PORT" BLENDERMCP_NO_UPDATE_CHECK=1 \
            /bin/bash -c "exec xvfb-run -a blender --python /root/$START_SCRIPT_NAME" </dev/null >> "$SERVER_LOG_FILE" 2>&1 &
        echo $! > "$SERVER_PID_FILE"
    fi

    sleep 1
    local pid
    pid=$(cat "$SERVER_PID_FILE" 2>/dev/null | tr -dc '0-9')
    if [ -n "$pid" ] && is_server_pid "$pid"; then
        ok "Blender MCP server started (PID $pid, port $PORT). Log: $SERVER_LOG_FILE"
    else
        die "Blender process exited immediately. Check the log: $SERVER_LOG_FILE"
    fi
}

step_stop() {
    mkdir -p "$SHARE"
    local pid=""
    [ -f "$SERVER_PID_FILE" ] && pid=$(cat "$SERVER_PID_FILE" 2>/dev/null | tr -dc '0-9')
    if [ -z "$pid" ]; then
        ok "Blender MCP server is not running (no PID file)"
        rm -f "$SERVER_PID_FILE"
        return 0
    fi
    if ! is_server_pid "$pid"; then
        ok "Blender MCP server is not running (stale PID $pid)"
        rm -f "$SERVER_PID_FILE"
        return 0
    fi
    say "Stopping Blender MCP server (PID $pid)…"
    kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null || true
    for _i in 1 2 3 4 5 6; do
        if ! kill -0 "$pid" 2>/dev/null; then break; fi
        sleep 0.5
    done
    if kill -0 "$pid" 2>/dev/null; then
        kill -KILL -- "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null || true
        sleep 0.2
    fi
    rm -f "$SERVER_PID_FILE"
    ok "Blender MCP server stopped"
}

installed() { [ -e "$1" ] && echo yes || echo no; }

status_uv() {
    if [ "$RUNTIME" = chroot ]; then
        [ -x /usr/local/bin/uvx ] && [ -x /usr/local/bin/uv ] && echo yes || echo no
    else
        local ok=yes
        [ -x "$BIN/uvx" ] || ok=no
        [ -x "$BIN/uv" ] || ok=no
        [ -x "$ROOTFS/usr/local/bin/uvx" ] || ok=no
        [ -x "$ROOTFS/usr/local/bin/uv" ] || ok=no
        echo "$ok"
    fi
}

status_blender() {
    if [ "$RUNTIME" = chroot ]; then
        [ -x /usr/bin/blender ] && [ -x /usr/bin/xvfb-run ] && echo yes || echo no
    else
        [ -x "$ROOTFS/usr/bin/blender" ] && [ -x "$ROOTFS/usr/bin/xvfb-run" ] && echo yes || echo no
    fi
}

addon_file_for_home() {
    local home="$1" ver="$2"
    local base="$home/.config/blender/$ver"
    if [ -f "$base/scripts/addons/blender_mcp.py" ]; then echo "$base/scripts/addons/blender_mcp.py"; return 0; fi
    if [ -f "$base/extensions/user_default/blender_mcp.py" ]; then echo "$base/extensions/user_default/blender_mcp.py"; return 0; fi
    return 1
}

status_addon() {
    local ver="$1"
    [ -n "$ver" ] || { echo no; return; }
    if [ "$RUNTIME" = chroot ]; then
        addon_file_for_home "$UH" "$ver" >/dev/null 2>&1 && echo yes || echo no
    else
        addon_file_for_home "$ROOTFS/root" "$ver" >/dev/null 2>&1 && echo yes || echo no
    fi
}

server_status() {
    local pid=""
    [ -f "$SERVER_PID_FILE" ] && pid=$(cat "$SERVER_PID_FILE" 2>/dev/null | tr -dc '0-9')
    if [ -n "$pid" ] && is_server_pid "$pid"; then
        echo "server=yes"
        echo "server_pid=$pid"
    else
        echo "server=no"
        echo "server_pid="
    fi
}

step_status() {
    local ver="" os=""
    ver=$(blender_version_major_minor 2>/dev/null || true)
    if [ "$RUNTIME" = chroot ]; then
        os=$(grep -m1 '^PRETTY_NAME=' /etc/os-release 2>/dev/null | cut -d'"' -f2)
    else
        os=$(grep -m1 '^PRETTY_NAME=' "$ROOTFS/etc/os-release" 2>/dev/null | cut -d'"' -f2)
    fi
    echo "uv=$(status_uv)"
    echo "blender=$(status_blender)"
    echo "addon=$(status_addon "$ver")"
    echo "os=$os"
    echo "blender_version=$ver"
    server_status
}

step_doctor() {
    local fail=0
    say "Checking Blender setup ($RUNTIME)…"

    if [ "$(status_uv)" = "yes" ]; then
        ok "uv / uvx present"
        if [ "$RUNTIME" = chroot ]; then
            /usr/local/bin/uvx --version >/dev/null 2>&1 && ok "uvx runs" || { printf '✗ %s\n' "uvx does not run" >&2; fail=1; }
        else
            [ -x "$BIN/uvx" ] && ok "Termux uvx wrapper present" || { printf '✗ %s\n' "Termux uvx wrapper missing" >&2; fail=1; }
            inside "/usr/local/bin/uvx --version >/dev/null 2>&1" && ok "uvx runs inside container" || { printf '✗ %s\n' "uvx does not run inside container" >&2; fail=1; }
        fi
    else
        printf '✗ %s\n' "uv / uvx missing (run: bash blender-setup.sh uv)" >&2; fail=1
    fi

    if [ "$(status_blender)" = "yes" ]; then
        ok "Blender and Xvfb present"
        if [ "$RUNTIME" = chroot ]; then
            blender --version 2>/dev/null | head -1 || { printf '✗ %s\n' "blender does not run" >&2; fail=1; }
            command -v xvfb-run >/dev/null 2>&1 && ok "xvfb-run present" || { printf '✗ %s\n' "xvfb-run missing" >&2; fail=1; }
        else
            inside "blender --version 2>/dev/null | head -1" || { printf '✗ %s\n' "blender does not run inside container" >&2; fail=1; }
            inside "command -v xvfb-run >/dev/null 2>&1" && ok "xvfb-run present" || { printf '✗ %s\n' "xvfb-run missing" >&2; fail=1; }
        fi
    else
        printf '✗ %s\n' "Blender / Xvfb missing (run: bash blender-setup.sh blender)" >&2; fail=1
    fi

    local ver
    ver=$(blender_version_major_minor 2>/dev/null || true)
    if [ -n "$ver" ] && [ "$(status_addon "$ver")" = "yes" ]; then
        ok "Blender MCP add-on installed (Blender $ver)"
    else
        printf '✗ %s\n' "Blender MCP add-on missing (run: bash blender-setup.sh addon)" >&2; fail=1
    fi

    local pid=""
    [ -f "$SERVER_PID_FILE" ] && pid=$(cat "$SERVER_PID_FILE" 2>/dev/null | tr -dc '0-9')
    if [ -n "$pid" ] && is_server_pid "$pid"; then
        ok "Background server process running (PID $pid)"
    else
        say "Background server is not running (start with: bash blender-setup.sh start)"
    fi

    if [ "$fail" -eq 0 ]; then
        ok "Blender setup looks good"
        return 0
    fi
    die "Blender setup has issues (see ✗ lines above)"
}

step_uninstall() {
    say "Removing Blender MCP setup (container/chroot is kept)…"
    # stop server first
    step_stop >/dev/null 2>&1 || true

    if [ "$RUNTIME" = chroot ]; then
        local ver
        ver=$(blender_version_major_minor 2>/dev/null || true)
        if [ -n "$ver" ] && [ -n "$UH" ]; then
            rm -f "$(addon_target_dir "$UH" "$ver")/blender_mcp.py" 2>/dev/null || true
            rm -f "$UH/$START_SCRIPT_NAME" 2>/dev/null || true
        fi
        apt-get remove -y blender blender-data xvfb 2>/dev/null || true
        apt-get autoremove -y 2>/dev/null || true
        rm -f /usr/local/bin/uv /usr/local/bin/uvx 2>/dev/null || true
    else
        if has_container; then
            inside "set -e
VER=\$(blender --version 2>/dev/null | head -1 | awk '{print \$2}' | sed -n 's/^\([0-9]\+\.[0-9]\+\).*/\1/p')
if [ -n \"\$VER\" ]; then rm -f \"\$HOME/.config/blender/\$VER/scripts/addons/blender_mcp.py\"; fi
rm -f /root/$START_SCRIPT_NAME
apt-get remove -y blender blender-data xvfb >/dev/null 2>&1 || true
apt-get autoremove -y >/dev/null 2>&1 || true
rm -f /usr/local/bin/uv /usr/local/bin/uvx
" || true
        fi
        # remove termux wrappers only if they are ours
        for n in uv uvx; do
            if [ -f "$BIN/$n" ] && grep -q '# picodev-blender-uvx' "$BIN/$n" 2>/dev/null; then
                rm -f "$BIN/$n"
            fi
        done
    fi

    rm -f "$SERVER_PID_FILE" "$SERVER_LOG_FILE"
    ok "Blender MCP tools removed. The Ubuntu container/chroot and your other files were kept."
}

usage() {
    cat <<EOF
Blender 3D Modeling setup (Pico Dev)

Usage:
  bash blender-setup.sh <step> [step...]

Steps:
  uv        Install uv / uvx in Ubuntu (and a Termux wrapper when using proot)
  blender   Install Blender 4.0 and Xvfb in Ubuntu
  addon     Install the mcp-for-blender add-on into Blender (needs uv + blender)
  all       Install everything (uv + blender + addon)
  doctor    Check that uvx, blender, xvfb and the add-on are ready
  status    Print machine-readable status (used by Pico Dev)
  start     Start the background Blender MCP server (port $PORT)
  stop      Stop the background Blender MCP server
  uninstall Remove Blender tools/add-on (keeps the container/chroot)

Environment:
  PICODEV_RUNTIME=chroot|termux   Force runtime (auto-detected by default)
  PICODEV_USER=<name>             Chroot user (default: SUDO_USER)
  BLENDER_CONTAINER=<name>        proot-distro container (default: ubuntu)
  BLENDER_HOST=<host>             MCP host (default: localhost)
  BLENDER_PORT=<port>             MCP port (default: 9876)
EOF
}

run_step() {
    case "$1" in
        uv) step_uv ;;
        blender) step_blender ;;
        addon) step_addon ;;
        all) step_uv; step_blender; step_addon ;;
        doctor) step_doctor ;;
        status) step_status ;;
        start) step_start ;;
        stop) step_stop ;;
        uninstall) step_uninstall ;;
        help|-h|--help) usage ;;
        *) printf '✗ %s\n' "Unknown step: $1" >&2; usage; return 2 ;;
    esac
}

if [ $# -lt 1 ]; then
    usage
    exit 0
fi

for step in "$@"; do
    run_step "$step" || exit $?
done
