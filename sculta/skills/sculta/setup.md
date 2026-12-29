# Sculta · 3D Modeling setup

Sculta is a lightweight native Rust 3D modeling engine and MCP server for agents. On Pico Dev it installs two
self-contained binaries, `sculta` and `sculta-mcp`, with no Ubuntu container, Xvfb, add-on or background server.

## Install

- In Pico Dev: **Settings → Device tools → Sculta · 3D Modeling** → **Get setup files** → **Install**.
  The page downloads the setup files from this repository into `$PREFIX/share/picodev-sculta` and runs
  `sculta-setup.sh install`.
- Or from the terminal:
  - `bash install_sculta.sh` (from a clone of this repository), or
  - `bash $PREFIX/share/picodev-sculta/sculta-setup.sh install`.

In Pico Dev's Ubuntu chroot (rooted phones, when the chroot is the phone's runtime) the app runs the same script
inside the chroot as root; the binaries go into `/usr/local/bin`. Manually:
`sudo env PICODEV_RUNTIME=chroot bash /opt/picodev/share/picodev-sculta/sculta-setup.sh install`.

## What gets installed

- `sculta`: evaluates Sculta-Pipe scripts, checks watertight geometry, renders PNG previews, draws SVG blueprints and
  exports meshes (`.glb`, `.obj`, `.stl`, `.3mf`…).
- `sculta-mcp`: the stdio MCP server agents start as `sculta-mcp --root <project folder>`.
- Both are installed into `$PREFIX/bin` in Pico Dev's terminal environment (or `/usr/local/bin` in the Ubuntu
  chroot), next to the other Device Tools.

## Use

- Check: `sculta --version` and `sculta-mcp --help` (or `bash .../sculta-setup.sh doctor`).
- Agents: in an agent's MCP settings choose the **Sculta** preset, which adds
  `sculta-mcp --root /storage/emulated/0` (or the current project folder). By hand:
  ```json
  { "mcpServers": { "sculta": { "command": "sculta-mcp", "args": ["--root", "/storage/emulated/0"] } } }
  ```
- Model in chat or terminal:
  ```bash
  sculta eval --scene --out model.glb --render preview.png --view quad --size 1024 <<'EOF'
  part = box(2, 1, 0.4) | bevel(vertical, 0.08, segs=2) | cut(cyl(0.2, 1))
  EOF
  ```

## Update / remove

- Run `sculta-setup.sh install` again to update both binaries.
- Run `sculta-setup.sh uninstall` to remove them. The setup files stay in `$PREFIX/share/picodev-sculta`; uninstall
  also cleans up leftover setup files and uv wrappers from the older 3D tool, and keeps your model files.
- `sculta-setup.sh uv` installs `uv`/`uvx` for other MCP presets (Unity, Python) when the Ubuntu container is used.
