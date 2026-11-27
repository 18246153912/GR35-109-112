from __future__ import annotations

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def run(command: list[str], *, cwd: Path = ROOT, allow: tuple[int, ...] = (0,)) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(command, cwd=cwd, text=True, encoding="utf-8", errors="replace", capture_output=True)
    if result.stdout:
        print(result.stdout, end="")
    if result.stderr:
        print(result.stderr, end="", file=sys.stderr)
    if result.returncode not in allow:
        raise RuntimeError(f"command failed ({result.returncode}): {' '.join(command)}")
    return result


def find_bash() -> str | None:
    candidates = [
        os.environ.get("GIT_BASH"),
        shutil.which("bash"),
        r"C:\Program Files\Git\usr\bin\bash.exe",
        r"C:\Program Files\Git\bin\bash.exe",
    ]
    for candidate in candidates:
        if candidate and Path(candidate).is_file():
            return candidate
    return None


def bash_command(bash: str, script: str) -> list[str]:
    return [bash, "--noprofile", "--norc", "-c", "export PATH=/usr/bin:/bin; " + script, "bash"]


def test_shell() -> None:
    bash = find_bash()
    if not bash:
        print("SKIP: no POSIX Bash found; shell tests were not executed")
        return
    scripts = sorted(ROOT.glob("**/*.sh"))
    for script in scripts:
        relative = script.relative_to(ROOT).as_posix()
        run(bash_command(bash, f'bash -n "$1"') + [relative])
    print(f"shell syntax: {len(scripts)} scripts passed")
    run(bash_command(bash, 'bash "$1"') + ["tests/test-adapters.sh"])
    run(bash_command(bash, 'bash "$1"') + ["tests/test-probe.sh"])


def zig_compiler() -> list[str] | None:
    try:
        probe = subprocess.run(
            [sys.executable, "-m", "ziglang", "version"],
            text=True,
            capture_output=True,
            check=False,
        )
    except OSError:
        return None
    if probe.returncode == 0:
        return [sys.executable, "-m", "ziglang", "cc"]
    return None


def test_c() -> None:
    compiler = zig_compiler()
    if compiler is None:
        zig = shutil.which("zig")
        if zig:
            compiler = [zig, "cc"]
    if compiler is None:
        print("SKIP: no Zig compiler found; C tests/build were not executed")
        return

    build = ROOT / "build"
    build.mkdir(exist_ok=True)
    include = ROOT / "launcher" / "src"
    protocol_test = build / "test-protocol.exe"
    run(compiler + [
        "-target", "x86_64-windows-gnu", "-std=c11", "-O2", "-Wall", "-Wextra", "-Wpedantic",
        f"-I{include}",
        str(include / "protocol.c"),
        str(ROOT / "launcher" / "tests" / "test_protocol.c"),
        "-o", str(protocol_test),
    ])
    run([str(protocol_test)])

    launcher = build / "rglink-aarch64"
    sources = ["main.c", "netplay.c", "stream.c", "process.c", "protocol.c", "ui.c"]
    run(compiler + [
        "-target", "aarch64-linux-musl", "-std=c11", "-O2", "-Wall", "-Wextra", "-Wpedantic",
        "-D_POSIX_C_SOURCE=200809L", "-static", f"-I{include}",
        *[str(include / source) for source in sources],
        "-o", str(launcher),
    ])
    print(f"aarch64 static launcher build: PASS ({launcher})")


def test_powershell() -> None:
    script = ROOT / "pc" / "check-streaming.ps1"
    result = run([
        "powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass",
        "-File", str(script), "-AsJson",
    ], allow=(0, 1))
    report = json.loads(result.stdout)
    assert report["Schema"] == 1
    assert isinstance(report["Ready"], bool)
    assert isinstance(report["Checks"], list) and report["Checks"]
    assert report["FailureCount"] == sum(check["Status"] == "FAIL" for check in report["Checks"])
    print(f"Windows diagnostic schema: PASS (ready={report['Ready']}; no system changes made)")


def main() -> int:
    test_shell()
    test_c()
    test_powershell()
    print("all available host-side checks completed")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (RuntimeError, AssertionError, json.JSONDecodeError) as error:
        print(f"TEST FAILURE: {error}", file=sys.stderr)
        raise SystemExit(1)
