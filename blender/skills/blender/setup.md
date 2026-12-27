# Blender 3D Modeling setup

Pico Dev installs Blender in Ubuntu (the proot-distro container, or Pico Dev's Ubuntu chroot on rooted phones).

## Install
- In Pico Dev: Settings → Device tools → Blender · 3D Modeling → Get setup files / Install.
- In terminal:
  - `bash $PREFIX/share/picodev-blender/blender-setup.sh all`
  - or inside Ubuntu chroot: `sudo env PICODEV_RUNTIME=chroot bash /opt/picodev/share/picodev-blender/blender-setup.sh all`

## What gets installed
- `uv` / `uvx` in Ubuntu (`/usr/local/bin`), plus a Termux `uvx` wrapper in proot mode.
- `blender` + `xvfb` (headless rendering/server).
- `mcp-for-blender` add-on (`blender_mcp.py`) for the detected Blender version.

## Start/stop MCP server
- Start: `bash .../blender-setup.sh start` (runs `xvfb-run -a blender --python ~/start_blender_mcp.py` on port 9876)
- Stop: `bash .../blender-setup.sh stop`
- Check: `bash .../blender-setup.sh doctor`

## Agent connection
Add a local stdio MCP server command: `uvx mcp-for-blender`
