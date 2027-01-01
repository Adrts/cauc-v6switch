"""启动阶段 IPv6 外网连通性自检（纯 Python 侧，不经 DLL）。

背景：本机拿到 IPv6 地址不代表外网可达（校园网常见：有地址但默认路由/出口异常）。
GUI 启动时先 ping 一个外部 IPv6 地址，连通才进入主界面；不通则弹窗提示后退出。

实现约定：
- 用系统 ping.exe（GetSystemDirectoryW 取绝对路径，不依赖 PATH 搜索）强制 `-6` 单次探测；
- 判定同时要求「退出码 0」与「输出含回复时延」：部分"目标不可达"回执也会返回 0，
  仅看退出码会误判为连通；
- 时延字段同时匹配英文 `time=` 与中文 `时间=`（本项目适用环境为中文/英文 Windows）；
- 目标地址与超时为本模块常量，便于按校园网环境调整。
"""

from __future__ import annotations

import ctypes
import ipaddress
import re
import subprocess
from ctypes import wintypes
from pathlib import Path

# 探测目标：阿里公共 DNS 的 IPv6 地址（国内可达性好，稳定回显 ICMPv6 Echo Reply）
PING_TARGET = "2400:3200::1"
# 单次等待回显的毫秒数
PING_TIMEOUT_MS = 2000

_kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
_kernel32.GetSystemDirectoryW.argtypes = (wintypes.LPWSTR, wintypes.UINT)
_kernel32.GetSystemDirectoryW.restype = wintypes.UINT

# 系统目录路径上限（MAX_PATH），实际值远短于此
_SYSDIR_BUF = 260

# 成功回显形如 "time=6ms" / "time<1ms" / 中文"时间=6ms"
_REPLY_RE = re.compile(r"(?:time|时间)[=<]\s*\d")


def ping_exe() -> str:
    """返回系统 ping.exe 绝对路径（GetSystemDirectoryW，禁止 PATH 回落）。"""
    buf = ctypes.create_unicode_buffer(_SYSDIR_BUF)
    if not _kernel32.GetSystemDirectoryW(buf, len(buf)):
        raise OSError(ctypes.get_last_error(), "GetSystemDirectoryW 失败")
    return str(Path(buf.value) / "ping.exe")


def ping_ipv6(target: str = PING_TARGET, timeout_ms: int = PING_TIMEOUT_MS) -> bool:
    """ping 指定 IPv6 地址；收到回显应答返回 True，任何异常/超时/不可达返回 False。"""
    try:
        addr = str(ipaddress.IPv6Address(target))  # 只接受合法 IPv6 字面量
    except (ipaddress.AddressValueError, ValueError):
        return False
    try:
        cmd = [ping_exe(), "-6", "-n", "1", "-w", str(timeout_ms), addr]
    except OSError:
        return False
    try:
        proc = subprocess.run(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=timeout_ms / 1000 + 3,  # ping 自身 -w 之外再留出进程启动余量
            creationflags=subprocess.CREATE_NO_WINDOW,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return False
    # 输出按 ANSI 代码页解码（中文系统为 GBK），仅用于匹配时延字段
    text = proc.stdout.decode("mbcs", errors="replace")
    return proc.returncode == 0 and _REPLY_RE.search(text) is not None
