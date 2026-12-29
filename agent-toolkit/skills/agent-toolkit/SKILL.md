---
name: agent-toolkit
description: Use lightweight coding-agent CLI tools (ripgrep, ast-grep, code2prompt, tree-sitter, span, llm-wiki-cli) and the vision-analyze OpenCode plugin to search code faster, refactor safely, compress repos for context, keep persistent project memory, and inspect images/screenshots in Pico Dev's Ubuntu environment.
---

# Agent Toolkit · Code & Memory

Agent Toolkit installs small, fast CLI tools in Pico Dev's Ubuntu environment (`/usr/local/bin`) so agents can search, refactor, summarize, and remember project decisions with less token waste.

## Install / check

In Pico Dev: **Settings → Device tools → Agent Toolkit · Code & Memory**.

Terminal (inside Ubuntu/chroot):

```bash
bash /opt/picodev/share/picodev-agent-toolkit/install_agent_toolkit.sh --all
bash /opt/picodev/share/picodev-agent-toolkit/install_agent_toolkit.sh --check
```

Parts: `rg`, `sg`, `code2prompt`, `tree-sitter`, `span`, `llm-wiki`, `vision-analyze`.

## When to use each tool

### `rg` (ripgrep) — fast text/regex search
Use first for locating symbols, TODOs, config keys, error strings, or API usage across a project.

```bash
rg -n "TODO|FIXME" .
rg -n "fun main|class Main" app/src
rg -n "agent-toolkit" -S .
```

Prefer `rg` over slow recursive grep. Use `-S` for smart case, `-g` for globs.

### `sg` (ast-grep) — syntax-aware search/refactor
Use when text search is ambiguous: find code by AST shape, or safely rewrite structure.

```bash
sg --pattern 'console.log($A)' --lang js .
sg --pattern 'if ($COND) { return $X }' --lang ts src
sg --pattern '$OBJ.$METHOD($$$ARGS)' --lang kotlin app/src
```

Prefer `sg` for structural refactors; verify with `rg`/tests after changes.

### `code2prompt` — pack repo into token-optimized Markdown
Use when an agent needs project context in one prompt/file without manually copying many files.

```bash
code2prompt .
code2prompt --output /tmp/project-context.md .
code2prompt --include "src/**" --exclude "build/**" .
```

Use for planning/review prompts; avoid including secrets, build outputs, or huge binaries.

### `tree-sitter` — code outline / structure
Use to inspect syntax trees or understand large files without reading every line.

```bash
tree-sitter parse path/to/file.kt
tree-sitter parse path/to/file.py
```

Good for finding function/class structure before targeted edits.

### `span` — exact line-range copy/move
Use to move/copy a known line range between files with zero manual retyping.

```bash
span copy src/a.kt 10:40 src/b.kt --to 1
span move src/a.kt 10:40 src/b.kt --to 120
span copy notes.md 1:20 /tmp/snippet.md --create
```

Ranges are 1-based inclusive (`START:END`). Use after you already know exact lines (from `rg -n`).

### `llm-wiki-cli` — persistent local Markdown wiki
Use to keep durable project memory: decisions, architecture notes, runbooks, and investigations.

```bash
llm-wiki-cli --help
llm-wiki-cli init
llm-wiki-cli add "Build Notes" --content "..."
llm-wiki-cli search "release"
```

Store decisions and recurring workflows in the wiki so future agent sessions start with context.

### `vision-analyze` — image/screenshot inspection for text-only models
`vision-analyze` is an OpenCode plugin (not a CLI). With `free_first: true` it auto-selects a free vision model to inspect screenshots, UI mockups, and Sculta 3D renders, then returns a text description to text-only models.

Installed to `~/.config/opencode/plugins/vision.ts` with `~/.config/opencode/vision.json` (`{"free_first": true}`).

Use when an agent needs to "see" an image but only has text-only models available.

## Workflow

1. **Find** with `rg` (fast text) or `sg` (structure).
2. **Understand** large files with `tree-sitter`.
3. **Extract/move** exact blocks with `span`.
4. **Summarize** scope with `code2prompt`.
5. **Remember** outcomes with `llm-wiki-cli`.

## Notes

- These tools are local CLI helpers; they do not replace project tests.
- Prefer smallest possible search (`rg -g`, directory scope) to save time/tokens.
- Do not feed secrets into prompts/wiki pages.
