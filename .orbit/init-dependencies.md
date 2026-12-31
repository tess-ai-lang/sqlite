# 依赖关系（Dependencies）—— Tess.Sqlite

> 项目：Tess.Sqlite（项目 ID: 27）
> 当前状态：**无任何实现代码**，以下是目标依赖清单与模块间依赖方向（依 `doc/Tess项目规范.md` 规划）。

---

## 一、外部依赖

### 1. 工具链与运行时（必需）

| 依赖 | 版本 / 来源 | 用途 |
| --- | --- | --- |
| `tessc` | 0.6.29.0（本机已装，`C:\Users\inmou\AppData\Local\Programs\Tess\tessc`） | 编译 / 检查 / 测试 / 格式化 / 文档 |
| `tessc-link` | 随发行包（`TESS_LINK` 指定，默认 `PATH`） | 链接器 |
| `tessc-res` / `tessc-objdump` | 随发行包 | 资源编译器 / 目标文件查看 |
| Tess runtime 归档 | `tessrt.lib`（Windows）/ `libtessrt.a`（Linux），`TESS_RUNTIME_ARCHIVE` 指定 | 运行时链接 |
| Tess 标准库 | `TESS_STDLIB` / `--stdlib-dir` | `std::fs`、`std::cli`、`std::dynlib`、`std::mem` 等 |
| PowerShell | Windows 自带（`powershell -File build.ps1`） | 构建脚本执行 |

环境变量：`TESS_LINK`、`TESS_RUNTIME_ARCHIVE`、`TESS_RUNTIME_DIR`、`TESS_STDLIB`、`TESS_LLDB_DAP`（由发行包安装脚本配置）。

### 2. 原生库依赖（核心）

| 依赖 | 平台 | 绑定方式 |
| --- | --- | --- |
| SQLite 3 | Windows x64 | `extern "sqlite3.dll" fn ...`（`win.tess`，`unsafe { ... }` 内调用） |
| SQLite 3 | Linux x64 | `extern "libsqlite3.so.0" fn ...`（`posix.tess`） |
| 系统库（kernel32 等 / libc、pthread） | 各自平台 | 必要时 `extern fn` / `extern "库名" fn`，签名仅 `Int` / `Float64` |

- 交叉引用：同族工程 [Tess.Http](https://github.com/tess-ai-lang/http)、[Tess.Net](https://github.com/tess-ai-lang/net)（参考实现，非直接依赖）。
- 目前仓库**没有** `libs/` 目录与任何 `.tlb` 依赖；若后续需要静态合并其他插件（如 `tess_net`），将用 `[plugins.<dep>] tlb + export = "static"` 并把 `.tlb` 放入 `libs/`。

### 3. 文档与协作依赖

| 依赖 | 路径 | 说明 |
| --- | --- | --- |
| Tess 开发手册 v0.6.29 | `doc/Tess开发手册-v0.6.29.md` | 语言 / 工具链权威参考 |
| Tess 项目规范 | `doc/Tess项目规范.md` | 本仓库的约束性规范 |
| EAZY.RAG 协作技能 | `.agents/skills/eazy-rag-*`（12 个） | 任务计划 / 执行 / 归档、记忆、模块管理等协作流程，非任务需要不得修改 |
| EAZY.RAG MCP | `.orbit/mcp.json`（`https://rag-api.jueyun.net/mcp`） | 知识库读写（项目 ID 27）；**含鉴权令牌，绝不提交** |

## 二、模块间依赖（目标架构，严格单向无环）

```text
纯逻辑层 src/sqlite/sqlite.tess          （无 extern，平台无关）
      ↑                    ↑
平台后端 win.tess / posix.tess      （只依赖纯逻辑层）
      ↑
控制块 / 句柄层（连接、语句句柄，如 db.tess / stmt.tess）
      ↑
封装层（按职责拆分：stmt.tess 绑定与步进、row.tess 结果读取、tx.tess 事务等）
      ↑
插件根导出层 src/sqlite/tess.sqlite.tess  （扁平导出，仅 FFI 安全类型）
      ↑
tests/sqlite_plugin_smoke.tess（import plugin::tess_sqlite）

tests/sqlite_logic_test.tess  → 直接 import "../src/sqlite/sqlite.tess"
tests/sqlite_backend_test.tess → 直接 import 封装层源码（经默认 win.tess）
examples/src/main.tess        → import plugin::tess_sqlite（静态合并 examples/libs/*.tlb）
```

依赖规则：

- **单向无环**：纯逻辑层 ← 控制块/句柄层 ← 封装层 ← 插件根导出层；平台后端只依赖纯逻辑层。
- 纯逻辑层 `<domain>.tess` 只含平台无关逻辑（布局常量、错误消息构造与判定、结果码映射、原生内存/UTF-8 工具），**不声明 `extern`**。
- `win.tess` / `posix.tess` 公开 API 签名与语义完全一致，二者互不依赖。
- 封装层负责参数校验、句柄校验、错误类别与资源生命周期；导出层只做 FFI 适配与扁平化转发。
- 导出层 `pub fn` 集合 ↔ `tess.toml` `[lib.exports]` **一一对应**（双向一致，增删须同步）。

## 三、清单级依赖声明（目标 `tess.toml`）

```toml
[package]
name = "tess_sqlite"
version = "0.1.0"

[lib]
kind = "cdylib"
root = "src/sqlite/tess.sqlite.tess"
abi = "c"
abi-version = 1

[lib.exports]
# 每个根模块 pub fn 一项，键名与函数名一致，symbol = "tess_sqlite_<fn>"

[build]
plugin-mode = "static"

[plugins.tess_sqlite]
tlb = "dist/tess.sqlite.0.1.0.tlb"
```

示例工程 `examples/tess.toml` 依赖：

```toml
[package]
name = "tess_sqlite_examples"

[build]
plugin-mode = "static"

[plugins.tess_sqlite]
tlb = "libs/tess.sqlite.0.1.0.tlb"
```

- `[plugins.<alias>].tlb` 路径相对清单目录且不得含 `..`。
- v0.6.7 起 `[plugins.*]` 的 `path` 字段已移除（报 `E9004`），改用 `source` 或 `tlb`。
- 宿主清单与仓库清单的依赖声明需保持一致。

## 四、依赖引入顺序建议

1. 工具链与运行时（已就绪，`tessc 0.6.29.0`）。
2. `VERSION` → `tess.toml` → `build.ps1`（骨架）。
3. 纯逻辑层 → 逻辑测试（无平台依赖，最先可测）。
4. 平台后端（SQLite 系统库绑定）→ 后端测试。
5. 封装层 → 导出层 → `[lib.exports]` 同步 → 插件冒烟。
6. 示例工程（依赖已构建的 `.tlb` 放入 `examples/libs/`）。
