---
name: sculta
description: Create, modify, inspect, convert, render and export watertight 3D models with Sculta, a lightweight native Rust headless 3D modeling engine. Use for 3D mesh/CAD parts, mechanical parts, enclosures, brackets, booleans, preview renders, .glb/.obj export for Godot, and Pipe DSL scripts (box | bevel | shell | cut).
---

# Sculta — 3D Modeling on Pico Dev

Sculta is a ~1.7 MB lightweight Rust 3D modeling engine (`sculta`) with a native MCP server
(`sculta-mcp`). It evaluates **Sculta-Pipe** scripts into strict, watertight solid geometry in milliseconds, with no
GPU, no Ubuntu container and no background server. Both binaries live next to the other Device Tools
(`$PREFIX/bin`, or `/usr/local/bin` in Pico Dev's Ubuntu chroot).

## Connect

- **MCP (preferred):** `sculta-mcp --root <project folder>`. In each agent's MCP settings pick the **Sculta** preset;
  in Pico Dev it uses `sculta-mcp --root /storage/emulated/0` (or the active project folder). `tools/list` embeds
  the compact Sculta-Pipe reference. The server exposes `eval`, `inspect`, `tx` and `export`; `--root` confines file
  I/O to that folder.
- **CLI:** `sculta --help`, `sculta spec`, `sculta spec --topic <name>`, `sculta lint`, `sculta render`,
  `sculta inspect <file>`, `sculta convert <in> -o <out>`, `sculta doctor`.
- If the binaries are missing, set up from **Settings → Device tools → Sculta · 3D Modeling**, or run
  `bash $PREFIX/share/picodev-sculta/sculta-setup.sh install` in the terminal.

## Pipe DSL in 30 seconds

Scripts use **Sculta-Pipe**: values are piped through modifiers with `|`. Coordinates are Z-up, default unit is meters
(start with `units("mm")` for millimetres). `#` starts a comment.

```sculta
units("mm")
part = box(40, 24, 6)                       # base solid
  | bevel(vertical, 2.0, segs=3)            # rounded vertical corners
  | shell(1.5, open_top=true)               # hollow it out, open at the top
  | cut(cyl(3.0, 20), at=[(0, 0, 0)])       # boolean cut a hole
  | cut(cyl(1.6, 20), at=[(-12, 8, 0), (12, 8, 0)])
  | mat("anodized_teal", color=(0.18, 0.56, 0.60), metallic=0.7, roughness=0.35)
```

- **`box(w, d, h)`**, `cyl(r, h)`, `sphere(r)`, `extrude2d(...)`, `revolve(...)`, `loft(...)`, `thread(...)` build
  solids. `at=[(x, y, z), ...]` places copies when cutting/adding.
- **`| bevel(edges, radius, segs=N)`** chamfers/rounds named or selected edges (`vertical`, `top_rim`, `all`, …).
  Apply `bevel` before `shell`.
- **`| shell(thickness, open_top=true)`** hollows a solid into a wall of the given thickness.
- **`| cut(other)`** subtracts a solid (through-cutters should be taller than the target). **`| add(other)`** joins
  solids (overlap joins slightly, e.g. `0.02`). A list of meshes works as their boolean union.
- **`| mat(name, color=..., metallic=..., roughness=...)`** assigns a material; `| move(...)`, `| rot(...)`,
  `| scale(...)` transform.
- **`--strict` / `strict=true`** rolls back failing steps and non-manifold results so mistakes don't slip through.
- Use `--scene` (CLI) or `scene: true` (MCP) whenever a script has several named parts; without it only the
  last-modified part is exported/rendered.

Load more syntax on demand with `sculta spec --topic patterns` (also `deform`, `curves`, `uv`, `remesh`, `scene`,
`stdlib`, `limits`) or MCP `inspect({ topic: "limits" })`.

## Preview renders

Render a quick studio preview and look at it before finalising:

```bash
sculta render --scene --out preview.png --view quad --size 1024 part.sculta
# or render in the same pass as evaluating/exporting:
sculta eval --strict --critique --scene --view quad --size 1024 \
  --render preview.png --out part.glb part.sculta
```

`--view quad` produces front/right/top/angled views; `--view iso` or `--view front` picks one angle. `--mode
shaded|section|wire|scale` changes the preview style (use `section` to check wall thickness and holes). For a
dimensioned engineering drawing use `--draw blueprint.svg --callouts`.

## Export for Godot (.glb / .obj)

```bash
# Binary glTF (recommended for Godot 4, keeps materials)
sculta eval --strict --scene --out model.glb --pivot base part.sculta

# Wavefront OBJ (also keeps geometry; use when a pipeline expects OBJ)
sculta eval --strict --scene --out model.obj part.sculta

# Convert an existing mesh, or switch units/up-axis
sculta convert part.stl -o model.glb
```

- Pass `--scene` so every named part of an assembly is exported together.
- `--pivot base` puts the origin under the model, which makes it drop onto the ground in Godot.
- In Godot, copy `model.glb` / `model.obj` into the project (`res://`) and drag it into the scene; glTF materials
  and named parts come through as separate nodes. Use `.glb` when possible (one file, textures/materials embedded).
- `sculta inspect model.glb` reports size, volume and watertight defects; fix any `WT!=ok` / `NM>0` before exporting.

## Limits and pitfalls

- Limits per evaluation: 4,096 statements, 200,000 faces per part, 512 items per list/`at=[...]`/boolean batch,
  256 copies per pattern. Run `sculta spec --topic limits` for all caps.
- Comments use `#`; `//` is floor division and `/* */` is not supported.
- Prefix local helper names with `_`; delete stale parts with `del("name")`.
- `bevel` before `shell`; make cutters taller than the plate they cut through.
- A step that fails is undone in strict mode with an error naming the reason — read it, patch the script and rerun.
