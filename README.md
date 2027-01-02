# cauc-v6switch · CAUC IPv6 Switch

> 在 CAUC 校园网一键切换 IPv6-only：关闭 IPv4、配置 DNS64，让流量走 IPv6 出入。

[![Platform](https://img.shields.io/badge/platform-Windows%2010%2F11-blue)](#快速开始)
[![Stack](https://img.shields.io/badge/stack-C%2B%2B17%20%2F%20Python%203.11%2B-blue)](#快速开始)
[![License](https://img.shields.io/badge/license-GPL--3.0-lightgrey)](./LICENSE)
[![GitHub](https://img.shields.io/badge/github-Adrts%2Fcauc--v6switch-181717)](https://github.com/Adrts/cauc-v6switch)

> **请插网线使用，连学校 WiFi 会被强制踢下线。**

cauc-v6switch 是面向 CAUC（中国民航大学）校园网的 Windows 桌面工具。

它通过关闭所选网络连接的 IPv4 绑定、配置带 NAT64 的 DNS64 服务器，让网络数据走 IPv6 出入，以规避国内高校对 IPv4 流量的计费。IPv4 资源经公共 NAT64/DNS64 服务访问。

手动完成这套操作，需要分别修改网络连接的协议绑定与 DNS，步骤繁琐且难以还原。本工具把「先设 DNS64、再关 IPv4」固化为一次点击，并提供一键重置恢复默认网络配置。

## 特性

| 特性 | 说明 |
| --- | --- |
| 一键切换 | 先写入 IPv6 DNS64，再关闭 IPv4 绑定，切换期间保持解析可用。 |
| 一键重置 | 恢复 IPv4 绑定开启，IPv6 / IPv4 DNS 恢复自动获取（非快照还原）。 |
| 状态与适配器 | 展示连接状态、IP 摘要与网络模式；虚拟适配器默认隐藏，可勾选显示。 |
| DNS64 配置 | 程序同目录的 `config.yaml` 定义 DNS64 地址，首次运行自动生成。 |
| 启动自检 | 启动时请求管理员权限；GUI 检测 IPv6 外网连通性，不通时提示并退出。 |
| 操作防呆 | 切换 / 重置前二次确认；执行前核对接口索引与连接名，防止误操作。 |
| C ABI 分层 | `v6core.dll` 导出 C ABI，应用层以 Python + Tkinter + ctypes 调用。 |

## 快速开始

### 环境要求

- Windows 10 / 11，管理员权限（启动时自动触发一次 UAC 提权）。
- CAUC 校园网环境，所选连接具备覆盖 `64:ff9b::/96` 的 IPv6 默认路由。
- 可用 `route print -6` 确认默认路由；不满足时切换后 IPv4 资源无法访问。
- 源码构建需要 GNU Make、`clang++`（mingw-w64 UCRT）与 Python 3.11+。
- 默认使用 PATH 中的 `clang++.exe`，可用 `make CXX=...` 覆盖。

### 构建

```powershell
git clone https://github.com/Adrts/cauc-v6switch.git
cd cauc-v6switch
make
```

`make` 会依次安装依赖、编译 DLL 并打包，产物位于 `dist/v6switch/`。

分发时需整体复制该目录；`config.yaml` 首次运行时生成在程序同目录。

常用目标：

| 目标 | 作用 |
| --- | --- |
| `make dll` | 仅编译 DLL |
| `make package` | 仅打包 |
| `make compile-db` | 生成 clangd 编译数据库 |
| `make clean` / `make distclean` | 清理产物 / 连虚拟环境一并清理 |

### 运行

双击 `dist/v6switch/v6switch.exe` 启动图形界面。开发期也可在仓库根目录执行：

```powershell
make dll
app\.venv\Scripts\python -m v6switch
```

## 使用

1. 启动程序并确认 UAC 提权；自检探测 `2400:3200::1` 不通时会提示并退出。
2. 在「网络连接」列表中选择目标连接（默认选中首个已连接的非虚拟适配器）。
3. 可勾选「显示虚拟适配器」或点击「刷新」重新罗列。
4. 在「当前状态」面板查看模式、IPv4 / IPv6 地址与 DNS。
5. 点击「切换 IPv6-only」或「重置」，在二次确认框中确认。
6. 完成后列表自动刷新，底部状态栏显示执行结果；已是 IPv6-only 时确认框会额外提示。

开发期另提供不随包分发的 CLI，与 GUI 共用 `core_ops` 编排，启动时同样自检提权：

```powershell
app\.venv\Scripts\python -m v6switch.cli list
app\.venv\Scripts\python -m v6switch.cli set-ipv4 12 off
app\.venv\Scripts\python -m v6switch.cli set-dns 12
app\.venv\Scripts\python -m v6switch.cli reset 12
app\.venv\Scripts\python -m v6switch.cli presets
```

不带参数运行会进入交互菜单（罗列 / 切换 IPv6-only / 重置 / 退出）。

`if_index` 来自 `list` 输出；`set-ipv4`、`set-dns` 为单步调试命令，`reset` 会先做目标校验。

## 配置

`config.yaml` 与程序本体同目录（源码运行为 `app/config.yaml`，打包运行为 exe 所在目录），首次运行自动生成默认配置：

```yaml
# DNS64 服务器列表
# 规则：按序写入 v6_set_ipv6_dns；行首加 # 即停用该地址；
# 未注释行数 = 实际写入数量 count（按文件顺序取前 10 条，超出部分忽略）
dns64:
  - 2a00:1098:2b::1         # nat64.net Amsterdam
  - 2a00:1098:2c::1         # nat64.net London
  - 2a01:4f8:c2c:123f::1    # nat64.net Nuremberg
  # - 2a01:4ff:f0:9876::1   # nat64.net Ashburn
  # - 2a01:4f9:c010:3f02::1 # nat64.net Helsinki
  # - 2001:67c:2b0::4       # Trex Tampere
  # - 2001:67c:2b0::6       # Trex Tampere
  # - 2001:67c:2960::64     # level66 Germany
  # - 2001:67c:2960::6464   # level66 Germany
```

- 顺序即写入顺序；行首加 `#` 停用；最多启用前 10 条合法 IPv6 地址。
- 配置非法或无可用地址时，界面标红并拒绝切换；每次切换前会重新读取配置。
- GUI 不提供地址编辑，请直接编辑文件；操作完成后会自动重新读取预览。

## 目录结构

```text
cauc-v6switch/
├── Makefile                 # 构建、打包与编译数据库
├── v6core/
│   ├── include/v6core.h     # C ABI 契约（单一真源）
│   └── src/                 # DLL 实现：adapter / ipv4 / dns / reset + util
├── app/
│   ├── run.py               # PyInstaller 打包入口
│   ├── pyproject.toml
│   └── v6switch/
│       ├── gui.py           # Tkinter 界面
│       ├── cli.py           # 开发期 CLI
│       ├── core_ops.py      # 切换 / 重置编排（身份校验 + 顺序铁律）
│       ├── presets.py       # config.yaml 读写
│       ├── connectivity.py  # 启动 IPv6 外网连通性自检
│       ├── admin.py         # 提权检测与 runas 重启
│       └── bindings/v6core.py  # ctypes 绑定封装
├── tests/python/            # pytest 用例
├── tools/                   # compile_commands 生成、onedir 同步
└── docs/design.md           # 设计文档
```

## 开发与测试

```powershell
# 需先执行 make（含依赖安装与 DLL 编译）
app\.venv\Scripts\python -m pytest tests/python
```

- 自动化用例覆盖绑定封装、切换编排、配置解析、连通性检测、提权与 GUI 线程模型。
- 真实 DLL 用例在缺少 `dist/v6switch/v6core.dll` 时自动跳过。
- 涉及真实网络配置变更的操作不进入自动化，按设计文档 §8 在真机人工验收。
- 架构、C ABI 契约与验收细节见 [docs/design.md](docs/design.md)。

## 常见问题

| 问题 | 解答 |
| --- | --- |
| 切换后 IPv4 资源无法访问？ | 确认 IPv6 有覆盖 `64:ff9b::/96` 的默认路由（`route print -6`），且 DNS64 节点可达。 |
| 切换中途失败怎么办？ | 若 DNS64 已写入但关闭 IPv4 失败，程序会提示；可执行「重置」恢复默认配置。 |
| IPv6 外网不可达时如何恢复？ | GUI 自检会拦截并退出；可在 Windows 网络设置中手工恢复 IPv4 绑定与 DNS。 |
| 为什么只有部分连接受影响？ | 工具仅作用于选定的单个网络连接，其他适配器（如 WLAN）的 IPv4 不受影响。 |
| 重置能还原原来的静态 DNS 吗？ | 不能。重置是恢复自动获取（DHCP / RA），不是快照还原。 |

## 许可证

本项目基于 GPL-3.0 许可发布，详见 [LICENSE](LICENSE)。

## AI 使用声明

本仓库的源码与文档由 AI 辅助生成，作者做体验式审核：只保证功能正常，不保证代码合理性。AI 生成内容仍可能有疏漏，使用前请自行评估。

机器可读：`# SPDX-AI-Disclosure: ai-generated`
