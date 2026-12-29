"""Run the real plugin in a disposable Tern, with deterministic native chat blocks."""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def run(base):
    plugin = base / "fixture"
    plugin.mkdir()
    for file in ROOT.glob("*.luau"):
        shutil.copy(file, plugin)
    shutil.copytree(ROOT / "vendor", plugin / "vendor")
    shutil.copy(ROOT / "tests/echo.luau", plugin)
    manifest = (ROOT / "plugin.toml").read_text()
    (plugin / "plugin.toml").write_text(
        manifest + '\nhost = "echo.luau"\n[[blocks]]\nid = "echo"\ntitle = "Mock"\n')
    with (plugin / "window.luau").open("a") as file:
        file.write("\n" + (ROOT / "tests/fixture.luau").read_text())
    socket = base / "test.sock"
    with (base / "log").open("w") as log:
        server = subprocess.Popen(["tern", "serve", "--control", socket, "--out", base / "shots"],
                                  cwd=base, stdout=log, stderr=log)

    def ctl(*args):
        response = subprocess.check_output(["tern", "ctl", "--control", socket, *args],
                                           cwd=base, timeout=12, text=True)
        data = json.loads(response)
        assert data.get("ok"), (args, data)
        return data

    def action(name):
        ctl("plugins", "run", "plugin.openbot-team." + name)

    def report():
        action("report")
        return json.loads((plugin / "report.json").read_text())

    def exercise(name, n, result):
        before = len(report()["messages"]["Studio"])
        action(name)
        for _ in range(70):
            ctl("wait", "280")
            time.sleep(.045)
            data = report()
            rows = data["messages"]["Studio"][before:]
            if not data["jobs"] and len(rows) >= n:
                break
        if len(rows) != n:
            print([s[:180] for s in (base/"log").read_text().splitlines() if any(i in s.lower() for i in ("warn", "error", "fail", "except", "panic"))][-8:])
        assert len(rows) == n and rows[-1]["text"] == result, (name, rows, data["jobs"], [(x["label"],x["state"]) for x in data["rows"]])
        print("PASS", name, [r["kind"] for r in rows])
        return rows

    try:
        for _ in range(120):
            if socket.exists():
                break
            assert server.poll() is None, (base / "log").read_text()[-700:]
            time.sleep(.05)
        assert socket.exists()
        ctl("ready")
        ctl("tabs", "vertical")
        ctl("size", "900", "630", "1")
        ctl("plugins", "load", plugin)
        ctl("wait", "120")
        action("fixture")
        ctl("wait", "1200")
        data = report()
        members = data["channels"]["channels"]["Studio"]["members"]
        assert len({m["color"] for m in members.values()}) == 3
        header = ctl("tree", ".tn-vt .nav-head .lbl")["nodes"][0]
        assert header["text"] == "Studio" and header["rect"][0] >= 36, header
        assert not ctl("tree", ".plugin-mount")["count"]
        print("PASS native sidebar, one glyph slot and three colors")
        exercise("testmission", 6, "Merged report")
        exercise("testdirect", 3, "Merged report")
        exercise("testdm", 2, "Verified")
        ctl("remote", "loopback", "lab")
        ctl("wait", "500")
        action("remoteagent")
        ctl("wait", "600")
        action("bindremote")
        action("home")
        ctl("wait", "500")
        assert ctl("tree", ".tn-vt .nav-head .lbl")["count"] == 1
        assert ctl("tree", ".tn-vt .tn-vt-host")["count"] == 0
        ctl("click", ".nav-head")
        ctl("wait", "600")
        assert ctl("tree", '.nav-row[aria-label="Cloud"]')["count"] == 0
        ctl("click", ".nav-head")
        ctl("wait", "600")
        assert ctl("tree", '.nav-row[aria-label="Cloud"]')["count"] == 1
        action("view")
        ctl("wait", "150")
        assert ctl("tree", ".tn-vt .nav-head .lbl")["count"] == 2
        action("view")
        ctl("wait", "150")
        print("PASS merged hosts, shared fold, native view toggle")
        action("guards")
        assert (plugin / "guards.txt").read_text() == "ok"
        print("PASS same-name ambiguity, host and working directory checks")
        exercise("cross", 2, "Verified")
        assert exercise("delegate", 4, "Merged report")[2]["who"] == "Cloud"
        ctl("remote", "state", "lab", "stalled")
        exercise("cross", 2, "연결 대기")
        ctl("remote", "state", "lab", "connected")
        exercise("cross", 2, "Verified")
    finally:
        if server.poll() is None:
            try:
                ctl("quit")
                server.wait(timeout=4)
            except Exception:
                server.terminate()
                server.wait(timeout=4)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="team-", dir="/tmp") as directory:
        run(Path(directory))
