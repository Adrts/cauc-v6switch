"""connectivity（启动 IPv6 外网自检）用例（纯 Python，不真实发包）。"""

from __future__ import annotations

from v6switch import connectivity

PING = r"C:\Windows\System32\ping.exe"


class _Proc:
    def __init__(self, returncode: int, stdout: bytes) -> None:
        self.returncode = returncode
        self.stdout = stdout


def _patch_run(monkeypatch, proc: _Proc) -> None:
    monkeypatch.setattr(connectivity, "ping_exe", lambda: PING)
    monkeypatch.setattr(connectivity.subprocess, "run", lambda *a, **k: proc)


def test_reply_means_online(monkeypatch):
    _patch_run(monkeypatch, _Proc(0, b"\r\nReply from 2400:3200::1: time=6ms\r\n"))
    assert connectivity.ping_ipv6() is True


def test_sub_millisecond_reply_means_online(monkeypatch):
    _patch_run(monkeypatch, _Proc(0, b"Reply from 2400:3200::1: time<1ms"))
    assert connectivity.ping_ipv6() is True


def test_nonzero_exit_overrides_reply_text(monkeypatch):
    # 退出码非 0 时不因残留时延文本误判
    _patch_run(monkeypatch, _Proc(1, b"Reply from 2400:3200::1: time=6ms"))
    assert connectivity.ping_ipv6() is False


def test_chinese_reply_means_online(monkeypatch):
    _patch_run(
        monkeypatch, _Proc(0, "来自 2400:3200::1 的回复: 时间=6ms".encode("gbk"))
    )
    assert connectivity.ping_ipv6() is True


def test_timeout_means_offline(monkeypatch):
    _patch_run(monkeypatch, _Proc(1, b"Request timed out."))
    assert connectivity.ping_ipv6() is False


def test_unreachable_reply_is_not_online(monkeypatch):
    # "目标不可达"回执可能退出码为 0，但没有回复时延字段，必须判为不通
    _patch_run(
        monkeypatch,
        _Proc(0, b"Reply from 2400:3200::1: Destination host unreachable."),
    )
    assert connectivity.ping_ipv6() is False


def test_ping_failure_means_offline(monkeypatch):
    monkeypatch.setattr(connectivity, "ping_exe", lambda: PING)

    def boom(*args, **kwargs):
        raise OSError("ping.exe 不可用")

    monkeypatch.setattr(connectivity.subprocess, "run", boom)
    assert connectivity.ping_ipv6() is False


def test_subprocess_timeout_means_offline(monkeypatch):
    monkeypatch.setattr(connectivity, "ping_exe", lambda: PING)

    def slow(*args, **kwargs):
        raise connectivity.subprocess.TimeoutExpired(PING, 5)

    monkeypatch.setattr(connectivity.subprocess, "run", slow)
    assert connectivity.ping_ipv6() is False


def test_ping_exe_lookup_failure_means_offline(monkeypatch):
    def broken():
        raise OSError("GetSystemDirectoryW 失败")

    monkeypatch.setattr(connectivity, "ping_exe", broken)
    assert connectivity.ping_ipv6() is False


def test_invalid_target_rejected():
    assert connectivity.ping_ipv6("1.2.3.4") is False


def test_ping_exe_is_absolute_system_path():
    exe = connectivity.ping_exe()
    assert exe.lower().endswith(r"\ping.exe")
    assert ":" in exe and "\\" in exe
