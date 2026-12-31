# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project overview

**Tess.Sqlite** — a SQLite database L2 plugin for the Tess language (`tess_sqlite`, artifact `tess.sqlite.<version>.tlb`).
It is a sibling of the reference plugin repos [Tess.Http](https://github.com/tess-ai-lang/http) and
[Tess.Net](https://github.com/tess-ai-lang/net) and must follow the same repository/plugin conventions.

**Current state: implemented (v0.1.0).**

- `VERSION` (`0.1.0`), `tess.toml` (60 exports), `build.ps1` (win / posix)。
- `src/sqlite/`：`sqlite.tess`（纯逻辑层：结果码、错误消息/谓词、内存与 UTF-8 辅助）、`db.tess`（连接句柄）、
  `stmt.tess`（语句句柄与列读取）、`tx.tess`（事务/保存点）、`win.tess` / `posix.tess`（平台后端，绑定
  `winsqlite3.dll` / `libsqlite3.so.0`）、`tess.sqlite.tess`（插件根模块与 60 个扁平导出）。
- `tests/`：`sqlite_logic_test.tess`（9 项，`tessc test`）、`sqlite_backend_test.tess`（15 项，`tessc test`）、
  `sqlite_plugin_smoke.tess`（`tessc run`，覆盖全部导出，末行 `sqlite plugin smoke: ok`）。
- `examples/`：`tess.toml`、`build.ps1`、`src/main.tess`（`demo` / `version` / `crud` / `tx` / `errors`）、`README.md`。
- 本机实测：`tessc 0.6.29.0`，Windows x86-64（`winsqlite3.dll` 3.53.4）；POSIX 后端仅交叉构建编译验证（未在 Linux 实机运行）。

**Known toolchain limitation (tessc 0.6.29)**：`extern fn` 的 `Int` 与 `Float64` 参数混用时编译器按类型分别计数分配寄存器
（float 从 XMM0 起、int 从 RCX 起），与 Microsoft x64 ABI 的按位置计数不符。因此 `sqlite3_bind_double(stmt, index, value)`
直接调用会传错 `value`；当前 `win.tess` / `posix.tess` 的 `bind_double` 改用 `sqlite3_bind_text` 传十进制文本
（约 15 位有效数字、REAL/NUMERIC 列靠 SQLite 亲和性转 real、无类型列为 TEXT）。不要重新声明 `sqlite3_bind_double`。

**`format(` 写法注意**：写入工具链有时会把 `format(` 改写成 `format!(`；`tessc fmt` 不修。改文件后跑一次
`tessc check`，看到 `expected \`;\` after statement, found \`!\`` 就批量替换 `format!(` → `format(`。

## Reference documentation

- `doc/Tess开发手册-v0.6.29.md` — Tess language + toolchain manual (syntax, type system, stdlib, `tessc`
  workflow, C ABI / plugin / `unsafe`, diagnostics). This is the primary language reference.
- `doc/Tess项目规范.md` — **the binding project specification** for Tess L2 plugin repositories: directory
  layout, layering, naming/metadata, `tess.toml`, `build.ps1`, tests, examples, docs, toolchain
  verification loop, common language pitfalls, and Git rules. Read it before creating any file.

## Important constraints

Language / FFI (from `doc/Tess项目规范.md` §1.10):

- Statements must end with `;`. Blocks (`if`/`while`/`match`) take no `;` after `}`; `unsafe { ... };` does.
- Conditions must be parenthesised; functions need an explicit `return`; empty blocks `{ }` are illegal.
- `where` is a reserved word; there is no `format!(...)` — use `format(...)`.
- No implicit conversions. `&T` is parameter-only and may only borrow a local; bind literals to locals first.
- No function pointers or closures. `extern fn` parameters support only `Int` / `Float64`.
  Work threads must never run Tess code or trigger Tess allocation.
- Windows: `Interlocked*` is not exported by kernel32/ntdll/kernelbase — do not declare it.
  POSIX: `memset` is an `unsafe` builtin — do not `extern fn memset`.
- Avoid compile-time constant binary operations across modules (`CONST_A | CONST_B`) — bind to typed
  locals instead (MIR `E4008`).
- `tessc build --plugin-mode=dynamic` input path must match the manifest `[lib] root` /
  `[plugins.<alias>].source`.

Plugin layering (§1.2):

- Unidirectional acyclic: pure logic layer ← handle/control layer ← wrapper layer ← plugin root export layer;
  platform backends depend only on the pure logic layer.
- Pure logic layer (`<domain>.tess`) declares **no `extern`** so it is unit-testable via `tessc test`.
- Platform backends `win.tess` / `posix.tess` must expose identical public API signatures. Source defaults to
  `import "win.tess" as backend;`; the POSIX build stages sources in a temp dir, overwrites `win.tess` with
  `posix.tess`, and rewrites platform literals — never keep a duplicate backend in the repo.
- Export layer functions use FFI-safe types only (`&String`, `&[UInt8]`, `String`, `[UInt8]`, `Int`, `Bool`,
  `Unit`, `Result<String|Int|Unit|Bool, Error>`). `Result<[UInt8], Error>` and structs/enums cannot be exported.
  Exported `pub fn` set must match `tess.toml` `[lib.exports]` one-to-one.

Git rules (§2):

- Do not create branches unless explicitly asked; commit directly on the current branch (`main`).
- Commit only when the user asks. Explicitly `git add` by path.
- Never commit `.mcp.json`, `.claude/settings.*.json`, `.vs/`, `dist/`, `output/`, `*.exe`, `examples/*.tlb`.
  `.gitignore`'s `deploy/debain/packages` typo is historical — keep it as-is.
- Do not modify `.agents/skills/eazy-rag-*` or MCP config unless a task requires it.

## Commands

Toolchain: `tessc` v0.6.29 is installed on this machine (`tessc --version` → `tessc 0.6.29.0 (M0-M17 toolchain)`).

Verification loop to run after every change (adapted to `name = sqlite`):

```bash
tessc fmt src tests examples/src
tessc check --diagnostics=json src/sqlite tests examples/src
tessc test --format=json tests/sqlite_logic_test.tess
tessc test --format=json tests/sqlite_backend_test.tess
powershell -File build.ps1
powershell -File build.ps1 -Platform posix
tessc run tests/sqlite_plugin_smoke.tess
powershell -File build.ps1 -OutputDir examples/libs && powershell -File examples/build.ps1
examples/dist/tess_sqlite_examples.exe demo
tessc fmt --check src tests examples/src
```

- `tessc build` / `run` accept a single file only; `check` / `test` / `fmt` / `doc` accept files or directories.
- Exit codes: `0` ok, `1` compile error / test failure, `2` argument, IO, or toolchain error.
- `tessc check` reports `E9007` when `tess.toml` references a not-yet-built `.tlb` — build first.

## Layout and conventions

Layout for this repo, per `doc/Tess项目规范.md` §1.1 (all items below exist now):

```text
VERSION                 # 0.1.0, kept in sync with tess.toml and package_version()
tess.toml               # [package] name = "tess_sqlite", [lib] root = "src/sqlite/tess.sqlite.tess"
build.ps1               # produces dist/tess.sqlite.<version>.tlb
README.md               # 能力清单、边界与已知限制、目录结构、构建、宿主接入、完整导出 API 表
CLAUDE.md               # this file
LICENSE
.gitignore
doc/Tess开发手册-v0.6.29.md
doc/Tess项目规范.md
.agents/skills/         # EAZY.RAG collaboration skills (do not modify)
src/sqlite/             # tess.sqlite.tess (root/export), sqlite.tess (pure logic), wrappers, win.tess, posix.tess
tests/                  # sqlite_logic_test.tess, sqlite_backend_test.tess, sqlite_plugin_smoke.tess
examples/               # standalone tess.toml + build.ps1 + src/main.tess + libs/ + dist/
dist/  output/  libs/   # build artifacts / scratch / vendored dependency .tlb
```

Naming contract for this project:

| Item | Value |
| --- | --- |
| `[package].name` / plugin alias | `tess_sqlite` |
| Artifact | `dist/tess.sqlite.<version>.tlb` |
| Source dir | `src/sqlite/` |
| Root module | `src/sqlite/tess.sqlite.tess` |
| Export symbols | `tess_sqlite_<fn>` |
| `package_name()` / `package_version()` / `package_platform()` | `tess.sqlite` / matches `VERSION` / `win-x64` or `posix-x64` |
| Example package | `tess_sqlite_examples` |

The project is a SQLite binding: the pure logic layer should own layout constants, error message
construction and predicates, result-code mapping, and native memory/UTF-8 helpers; the platform backends should
`extern`-bind the system SQLite library (`sqlite3.dll` on Windows via `extern "库名" fn`, `libsqlite3.so.0`
on POSIX) inside `unsafe { ... }`. Error messages follow `{kind}: {detail}`, with `is_<kind>` predicates kept
consistent with them.
