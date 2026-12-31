# 注意事项（ExecutionNotes）—— Tess.Sqlite

> 项目：Tess.Sqlite（项目 ID: 27）
> 依据：`doc/Tess项目规范.md` §1.10 / §2、`doc/Tess开发手册-v0.6.29.md`

---

## 一、Tess 语言与工具链坑点

- 语句必须以 `;` 结尾；块语句 `if` / `while` / `match` 的 `}` 之后**不加** `;`；`unsafe { ... };` **要加** `;`。
- 条件必须加括号；函数必须有显式 `return`；空块 `{ }` 非法。
- `where` 是保留字（泛型约束），不能用作变量名。
- **没有 `format!(...)`**，用 `format(...)`。
- 无隐式类型转换；`&T` 只能用于函数参数且只能借用局部变量，字面量需先绑定局部变量。
- 无函数指针 / 闭包；`extern fn` 参数只支持 `Int` / `Float64`（返回可为 `Unit`），不可变参、不可传回调/String/结构体。
- 若以「原生函数地址 + Int 参数」回调操作系统：Tess 运行时是单线程边界，**工作线程上不得执行 Tess 代码或触发 Tess 内存分配**。
- 跨模块 `pub const` 直接参与二元比较可能触发 MIR `E4008`：先绑定带类型的局部变量 `let x: Int = pure::CONST;` 再比较。
- 避免「两个编译期常量做二元运算」（如 `CONST_A | CONST_B`），改用单一常量或带类型局部变量。
- 诊断按稳定错误码（`E1xxx`–`E9xxx`、`R1xxx`）修复，不靠猜测。
- `tessc check` 在 `tess.toml` 引用尚未生成的 `.tlb` 时会报 `E9007`：先构建，或使用暂存清单校验。
- `tessc fmt` 的输出即唯一规范格式；`check` / `test` / `fmt` / `doc` 接受文件或目录，`build` / `run` 只接受单个文件。
- 退出码：`0` 成功，`1` 编译错误 / 测试失败，`2` 参数、IO 或工具链错误。
- `run` / `test` / `build --lib` 与插件桥接仅支持宿主目标，非宿主目标报 `E4020`。
- 本机工具链版本：`tessc 0.6.29.0 (M0-M17 toolchain)`；`--plugin-mode=dynamic|static` 自 v0.6.22 起对独立插件库均可用。

## 二、平台后端（SQLite 绑定相关）

- Windows 侧 `Interlocked*` 在 kernel32 / ntdll / kernelbase 均未导出，不要声明。
- POSIX 侧 `memset` 是 `unsafe` 内建，不可再 `extern fn memset`。
- 系统库通过 `extern "sqlite3.dll" fn ...` / `extern "libsqlite3.so.0" fn ...` 声明，**只能在 `unsafe { ... }` 内调用**。
- 双后端（`win.tess` / `posix.tess`）必须保持**完全一致的公开 API 签名与语义**；源码默认 `import "win.tess" as backend;`，POSIX 构建在暂存目录替换，仓库不维护重复后端副本。
- 平台后端只依赖纯逻辑层；纯逻辑层不得出现 `extern`。
- 平台字面量 `return "win-x64";` 由 POSIX 构建脚本替换为 `return "posix-x64";` —— 该行写法不要改动。
- 插件导出层 `tessc build --plugin-mode=dynamic` 的输入路径须与清单 `[lib] root` / `[plugins.<alias>].source` 匹配。

## 三、清单与命名一致性

- `[lib.exports]` 必须**完整覆盖**根模块 `pub fn`（增删函数时同步维护），键名与函数名一致。
- `[plugins.<alias>].tlb` 路径相对清单目录且**不得含 `..`**。
- v0.6.7 起 `[plugins.*]` 已移除 `path` 字段（出现报 `E9004`），改用 `source` 或 `tlb`。
- 依赖其他插件时用 `[plugins.<dep>]` + `tlb` + `export = "static"`，`.tlb` 放仓库 `libs/`，宿主清单与仓库清单的依赖声明需保持一致。
- `VERSION`、`tess.toml` `[package].version`、根模块 `package_version()` 三处必须一致。
- 根模块 `package_name()` 用点分隔 `tess.sqlite`，而包名/别名用下划线 `tess_sqlite`，产物名用点分隔 `tess.sqlite.<version>.tlb` —— 三者易混淆，勿统一成同一种分隔符。

## 四、FFI 导出层约束

- 导出函数只用 FFI 安全类型：`&String`、`&[UInt8]`、`String`、`[UInt8]`、`Int`、`Bool`、`Unit`、`Result<String|Int|Unit|Bool, Error>`。
- **`Result<[UInt8], Error>` 与结构体 / 枚举不可导出**。
- `&String` / `&[UInt8]` 参数先复制为本地值再下传。
- 函数参数名不得与函数名相同。
- 错误消息统一 `{kind}: {detail}` 前缀，`is_<kind>` 类判定函数须与之一致；时间参数约定（如 `timeout_ms < 0` 无限等待、`0` 立即轮询）必须写进 `README.md`。

## 五、测试注意事项

- `tessc test` **不加载宿主插件清单**，插件导出层冒烟必须用 `tessc run tests/sqlite_plugin_smoke.tess`、经 `import plugin::tess_sqlite;` 完成，并覆盖根模块全部导出。
- 测试辅助函数命名 `expect_*` / `expect_err_*`；成功路径打印一行 `sqlite plugin smoke: ok`。
- 纯逻辑测试直接 `import "../src/sqlite/sqlite.tess"`，不依赖平台后端与插件清单。
- 后端测试直接用封装层源码（经默认 `win.tess` 后端），需覆盖真实 OS 行为与句柄错误路径。

## 六、构建脚本注意事项

- 脚本写文件统一 **UTF-8 无 BOM**（`New-Object System.Text.UTF8Encoding($false)`）。
- 每一步执行前打印原始命令（`> ...` 回显），任何失败立即 `throw` 终止。
- 暂存目录必须在系统临时目录并在 `finally` 中清理，**不得把暂存文件写进仓库**。
- POSIX 构建产物最后移动到输出目录；`build.ps1 -Platform posix` 需在 Linux 宿主实测才具结论性。

## 七、Git 与协作禁忌

- **除非用户明确要求，不得自行创建新分支**；提交直接落在当前分支（默认 `main`）；合入用 `git merge --ff-only` 后删分支。
- **仅在用户要求时提交**，不要自动提交或推送；提交前按文件名显式 `git add`。
- 提交信息用英文祈使句标题，末尾保留 AI 协作署名行。
- 禁止提交：`.mcp.json`（含 EAZY.RAG 鉴权令牌，**绝不提交**）、`.claude\settings.*.json`、`.vs/`、`dist/`、`examples/dist/`、`output/`、`*.exe`、`demo/**/*.exe`、`examples/*.tlb`、`examples/libs/*.tlb`。
- `.gitignore` 中 `deploy/debain/packages` 的拼写（不是 `debian`）为历史原样，保持一致，不要"修正"。
- 不要修改或删除历史文档（`doc/Tess开发手册-v0.6.29.md`、`doc/Tess项目规范.md` 等）；新增规范独立成文。
- `.agents/skills/eazy-rag-*` 与 MCP 配置属协作工具，非任务需要不得修改。
- 新增项目规范或约束变更时，同步更新 `doc/Tess项目规范.md`、`README.md` 与 `CLAUDE.md`，保持三处描述一致。
- 文档先于或随实现一并提交：新增源码目录、测试、示例时同步维护 `README.md` 的目录结构与 API 表。
- Windows 下提交时 Git 可能提示 `LF will be replaced by CRLF`（`core.autocrlf` 行为），属正常提示；仓库内 `.tess` 文件统一 UTF-8 无 BOM。
