# 执行计划（ExecutionSpecs）—— Tess.Sqlite

> 项目：Tess.Sqlite（项目 ID: 27） · 定位：Tess 语言 SQLite 数据库 L2 插件（`tess_sqlite`）
> 依据：`doc/Tess项目规范.md`、`doc/Tess开发手册-v0.6.29.md`，本机工具链 `tessc 0.6.29.0 (M0-M17 toolchain)`
> 当前状态：**仓库骨架阶段**，仅有 `README.md`、`LICENSE`、`.gitignore`、`doc/`、`.agents/skills/`，无任何实现代码。

---

## 一、技术栈

| 项 | 内容 |
| --- | --- |
| 语言 | Tess v0.6.29（以本机 `tessc --version` 为准） |
| 工具链 | `tessc`（check / build / run / test / fmt / doc），配套 `tessc-link`、`tessc-res`、`tessc-objdump` |
| 运行时 | Tess runtime 归档（`tessrt.lib` / `libtessrt.a`），由发行包注入 `TESS_RUNTIME_DIR`、`TESS_RUNTIME_ARCHIVE`、`TESS_LINK`、`TESS_STDLIB` 环境变量 |
| 目标平台 | Windows x64、Linux x64（双后端 `win.tess` / `posix.tess`） |
| 构建脚本 | PowerShell `build.ps1`（仓库根 + `examples/build.ps1`） |
| 产物 | `dist/tess.sqlite.<version>.tlb`（L2 插件）、`examples/dist/tess_sqlite_examples.exe` |
| 外部原生库 | SQLite：Windows 侧 `sqlite3.dll`，POSIX 侧 `libsqlite3.so.0` |

## 二、命名与元数据契约（必须先固定）

| 项 | 取值 |
| --- | --- |
| `[package].name` / 插件别名 | `tess_sqlite`（下划线） |
| 产物文件名 | `tess.sqlite.<version>.tlb`（点分隔） |
| 源码目录 | `src/sqlite/` |
| 根模块 / `.tlb` 入口 | `src/sqlite/tess.sqlite.tess` |
| 导出符号 | `tess_sqlite_<fn>` |
| `package_name()` / `package_version()` / `package_platform()` | `tess.sqlite` / 与 `VERSION`、`tess.toml` 一致 / `win-x64` 或 `posix-x64` |
| 测试文件 | `tests/sqlite_logic_test.tess`、`tests/sqlite_backend_test.tess`、`tests/sqlite_plugin_smoke.tess` |
| 示例包名 | `tess_sqlite_examples` |

## 三、实施步骤（建议顺序）

### 阶段 0：仓库骨架（无实现）

1. 新建 `VERSION`（初始 `0.1.0`）。
2. 新建 `tess.toml`：`[package]`、`[lib]`（`kind = "cdylib"`、`root = "src/sqlite/tess.sqlite.tess"`、`abi = "c"`、`abi-version = 1`）、`[lib.exports]`（与根模块 `pub fn` 一一对应）、`[build] plugin-mode = "static"`、`[plugins.tess_sqlite] tlb = "dist/tess.sqlite.0.1.0.tlb"`。
3. 新建 `build.ps1`：参数 `-SourceDir`（默认 `src/sqlite`）、`-OutputDir`（默认 `dist`）、`-Platform`（`win|posix`，默认宿主平台）；从 `tess.toml` 读版本生成产物名；每步回显 `> ...`，失败即 `throw`；写文件统一 UTF-8 无 BOM；POSIX 路径在系统临时目录暂存并 `finally` 清理，**不得写入仓库**。
4. 完善 `README.md`（项目定位、能力清单、设计边界与已知限制、目录结构、构建、宿主接入、测试与示例命令、完整导出 API 表、平台与语义说明）。

### 阶段 1：纯逻辑层（可先测）

5. `src/sqlite/sqlite.tess`：**不含 `extern`**，只做平台无关逻辑 —— 结果码（`SQLITE_OK` 等）映射、错误消息构造 `{kind}: {detail}`、`is_<kind>` 谓词、原生内存/UTF-8 工具、布局常量不变量。
6. `tests/sqlite_logic_test.tess`：`tessc test`，直接 `import "../src/sqlite/sqlite.tess"`，覆盖错误消息/谓词、结果码映射、字符串/字节工具、布局常量不变量。

### 阶段 2：平台后端

7. `src/sqlite/win.tess`（`extern "sqlite3.dll" fn ...`）与 `src/sqlite/posix.tess`（`extern "libsqlite3.so.0" fn ...`），**公开 API 签名与语义完全一致**；所有系统调用只能在 `unsafe { ... }` 内；签名仅允许 `Int` / `Float64`（返回可为 `Unit`），不可变参、不可传回调/String/结构体。
8. 源码默认 `import "win.tess" as backend;`；POSIX 构建在暂存目录用 `posix.tess` 覆盖 `win.tess` 并替换根模块平台字面量 `return "win-x64";` → `return "posix-x64";`。
9. `tests/sqlite_backend_test.tess`：`tessc test`，覆盖全部公开 API 正向行为、边界参数、错误类别、句柄关闭/类型不匹配检测，以及真实 OS 行为（打开内存数据库、建表、增删改查、关闭）。

### 阶段 3：封装层与导出层

10. 封装层按职责拆分（如 `db.tess` 连接句柄、`stmt.tess` 语句/绑定、`row.tess` 结果读取、`tx.tess` 事务），统一做参数校验、句柄校验、错误类别与资源生命周期。
11. `src/sqlite/tess.sqlite.tess`：插件根导出层与扁平导出；导出函数只用 FFI 安全类型（`&String`、`&[UInt8]`、`String`、`[UInt8]`、`Int`、`Bool`、`Unit`、`Result<String|Int|Unit|Bool, Error>`）；`&String` / `&[UInt8]` 先复制为本地值再下传；参数名不得与函数名相同；`pub fn` 集合与 `tess.toml` `[lib.exports]` 一一对应。
12. `tests/sqlite_plugin_smoke.tess`：`tessc run`（`tessc test` 不加载宿主插件清单），`import plugin::tess_sqlite;`，覆盖根模块全部导出（含元数据、错误判定、各功能成功与错误路径），成功打印 `sqlite plugin smoke: ok`。

### 阶段 4：示例工程

13. `examples/tess.toml`（`[package].name = "tess_sqlite_examples"`、`[build] plugin-mode = "static"`、`[plugins.tess_sqlite] tlb = "libs/tess.sqlite.0.1.0.tlb"`）、`examples/build.ps1`、`examples/src/main.tess`（`std::cli::args()` 子命令切换 + `demo` 全量自检输出 `sqlite: ok`）、`examples/README.md`（子命令表、结构、`.tlb` 准备、构建、运行、预期输出）。
14. `.tlb` 准备：`powershell -File build.ps1 -OutputDir examples/libs && powershell -File examples/build.ps1`。

### 阶段 5：验证闭环（每次改动后按序执行）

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

- 退出码：`0` 成功；`1` 编译错误 / 测试失败；`2` 参数、IO 或工具链错误。
- 按稳定错误码（`E1xxx`–`E9xxx`、`R1xxx`）修复，不靠猜测；`tessc check` 在 `tess.toml` 引用尚未生成的 `.tlb` 时报 `E9007`，先构建或用暂存清单校验。
- `tessc build` / `run` 只接受单个文件；`check` / `test` / `fmt` / `doc` 接受文件或目录。
- 工具链仅在宿主目标上支持 `run` / `test` / `build --lib` / 插件桥接；跨 OS 仅 `build --target`。

## 四、提交计划

- 直接在当前分支 `main` 提交，**不自行创建分支**；仅在用户要求时提交。
- 提交信息用清晰英文祈使句标题（如 `Implement Tess.Sqlite L2 plugin`），正文用条目说明改动范围，末尾保留 AI 协作署名行。
- 提交前先过一遍阶段 5 自检，并确认 `git status --short --untracked-files=all` 中没有构建产物与敏感文件。
