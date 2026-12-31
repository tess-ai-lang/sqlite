# Tess.Sqlite

**Tess.Sqlite** — Tess 语言的 SQLite 数据库 L2 插件（`tess_sqlite`，产物 `tess.sqlite.<version>.tlb`），
为其他 Tess 项目提供 SQLite 数据库支持。与参考工程 [Tess.Http](https://github.com/tess-ai-lang/http) 与
[Tess.Net](https://github.com/tess-ai-lang/net) 同族的仓库/插件约定。

- 语言 / 工具链：Tess v0.6.29（`tessc 0.6.29.0`）
- 目标平台：Windows x86-64（`winsqlite3.dll`）、Linux x86-64（`libsqlite3.so.0`）
- 版本：`0.1.0`

## 能力清单

- **连接**：`open` / `open_memory` / `open_with_flags` / `open_read_only` / `close`、`exec`、`busy_timeout`、
  `changes` / `total_changes` / `last_insert_rowid`、`is_autocommit`、`error_message` / `error_code`。
- **语句**：`prepare` / `finalize` / `reset` / `clear_bindings`，绑定 `bind_int` / `bind_double` / `bind_text` /
  `bind_blob` / `bind_null`，`step` / `execute`。
- **列读取**：`column_count` / `column_type` / `column_name` / `column_int` / `column_double` / `column_text` /
  `column_text_any` / `column_bytes` / `column_is_null`。
- **事务**：`tx_begin` / `tx_begin_immediate` / `tx_commit` / `tx_rollback` / `tx_savepoint` /
  `tx_rollback_to` / `tx_release` / `valid_savepoint_name`。
- **错误分类**：统一 `{kind}: {detail}`，`is_error_kind` 与 `is_closed` / `is_invalid_argument` /
  `is_constraint` / `is_busy` / `is_locked` / `is_read_only` / `is_io` / `is_full` / `is_out_of_memory` /
  `is_sqlite` 谓词。
- **工具**：`string_to_bytes` / `bytes_to_string`、`libversion` / `libversion_number`。

## 设计边界与已知限制

- **单线程同步调用**：Tess 运行时为单线程边界；所有 API 同步阻塞，不提供异步或连接池。
- **句柄是原生控制块指针（`Int`）**：连接与语句句柄由插件在原生堆上分配（`HeapAlloc` / `malloc`），
  必须显式 `close` / `finalize` 释放。**句柄关闭后控制块被释放，任何再用都得到 `closed:` 错误**（不得重放）。
- **句柄类型不匹配**：把连接句柄传给语句函数（或反之）得到 `invalid argument: invalid handle`。
- **`bind_double` 的精度与列类型**（工具链限制，见下）：`bind_double` 通过 `sqlite3_bind_text` 传十进制文本
  （`format("{}", value)`，约 15 位有效数字）。REAL / NUMERIC 列由 SQLite 列亲和性转为 real；
  无类型列会存为 TEXT。**不保证位级 round-trip**；需要精确 REAL 时，请在 SQL 中直接写浮点字面量。
- **结果集按列读取**：插件不提供 `row` 对象/`Result<[UInt8], Error>` 导出；列数据逐列读取（`column_text` 得
  `String`、BLOB 只提供 `column_bytes` 长度，不导出字节数组）。
- **错误类别按结果码低 8 位映射**：`kind_of_code` 将 SQLite 扩展码（如 `SQLITE_CONSTRAINT_UNIQUE`）按低 8 位
  归类，可能与最贴近的类别不一致；`is_<kind>` 谓词与错误消息前缀一致。
- **无 `exec` 结果集**：`exec` 只执行、不返回行；查询请用 `prepare` + `step` + `column_*`。

### 工具链限制：extern fn 混合参数的寄存器分配

`tessc 0.6.29` 在生成 `extern fn` 调用时按**类型分别计数**分配寄存器（float 从 `XMM0` 起、整数从 `RCX` 起），
而 Microsoft x64 ABI 要求**按参数位置**分配（第 1 参 `RCX/XMM0`，第 2 参 `RDX/XMM1`，…）。因此
`sqlite3_bind_double(stmt, index, value)`（`(Int, Int, Float64)`）直接调用会把 `value` 传错寄存器。
本插件改由 `sqlite3_bind_text` 传十进制文本实现 `bind_double`（见上）；其余 SQLite 绑定参数全是 `Int`，
不受影响。

## 目录结构

```text
.
├── VERSION                     # 0.1.0（与 tess.toml、package_version 一致）
├── tess.toml                   # L2 插件清单（[package] / [lib] / [lib.exports] / [build] / [plugins.tess_sqlite]）
├── build.ps1                   # 打包脚本：dist/tess.sqlite.<version>.tlb
├── README.md
├── CLAUDE.md
├── LICENSE
├── doc/                        # 语言手册与项目规范（只读）
├── src/sqlite/
│   ├── tess.sqlite.tess        # 插件根模块 / 扁平导出层（[lib] root）
│   ├── sqlite.tess             # 纯逻辑层（无 extern）：结果码、错误消息、内存/UTF-8 工具
│   ├── db.tess                 # 连接封装层（连接控制块、open/close/exec/...）
│   ├── stmt.tess               # 语句封装层（prepare/绑定/步进/列读取）
│   ├── tx.tess                 # 事务封装层（BEGIN/COMMIT/ROLLBACK/SAVEPOINT）
│   ├── win.tess                # Windows 后端（winsqlite3.dll + kernel32）
│   └── posix.tess              # POSIX 后端（libsqlite3.so.0 + libc）
├── tests/
│   ├── sqlite_logic_test.tess      # 纯逻辑层单元测试（tessc test）
│   ├── sqlite_backend_test.tess    # 封装层 + 宿主后端实测（tessc test）
│   └── sqlite_plugin_smoke.tess    # 插件导出层冒烟（tessc run，覆盖全部导出）
├── examples/                   # 独立示例工程（tess.toml / build.ps1 / src/main.tess / README.md / libs / dist）
├── dist/                       # 构建产物（不入库）
├── output/                     # 临时校验输出（不入库）
└── libs/                       # 外部依赖 .tlb（本项目无外部插件依赖）
```

分层单向无环：纯逻辑层 ← 控制块/句柄层 ← 封装层 ← 导出层；平台后端只依赖纯逻辑层。

## 宿主接入

`tess.toml`：

```toml
[package]
name = "my_app"
version = "0.1.0"

[build]
plugin-mode = "static"

[plugins.tess_sqlite]
tlb = "libs/tess.sqlite.0.1.0.tlb"
```

宿主源码：

```tess
import plugin::tess_sqlite;

fn expect_int(r: Result<Int, Error>) -> Int {
    match (r) {
        case ok(v) => {
            return v;
        }
        case err(e) => {
            panic(e.message);
            return 0;
        }
    }
}

fn main() -> Unit {
    let db = expect_int(tess_sqlite::open_memory());
    let sql = "CREATE TABLE t (id INTEGER PRIMARY KEY, name TEXT)";
    let exec = tess_sqlite::exec(db, &sql);
    let ins = "INSERT INTO t (name) VALUES (?)";
    let st = expect_int(tess_sqlite::prepare(db, &ins));
    let name = "hello";
    let bind = tess_sqlite::bind_text(st, 1, &name);
    let changed = expect_int(tess_sqlite::execute(st));
    let fin = tess_sqlite::finalize(st);
    let close = tess_sqlite::close(db);
    print(format("changes={}", changed));
    return;
}
```

- `.tlb` 路径相对清单目录且不得含 `..`。
- 数值工具（`package_name` / 版本 / `libversion` 等）在宿主侧类型为 `Result<T, Error>`，用 `match` 或 `?` 解包。

## 构建

```bash
powershell -File build.ps1                              # Windows 后端 -> dist/tess.sqlite.0.1.0.tlb
powershell -File build.ps1 -Platform posix              # POSIX 后端（在临时目录用 posix.tess 替换 win.tess）
powershell -File build.ps1 -OutputDir examples/libs      # 供示例工程引用
```

参数：`-SourceDir`（默认 `src/sqlite`）、`-OutputDir`（默认 `dist`）、`-Platform win|posix`（默认宿主平台）。

### 平台与语义说明

- **Windows**：绑定 `winsqlite3.dll`（Windows 10+ 系统自带，导出 `sqlite3_*`）；内存用 `kernel32` 的
  `GetProcessHeap` / `HeapAlloc` / `HeapFree`。
- **POSIX**：绑定 `libsqlite3.so.0`；内存用 libc `malloc` / `free`。POSIX 构建在临时暂存目录把 `posix.tess`
  复制为 `win.tess` 并把根模块 `return "win-x64";` 替换为 `return "posix-x64";`，不在仓库维护重复后端。
- **时间/超时参数约定**：`busy_timeout(handle, timeout_ms)` 中 `timeout_ms < 0` 按 `0`（立即返回）处理。
- **`open_with_flags`**：`flags` 取 SQLite `SQLITE_OPEN_*` 常量组合（`1` 只读、`2` 读写、`4` 创建、`64` URI、
  `128` 内存、`65536` 全互斥）；`0` 走 `sqlite3_open`（默认读写创建）。

## 测试与示例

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

## 导出 API 一览（60 个）

### 元数据

| 签名 | 说明 |
| --- | --- |
| `package_name() -> String` | 包名（宿主侧 `Result<String, Error>`）：`tess.sqlite` |
| `package_version() -> String` | 与 `VERSION` 一致的版本 |
| `package_platform() -> String` | `win-x64` / `posix-x64` |
| `libversion() -> String` | SQLite 库版本字符串（如 `3.53.4`） |
| `libversion_number() -> Int` | SQLite 库版本号（如 `3053004`） |
| `default_busy_timeout_ms() -> Int` | 默认忙等待超时：`5000` |

### 错误判定

| 签名 | 说明 |
| --- | --- |
| `is_error_kind(message: &String, kind: &String) -> Bool` | 消息是否以 `{kind}: ` 开头 |
| `is_closed` | `closed: ` 前缀 |
| `is_invalid_argument` | `invalid argument: ` 前缀 |
| `is_constraint` | `constraint: ` 前缀（UNIQUE / NOT NULL / FOREIGN KEY / CHECK） |
| `is_busy` / `is_locked` | 数据库忙 / 被锁 |
| `is_read_only` | 只读数据库 |
| `is_io` / `is_full` | IO 错误 / 磁盘满 |
| `is_out_of_memory` | 内存不足 |
| `is_sqlite` | 通用 SQLite 错误 |

### 字符串/字节工具

| 签名 | 说明 |
| --- | --- |
| `string_to_bytes(text: &String) -> [UInt8]` | UTF-8 字节展开 |
| `bytes_to_string(data: &[UInt8]) -> String` | UTF-8 解码（非法序列替换 U+FFFD） |

### 连接

| 签名 | 说明 |
| --- | --- |
| `open(path: &String) -> Result<Int, Error>` | 默认读写创建打开；返回连接句柄 |
| `open_memory() -> Result<Int, Error>` | 打开 `:memory:` 数据库 |
| `open_with_flags(path: &String, open_flags: Int) -> Result<Int, Error>` | 按 `SQLITE_OPEN_*` 组合打开 |
| `open_read_only(path: &String) -> Result<Int, Error>` | 只读打开（`OPEN_READONLY`） |
| `close(handle: Int) -> Result<Unit, Error>` | 关闭并释放控制块；重复关闭 `closed:` |
| `exec(handle: Int, sql: &String) -> Result<Unit, Error>` | 执行无结果集 SQL（空 SQL 为 `invalid argument`） |
| `busy_timeout(handle: Int, timeout_ms: Int) -> Result<Unit, Error>` | 设置忙等待超时（`< 0` 按 0） |
| `changes(handle: Int) -> Result<Int, Error>` | 最近一次修改行数 |
| `total_changes(handle: Int) -> Result<Int, Error>` | 连接生命周期总修改行数 |
| `last_insert_rowid(handle: Int) -> Result<Int, Error>` | 最近插入 rowid |
| `is_autocommit(handle: Int) -> Result<Bool, Error>` | 是否自动提交（不在事务） |
| `error_message(handle: Int) -> Result<String, Error>` | 最近错误消息 |
| `error_code(handle: Int) -> Result<Int, Error>` | 最近错误主结果码 |

### 语句

| 签名 | 说明 |
| --- | --- |
| `prepare(handle: Int, sql: &String) -> Result<Int, Error>` | 准备语句，返回语句句柄 |
| `finalize(handle: Int) -> Result<Unit, Error>` | 终结语句并释放控制块 |
| `reset(handle: Int) -> Result<Unit, Error>` | 复位语句（保留绑定） |
| `clear_bindings(handle: Int) -> Result<Unit, Error>` | 清除绑定 |
| `bind_int(handle: Int, index: Int, value: Int) -> Result<Unit, Error>` | 绑定整数（下标从 1 起） |
| `bind_double(handle: Int, index: Int, value: Float64) -> Result<Unit, Error>` | 绑定浮点（十进制文本途径，见限制） |
| `bind_text(handle: Int, index: Int, text: &String) -> Result<Unit, Error>` | 绑定文本 |
| `bind_blob(handle: Int, index: Int, data: &[UInt8]) -> Result<Unit, Error>` | 绑定 BLOB |
| `bind_null(handle: Int, index: Int) -> Result<Unit, Error>` | 绑定 NULL |
| `step(handle: Int) -> Result<Bool, Error>` | `true` 有行可读，`false` 结束 |
| `execute(handle: Int) -> Result<Int, Error>` | 执行到结束，返回修改行数 |

### 列读取

| 签名 | 说明 |
| --- | --- |
| `column_count(handle: Int) -> Result<Int, Error>` | 结果列数 |
| `column_type(handle: Int, col: Int) -> Result<Int, Error>` | 列类型（1 INTEGER / 2 FLOAT / 3 TEXT / 4 BLOB / 5 NULL） |
| `column_name(handle: Int, col: Int) -> Result<String, Error>` | 列名 |
| `column_int(handle: Int, col: Int) -> Result<Int, Error>` | 列整数 |
| `column_double(handle: Int, col: Int) -> Result<Float64, Error>` | 列浮点 |
| `column_text(handle: Int, col: Int) -> Result<String, Error>` | 列文本（NULL 返回空串） |
| `column_text_any(handle: Int, col: Int) -> Result<String, Error>` | 列文本化（INTEGER/FLOAT/TEXT，NULL 空串） |
| `column_bytes(handle: Int, col: Int) -> Result<Int, Error>` | 列 BLOB 字节长度（NULL 0） |
| `column_is_null(handle: Int, col: Int) -> Result<Bool, Error>` | 列是否 NULL |

### 事务

| 签名 | 说明 |
| --- | --- |
| `tx_begin(handle: Int) -> Result<Unit, Error>` | `BEGIN` |
| `tx_begin_immediate(handle: Int) -> Result<Unit, Error>` | `BEGIN IMMEDIATE` |
| `tx_commit(handle: Int) -> Result<Unit, Error>` | `COMMIT` |
| `tx_rollback(handle: Int) -> Result<Unit, Error>` | `ROLLBACK` |
| `tx_savepoint(handle: Int, name: &String) -> Result<Unit, Error>` | `SAVEPOINT name` |
| `tx_rollback_to(handle: Int, name: &String) -> Result<Unit, Error>` | `ROLLBACK TO name` |
| `tx_release(handle: Int, name: &String) -> Result<Unit, Error>` | `RELEASE name` |
| `valid_savepoint_name(name: &String) -> Bool` | 保存点名字合法（非空、仅 ASCII 字母/数字/下划线） |

## 许可证

见 `LICENSE`。
