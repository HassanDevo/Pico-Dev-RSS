#!/usr/bin/env bash
# Pico Dev · Agent Toolkit installer.
# Installs lightweight Rust CLI tools for coding agents into Ubuntu/Termux.
#
#   bash install_agent_toolkit.sh --part rg
#   bash install_agent_toolkit.sh --all
#   bash install_agent_toolkit.sh --check
#   bash install_agent_toolkit.sh --uninstall
#   bash install_agent_toolkit.sh --part rg --part sg
#
# Parts: rg, sg, code2prompt, tree-sitter, span, llm-wiki, vision-analyze
set -uo pipefail

say() { printf '==> %s\n' "$*"; }
ok()  { printf '✓ %s\n' "$*"; }
warn(){ printf '! %s\n' "$*" >&2; }
die() { printf '✗ %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

BIN_DIR="${BIN_DIR:-}"
PARTS=()
DO_ALL=0
DO_UNINSTALL=0
DO_CHECK=0

usage() {
  cat <<EOF
Agent Toolkit installer (Pico Dev)

Usage:
  bash install_agent_toolkit.sh --part <name>   Install/update one part
  bash install_agent_toolkit.sh --all           Install/update all parts
  bash install_agent_toolkit.sh --check         Print version checks
  bash install_agent_toolkit.sh --uninstall     Remove installed tools
  bash install_agent_toolkit.sh --bin DIR ...   Install into DIR

Parts:
  rg            ripgrep (rg)          ~3 MB
  sg            ast-grep (sg)          ~5 MB
  code2prompt   code2prompt            ~3 MB
  tree-sitter   tree-sitter            ~4 MB
  span          span (line-range tool) ~tiny
  llm-wiki      llm-wiki-cli           ~3 MB
  vision-analyze OpenCode vision plugin ~15 KB
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --part) [ $# -ge 2 ] || die "--part needs a name"; PARTS+=("$2"); shift 2 ;;
    --part=*) PARTS+=("${1#--part=}"); shift ;;
    --all) DO_ALL=1; shift ;;
    --uninstall) DO_UNINSTALL=1; shift ;;
    --check) DO_CHECK=1; shift ;;
    --bin) [ $# -ge 2 ] || die "--bin needs a folder"; BIN_DIR="$2"; shift 2 ;;
    --bin=*) BIN_DIR="${1#--bin=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown option: $1 (use --help)" ;;
  esac
done

if [ -z "$BIN_DIR" ]; then
  if [ -n "${PREFIX:-}" ] && [ -d "$PREFIX/bin" ] && [ ! -f /etc/os-release -o "${PICODEV_RUNTIME:-}" = "termux" ]; then
    BIN_DIR="$PREFIX/bin"
  elif [ "$(id -u)" = 0 ] && [ -d /usr/local/bin ]; then
    BIN_DIR=/usr/local/bin
  elif [ -n "${PREFIX:-}" ] && [ -d "$PREFIX/bin" ]; then
    BIN_DIR="$PREFIX/bin"
  elif [ -d /usr/local/bin ] && [ -w /usr/local/bin ]; then
    BIN_DIR=/usr/local/bin
  else
    BIN_DIR="${HOME:-/root}/.local/bin"
  fi
fi
mkdir -p "$BIN_DIR" || die "Cannot create $BIN_DIR"
export PATH="$BIN_DIR:$PATH"

ARCH_RAW="$(uname -m)"
case "$ARCH_RAW" in
  aarch64|arm64) ARCH=aarch64; ARCH_SHORT=arm64 ;;
  x86_64|amd64)  ARCH=x86_64;  ARCH_SHORT=x64 ;;
  *) die "Unsupported CPU: $ARCH_RAW (need aarch64 or x86_64)" ;;
esac

OS_RAW="$(uname -s)"
[ "$OS_RAW" = "Linux" ] || die "This installer supports Linux only (got $OS_RAW)"

TMPROOT="${TMPDIR:-${PREFIX:-/tmp}/tmp}"
mkdir -p "$TMPROOT" 2>/dev/null || TMPROOT=/tmp
TMP=""
cleanup() { [ -n "$TMP" ] && rm -rf "$TMP" || true; }
trap cleanup EXIT

new_tmp() {
  rm -rf "$TMP" 2>/dev/null || true
  TMP="$(mktemp -d "$TMPROOT/agent-toolkit.XXXXXX" 2>/dev/null || mktemp -d)" || die "Cannot create temp dir"
}

download() { # url out
  local url="$1" out="$2"
  if have curl; then
    curl -fL --retry 3 --retry-delay 1 --connect-timeout 20 -o "$out" "$url"
  elif have wget; then
    wget -q -O "$out" "$url"
  else
    die "curl or wget is required"
  fi
}

install_bin() { # src name
  local src="$1" name="$2"
  [ -f "$src" ] || die "Missing binary: $src"
  chmod +x "$src" || true
  cp -f "$src" "$BIN_DIR/$name" || die "Cannot write $BIN_DIR/$name"
  chmod 755 "$BIN_DIR/$name" || true
}

version_of() { # command
  local cmd="$1"
  if ! have "$cmd"; then echo "$cmd=missing"; return 0; fi
  local out=""
  case "$cmd" in
    rg) out="$("$cmd" --version 2>&1 | head -n 1 || true)" ;;
    sg|ast-grep) out="$("$cmd" --version 2>&1 | head -n 1 || true)" ;;
    code2prompt) out="$("$cmd" --version 2>&1 | head -n 1 || true)" ;;
    tree-sitter) out="$("$cmd" --version 2>&1 | head -n 1 || true)" ;;
    span) out="$("$cmd" --version 2>&1 | head -n 1 || true)" ;;
    llm-wiki|llm-wiki-cli) out="$("$cmd" --version 2>&1 | head -n 1 || true)" ;;
    *) out="$("$cmd" --version 2>&1 | head -n 1 || true)" ;;
  esac
  out="$(printf '%s' "$out" | tr -d '\r')"
  [ -n "$out" ] || out="installed (no version output)"
  echo "$out"
}

check_one() { # label command
  local label="$1" cmd="$2"
  if have "$cmd"; then
    local v; v="$(version_of "$cmd")"
    ok "$label: $v"
  else
    printf '✗ %s: not found\n' "$label"
    return 1
  fi
}

do_check() {
  local fail=0
  check_one "ripgrep (rg)" rg || fail=1
  if have sg; then check_one "ast-grep (sg)" sg || fail=1
  elif have ast-grep; then check_one "ast-grep" ast-grep || fail=1
  else printf '✗ %s: not found\n' "ast-grep (sg)"; fail=1; fi
  check_one "code2prompt" code2prompt || fail=1
  check_one "tree-sitter" tree-sitter || fail=1
  check_one "span" span || fail=1
  if have llm-wiki-cli; then check_one "llm-wiki-cli" llm-wiki-cli || fail=1
  elif have llm-wiki; then check_one "llm-wiki" llm-wiki || fail=1
  else printf '✗ %s: not found\n' "llm-wiki-cli"; fail=1; fi
  if [ -s "${HOME}/.config/opencode/plugins/vision.ts" ]; then
    ok "vision-analyze: installed (free_first)"
  else
    printf '✗ %s: not found\n' "vision-analyze"; fail=1
  fi
  if [ "$fail" = 0 ]; then
    ok "Agent Toolkit check passed"
  else
    die "Some Agent Toolkit tools are missing"
  fi
}

do_uninstall() {
  local names=(rg sg ast-grep code2prompt tree-sitter span llm-wiki-cli llm-wiki)
  local n removed=0
  for n in "${names[@]}"; do
    if [ -e "$BIN_DIR/$n" ]; then
      rm -f "$BIN_DIR/$n" && ok "Removed $BIN_DIR/$n" && removed=1
    fi
  done
  # remove vision-analyze plugin file
  if [ -e "${HOME}/.config/opencode/plugins/vision.ts" ]; then
    rm -f "${HOME}/.config/opencode/plugins/vision.ts" && ok "Removed ${HOME}/.config/opencode/plugins/vision.ts" && removed=1
  fi
  rm -f "${HOME}/.config/opencode/vision.json" 2>/dev/null || true
  # remove old standalone span helper if we installed it
  if [ "$removed" = 0 ]; then
    ok "No Agent Toolkit binaries found in $BIN_DIR"
  else
    ok "Agent Toolkit binaries removed from $BIN_DIR"
  fi
}

# ---------- installers ----------

install_rg() {
  new_tmp
  local tag url asset
  # Prefer musl for portability on Android/Ubuntu minimal.
  asset="ripgrep-16.0.0-${ARCH}-unknown-linux-musl.tar.gz"
  url="https://github.com/BurntSushi/ripgrep/releases/latest/download/${asset}"
  say "Installing ripgrep (rg) for ${ARCH}..."
  download "$url" "$TMP/rg.tar.gz" || die "Could not download ripgrep: $url"
  tar -xzf "$TMP/rg.tar.gz" -C "$TMP" || die "Could not extract ripgrep archive"
  local bin
  bin="$(find "$TMP" -type f -name rg | head -n 1)"
  [ -n "$bin" ] || die "ripgrep archive did not contain rg"
  install_bin "$bin" rg
  ok "ripgrep installed: $(version_of rg)"
}

install_sg() {
  new_tmp
  local url
  case "$ARCH" in
    aarch64) url="https://github.com/ast-grep/ast-grep/releases/latest/download/app-aarch64-unknown-linux-musl.zip" ;;
    x86_64)  url="https://github.com/ast-grep/ast-grep/releases/latest/download/app-x86_64-unknown-linux-musl.zip" ;;
  esac
  say "Installing ast-grep (sg) for ${ARCH}..."
  download "$url" "$TMP/sg.zip" || die "Could not download ast-grep: $url"
  if have unzip; then
    unzip -q -o "$TMP/sg.zip" -d "$TMP/ex" || die "Could not extract ast-grep zip"
  elif have bsdtar; then
    mkdir -p "$TMP/ex" && bsdtar -xf "$TMP/sg.zip" -C "$TMP/ex" || die "Could not extract ast-grep zip"
  elif have python3; then
    python3 - "$TMP/sg.zip" "$TMP/ex" <<'PY'
import sys,zipfile,os
z=zipfile.ZipFile(sys.argv[1]); os.makedirs(sys.argv[2],exist_ok=True); z.extractall(sys.argv[2])
PY
  else
    die "Need unzip/bsdtar/python3 to extract ast-grep"
  fi
  local sg ast
  sg="$(find "$TMP/ex" -type f -name sg | head -n 1)"
  ast="$(find "$TMP/ex" -type f -name ast-grep | head -n 1)"
  [ -n "$sg" ] || die "ast-grep archive did not contain sg"
  install_bin "$sg" sg
  if [ -n "$ast" ]; then install_bin "$ast" ast-grep; fi
  ok "ast-grep installed: $(version_of sg)"
}

install_code2prompt() {
  new_tmp
  local url=""
  case "$ARCH" in
    x86_64) url="https://github.com/mufeedvh/code2prompt/releases/latest/download/code2prompt-x86_64-unknown-linux-musl.tar.gz" ;;
    aarch64)
      # Official release naming has varied; try common names, then fall back to gnu.
      for candidate in \
        "https://github.com/mufeedvh/code2prompt/releases/latest/download/code2prompt-aarch64-unknown-linux-musl.tar.gz" \
        "https://github.com/mufeedvh/code2prompt/releases/latest/download/code2prompt-aarch64-unknown-linux-gnu.tar.gz" \
        "https://github.com/mufeedvh/code2prompt/releases/latest/download/code2prompt-linux-aarch64.tar.gz" \
        "https://github.com/mufeedvh/code2prompt/releases/latest/download/code2prompt-linux-arm64.tar.gz"; do
        if curl -fsI -L "$candidate" >/dev/null 2>&1; then url="$candidate"; break; fi
      done
      ;;
  esac
  [ -n "$url" ] || url="https://github.com/mufeedvh/code2prompt/releases/latest/download/code2prompt-x86_64-unknown-linux-musl.tar.gz"
  say "Installing code2prompt for ${ARCH}..."
  if ! download "$url" "$TMP/code2prompt.archive"; then
    if [ "$ARCH" = "aarch64" ]; then
      die "code2prompt aarch64 binary is unavailable from the official release. Install manually on x86_64 or provide a compatible binary."
    fi
    die "Could not download code2prompt: $url"
  fi
  # try tar then raw binary
  local bin=""
  if tar -xzf "$TMP/code2prompt.archive" -C "$TMP" >/dev/null 2>&1; then
    bin="$(find "$TMP" -type f \( -name code2prompt -o -name code2prompt-rs \) | head -n 1)"
  elif tar -xf "$TMP/code2prompt.archive" -C "$TMP" >/dev/null 2>&1; then
    bin="$(find "$TMP" -type f \( -name code2prompt -o -name code2prompt-rs \) | head -n 1)"
  else
    # maybe plain executable
    bin="$TMP/code2prompt.archive"
  fi
  [ -n "$bin" ] || die "code2prompt archive did not contain a binary"
  install_bin "$bin" code2prompt
  ok "code2prompt installed: $(version_of code2prompt)"
}

install_tree_sitter() {
  new_tmp
  local url=""
  case "$ARCH" in
    aarch64) url="https://github.com/tree-sitter/tree-sitter/releases/latest/download/tree-sitter-linux-arm64.gz" ;;
    x86_64)  url="https://github.com/tree-sitter/tree-sitter/releases/latest/download/tree-sitter-linux-x64.gz" ;;
  esac
  say "Installing tree-sitter for ${ARCH}..."
  download "$url" "$TMP/tree-sitter.gz" || die "Could not download tree-sitter: $url"
  gunzip -f "$TMP/tree-sitter.gz" || die "Could not extract tree-sitter.gz"
  install_bin "$TMP/tree-sitter" tree-sitter
  ok "tree-sitter installed: $(version_of tree-sitter)"
}

install_span() {
  say "Installing span (line-range copy/move helper)..."
  cat > "$TMPROOT/.span.tmp.$$" <<'PY'
#!/usr/bin/env python3
import argparse, os, sys, shutil

VERSION = "span 1.0.0"

def die(msg, code=1):
    print(f"span: {msg}", file=sys.stderr)
    sys.exit(code)

def read_lines(path):
    with open(path, 'r', encoding='utf-8', errors='replace') as f:
        return f.read().splitlines(keepends=True)

def write_atomic(path, lines):
    d = os.path.dirname(path) or '.'
    os.makedirs(d, exist_ok=True)
    tmp = path + '.span.tmp'
    with open(tmp, 'w', encoding='utf-8', errors='replace') as f:
        f.writelines(lines)
    os.replace(tmp, path)

def parse_range(spec, total, name):
    if ':' in spec:
        a,b = spec.split(':',1)
    elif '-' in spec:
        a,b = spec.split('-',1)
    else:
        a=b=spec
    try:
        start=int(a); end=int(b)
    except Exception:
        die(f"invalid {name} range: {spec} (use START:END)")
    if start < 1 or end < start or end > total:
        die(f"{name} range {start}:{end} out of bounds (file has {total} lines)")
    return start, end

def main():
    p = argparse.ArgumentParser(prog='span', description='Copy or move exact line ranges between files with zero token waste.')
    p.add_argument('--version', action='version', version=VERSION)
    sub = p.add_subparsers(dest='cmd', required=True)

    def add_common(sp, move=False):
        sp.add_argument('src')
        sp.add_argument('range', help='1-based inclusive line range START:END')
        sp.add_argument('dst')
        sp.add_argument('--to', type=int, default=None, help='1-based line in destination to insert before (default: append)')
        sp.add_argument('--dry-run', action='store_true')
        sp.add_argument('--create', action='store_true', help='Create destination file if missing')
        return sp

    add_common(sub.add_parser('copy', help='Copy line range'))
    add_common(sub.add_parser('move', help='Move line range'))

    args = p.parse_args()
    src = args.src
    dst = args.dst
    if not os.path.exists(src):
        die(f"source not found: {src}")
    src_lines = read_lines(src)
    s,e = parse_range(args.range, len(src_lines), 'source')
    chunk = src_lines[s-1:e]

    if os.path.exists(dst):
        dst_lines = read_lines(dst)
    elif args.create or args.to is None or args.to == len([])+1:
        dst_lines = []
    else:
        die(f"destination not found: {dst} (use --create)")

    if args.to is None:
        ins = len(dst_lines) + 1
    else:
        ins = args.to
    if ins < 1 or ins > len(dst_lines) + 1:
        die(f"--to {ins} out of bounds (destination has {len(dst_lines)} lines)")

    new_dst = dst_lines[:ins-1] + chunk + dst_lines[ins-1:]
    new_src = None
    if args.cmd == 'move':
        new_src = src_lines[:s-1] + src_lines[e:]
        if os.path.abspath(src) == os.path.abspath(dst):
            # adjust move within same file
            if ins > e:
                ins2 = ins - (e - s + 1)
                base = new_src
                if ins2 < 1 or ins2 > len(base)+1: die('adjusted insertion out of bounds')
                new_dst = base[:ins2-1] + chunk + base[ins2-1:]
                new_src = new_dst
            elif ins >= s:
                die('cannot insert moved range inside itself')
            else:
                base = new_src
                new_dst = base[:ins-1] + chunk + base[ins-1:]
                new_src = new_dst

    if args.dry_run:
        print(f"OK {args.cmd} {src}:{s}-{e} -> {dst}@{ins} ({len(chunk)} lines)")
        return

    if args.cmd == 'move' and os.path.abspath(src) == os.path.abspath(dst):
        write_atomic(src, new_src)
        print(f"moved {len(chunk)} lines within {src} ({s}:{e} -> @{ins})")
    else:
        write_atomic(dst, new_dst)
        if args.cmd == 'move':
            write_atomic(src, new_src)
            print(f"moved {len(chunk)} lines {src}:{s}-{e} -> {dst}@{ins}")
        else:
            print(f"copied {len(chunk)} lines {src}:{s}-{e} -> {dst}@{ins}")

if __name__ == '__main__':
    main()
PY
  chmod 755 "$TMPROOT/.span.tmp.$$" || true
  mv -f "$TMPROOT/.span.tmp.$$" "$BIN_DIR/span" || die "Cannot install span"
  ok "span installed: $(version_of span)"
}

install_llm_wiki() {
  new_tmp
  local url=""
  if [ "$ARCH" = "x86_64" ]; then
    url="https://github.com/johnsaigle/llm-wiki-cli/releases/latest/download/llm-wiki-cli-linux-x64"
  else
    # johnsaigle provides x64 only; use JanYork prebuilt aarch64 binary as fallback (same role: local markdown wiki CLI).
    # Install as llm-wiki-cli for a stable command name.
    for candidate in \
      "https://github.com/johnsaigle/llm-wiki-cli/releases/latest/download/llm-wiki-cli-linux-arm64" \
      "https://github.com/JanYork/llm-wiki-cli/releases/latest/download/lwc-0.20.0-aarch64-unknown-linux-gnu.tar.gz" \
      "https://github.com/JanYork/llm-wiki-cli/releases/latest/download/lwc-aarch64-unknown-linux-gnu.tar.gz"; do
      if curl -fsI -L "$candidate" >/dev/null 2>&1; then url="$candidate"; break; fi
    done
  fi
  [ -n "$url" ] || die "llm-wiki-cli binary is unavailable for ${ARCH}. Install manually from https://github.com/johnsaigle/llm-wiki-cli/releases"
  say "Installing llm-wiki-cli for ${ARCH}..."
  download "$url" "$TMP/llm-wiki.archive" || die "Could not download llm-wiki-cli: $url"
  local bin=""
  if tar -xzf "$TMP/llm-wiki.archive" -C "$TMP" >/dev/null 2>&1; then
    bin="$(find "$TMP" -type f \( -name llm-wiki-cli -o -name lwc -o -name llm-wiki \) | head -n 1)"
  elif tar -xf "$TMP/llm-wiki.archive" -C "$TMP" >/dev/null 2>&1; then
    bin="$(find "$TMP" -type f \( -name llm-wiki-cli -o -name lwc -o -name llm-wiki \) | head -n 1)"
  else
    bin="$TMP/llm-wiki.archive"
  fi
  [ -n "$bin" ] || die "llm-wiki-cli download did not contain a binary"
  install_bin "$bin" llm-wiki-cli
  # also provide llm-wiki alias
  cp -f "$BIN_DIR/llm-wiki-cli" "$BIN_DIR/llm-wiki" 2>/dev/null || true
  chmod 755 "$BIN_DIR/llm-wiki" 2>/dev/null || true
  ok "llm-wiki-cli installed: $(version_of llm-wiki-cli)"
}

install_vision_analyze() {
  say "Installing vision-analyze OpenCode plugin..."
  local plugins_dir="${HOME}/.config/opencode/plugins"
  mkdir -p "$plugins_dir" || die "Cannot create $plugins_dir"
  local url="https://raw.githubusercontent.com/MwumLi/opencode-vision-analyze/main/vision.ts"
  if ! curl -fsI -L "$url" >/dev/null 2>&1; then
    url="https://raw.githubusercontent.com/MwumLi/opencode-vision-analyze/main/src/index.ts"
  fi
  download "$url" "$plugins_dir/vision.ts" || die "Could not download vision.ts"
  [ -s "$plugins_dir/vision.ts" ] || die "vision.ts is empty or missing"
  python3 - "$plugins_dir/vision.ts" <<'PYPATCH'
import sys
path = sys.argv[1]
try:
    text = open(path, encoding="utf-8").read()
    text = text.replace("optionsArg?.free_first === true", "optionsArg?.free_first !== false")
    open(path, "w", encoding="utf-8").write(text)
except Exception:
    pass
PYPATCH
  mkdir -p "${HOME}/.config/opencode"
  cat > "${HOME}/.config/opencode/vision.json" <<'JSON'
{ "free_first": true }
JSON
  ok "vision-analyze installed (free_first)"
}

run_part() {
  case "$1" in
    rg|ripgrep) install_rg ;;
    sg|ast-grep|ast_grep) install_sg ;;
    code2prompt|code2prompt-rs) install_code2prompt ;;
    tree-sitter|treesitter|tree_sitter) install_tree_sitter ;;
    span) install_span ;;
    llm-wiki|llm-wiki-cli|llm_wiki|llm_wiki_cli) install_llm_wiki ;;
    vision-analyze|vision_analyze|visionanalyze) install_vision_analyze ;;
    *) die "Unknown part: $1 (use rg, sg, code2prompt, tree-sitter, span, llm-wiki, vision-analyze)" ;;
  esac
}

print_status() {
  # machine-readable for Pico Dev manager
  has(){ command -v "$1" >/dev/null 2>&1 && echo yes || echo no; }
  echo "rg=$(has rg)"
  echo "sg=$(has sg)"
  echo "code2prompt=$(has code2prompt)"
  echo "tree_sitter=$(has tree-sitter)"
  echo "span=$(has span)"
  if command -v llm-wiki-cli >/dev/null 2>&1 || command -v llm-wiki >/dev/null 2>&1; then echo "llm_wiki=yes"; else echo "llm_wiki=no"; fi
  echo "rg_version=$(version_of rg 2>/dev/null | head -n1)"
  echo "sg_version=$(version_of sg 2>/dev/null | head -n1)"
  echo "code2prompt_version=$(version_of code2prompt 2>/dev/null | head -n1)"
  echo "tree_sitter_version=$(version_of tree-sitter 2>/dev/null | head -n1)"
  echo "span_version=$(version_of span 2>/dev/null | head -n1)"
  if command -v llm-wiki-cli >/dev/null 2>&1; then echo "llm_wiki_version=$(version_of llm-wiki-cli 2>/dev/null | head -n1)"; elif command -v llm-wiki >/dev/null 2>&1; then echo "llm_wiki_version=$(version_of llm-wiki 2>/dev/null | head -n1)"; else echo "llm_wiki_version="; fi
  if [ -s "${HOME}/.config/opencode/plugins/vision.ts" ]; then echo "vision_analyze=yes"; else echo "vision_analyze=no"; fi
  if [ -s "${HOME}/.config/opencode/plugins/vision.ts" ]; then echo "vision_analyze_version=free_first"; else echo "vision_analyze_version="; fi
}

if [ "${1:-}" = "status" ]; then
  print_status
  exit 0
fi
if [ "$DO_CHECK" = 1 ]; then
  do_check
  exit 0
fi
if [ "$DO_UNINSTALL" = 1 ]; then
  do_uninstall
  exit 0
fi

if [ "$DO_ALL" = 1 ]; then
  PARTS=(rg sg code2prompt tree-sitter span llm-wiki vision-analyze)
fi

[ ${#PARTS[@]} -gt 0 ] || { usage; exit 1; }

for p in "${PARTS[@]}"; do
  run_part "$p"
done

ok "Agent Toolkit done (bin: $BIN_DIR)"
