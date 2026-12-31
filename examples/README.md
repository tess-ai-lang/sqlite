# Tess.Sqlite 示例工程

独立的 Tess 可执行示例：以静态插件模式引用预构建的 `libs/tess.sqlite.0.1.0.tlb`，演示
连接、参数化语句、列读取、事务与错误类别处理。

## 子命令

| 子命令 | 说明 | 预期输出 |
| --- | --- | --- |
| `demo` | 一次跑完全部自检（元数据 / CRUD / 事务 / 错误类别 / 关闭复用） | 末行 `sqlite: ok` |
| `version` | 打印包名、版本、平台与 SQLite 库版本 | `package : tess.sqlite` 等 |
| `crud` | 内存库建表、参数绑定写入、查询回读、`changes` / `last_insert_rowid` | `inserted changes=1 rowid=1` 等 |
| `tx` | `BEGIN` / `ROLLBACK` / `SAVEPOINT` / `COMMIT` 与最终行数 | `rows after tx=1 has_row=true` |
| `errors` | 错误类别：`invalid argument`、`constraint`、`sqlite`、`closed` | 每行 `→ {kind}: {detail}` |
| 其它 | 打印用法并以退出码 2 退出 | `usage: tess_sqlite_examples [demo\|version\|crud\|tx\|errors]` |

## 结构

```text
examples/
├── tess.toml            # 示例清单：[plugins.tess_sqlite] tlb = "libs/tess.sqlite.0.1.0.tlb"
├── build.ps1            # 构建脚本（校验 .tlb 存在，tessc build --plugin-mode=static）
├── src/main.tess        # 单入口 + 子命令切换
├── libs/                # 放置 .tlb（由仓库根 build.ps1 生成，不入库）
└── dist/                # 可执行产物（不入库）
```

## 准备 `.tlb`

在仓库根执行（把插件产物输出到示例的 `libs/`）：

```bash
powershell -File build.ps1 -OutputDir examples/libs
```

## 构建

```bash
powershell -File examples/build.ps1
```

产物：`examples/dist/tess_sqlite_examples.exe`（Linux 为无扩展名的 `tess_sqlite_examples`）。

## 运行

```bash
examples/dist/tess_sqlite_examples.exe demo
examples/dist/tess_sqlite_examples.exe version
examples/dist/tess_sqlite_examples.exe crud
examples/dist/tess_sqlite_examples.exe tx
examples/dist/tess_sqlite_examples.exe errors
```

`demo` 成功时末行输出 `sqlite: ok`，退出码 0。

## 检查 / 格式化

```bash
tessc fmt src
tessc check --diagnostics=json src
tessc fmt --check src
```
