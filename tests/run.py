"""Run the real plugin in a disposable Tern, with deterministic native chat blocks."""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def sample_run(file):
    # Replay a synthetic Tern surface. Tool names and commands are only labels.
    nodes = [{"id": r, "k": "col"} for r in ("main","dock","layer")]
    for i in range(15):
        nodes.append({"id": f"call{i}", "k": "tool",
                      "p": {"name": "bash", "title": "Bash", "status": "done",
                            "target": f"echo SAMPLE{i}", "targetKind": "code", "collapsible": True}})
    nodes.append({"id": "answer", "k": "md", "p": {"role": "omp.assistant", "text": "Visible answer"}})
    ops = [["add", n["id"], "s:1" if idx < 3 else "main", None, n] for idx, n in enumerate(nodes)]
    rows = [{"t":1, "dir":"out", "verb":"o", "body":{"id":"s:1","mode":"inline","role":"omp.session","title":"omp"}},
            {"t":2, "dir":"out", "verb":"f", "body":{"sf":"s:1","s":1,"ops":ops}}]
    file.write_text("".join(json.dumps(r) + "\n" for r in rows))


def run(base):
    plugin = base / "fixture"
    plugin.mkdir()
    for file in [*ROOT.glob("*.luau"), *ROOT.glob("*.css")]:
        shutil.copy(file, plugin)
    shutil.copytree(ROOT / "vendor", plugin / "vendor")
    (plugin / "echo.luau").write_text((ROOT / "host.luau").read_text() +
                                       (ROOT / "tests/echo.luau").read_text())
    manifest = (ROOT / "plugin.toml").read_text()
    (plugin / "plugin.toml").write_text(
        manifest.replace('host = "host.luau"', 'host = "echo.luau"') + '\n[[blocks]]\nid = "echo"\ntitle = "Mock"\n')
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
        for _ in range(110):
            ctl("wait", "280")
            time.sleep(.07)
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
        assert ctl("tree", '.nav-row[aria-label^="Cloud"]')["count"] == 0
        ctl("click", ".nav-head")
        ctl("wait", "600")
        assert ctl("tree", '.nav-row[aria-label^="Cloud"]')["count"] == 1
        action("view")
        ctl("wait", "150")
        assert ctl("tree", ".tn-vt .nav-head .lbl")["count"] == 2
        action("view")
        ctl("wait", "150")
        print("PASS merged hosts, shared fold, native view toggle")
        def marked(who):
            test = f'.nav-row[aria-label^="{who}"] .vtx .lbl'
            return next(v["fontWeight"] == "600" for v in ctl("dump", test)["elements"] if v["visible"])

        assert marked("Fern") and not marked("Cloud")
        action("rotate")
        ctl("wait", "200")
        assert not marked("Fern") and marked("Cloud")
        action("rotate")
        ctl("wait", "200")
        assert marked("Fern") and not marked("Cloud")
        print("PASS leader marker follows reassignment across hosts")
        for expected in ("New Studio", "Studio"):
            action("rename")
            ctl("wait", "400")
            team = report()["channels"]["channels"]["Studio"]
            assert team["members"]["Fern"]["session"] == expected
            assert team["members"]["Cloud"]["session"] == "Studio"
            assert marked("Fern") and ctl("tree", ".tn-vt .nav-head .lbl")["count"] == 1
        print("PASS same-pane rename, merged grouping and coordinator retention")
        action("guards")
        assert (plugin / "guards.txt").read_text() == "ok"
        print("PASS same-name ambiguity, host and working directory checks")
        exercise("cross", 2, "Verified")
        assert exercise("delegate", 4, "Merged report")[2]["who"] == "Cloud"
        ctl("remote", "state", "lab", "stalled")
        exercise("cross", 2, "연결 대기")
        ctl("remote", "state", "lab", "connected")
        exercise("cross", 2, "Verified")
        ctl("click", '.nav-row[aria-label^="Cloud"]')
        ctl("wait", "250")
        def field():
            return ctl("tree", ".local-draft")["nodes"][0]

        def transcript():
            return ctl("tree", ".sf-main")["nodes"][0].get("text", "")

        assert field()["focused"]
        for ch in "한글 작성":
            ctl("type", json.dumps(ch, ensure_ascii=False))
        assert field()["value"] == "한글 작성" and "한글 작성" not in transcript()
        ctl("click", '.nav-row[aria-label^="Sky"]')
        ctl("wait", "150")
        assert not ctl("tree", ".local-draft")["count"]
        ctl("click", '.nav-row[aria-label^="Cloud"]')
        ctl("wait", "200")
        assert field()["value"] == "한글 작성"
        ctl("remote", "state", "lab", "stalled")
        ctl("key", "Enter")
        ctl("wait", "150")
        assert field()["value"] == "한글 작성"
        ctl("remote", "state", "lab", "connected")
        ctl("wait", "250")
        assert "한글 작성" not in transcript()
        ctl("key", "Enter")
        ctl("wait", "420")
        assert transcript().count("한글 작성") == 1 and field()["value"] == ""
        ctl("click", ".original")
        ctl("wait", "150")
        assert not ctl("tree", ".local-draft")["count"]
        print("PASS local drafting, switch, outage, explicit single submission and native fallback")
        action("home")
        ctl("wait", "220")
        def drag(who, team):
            def point(selector, key):
                node = next(n for n in ctl("tree", selector)["nodes"] if key in n["text"])
                x, y, w, h = node["rect"]
                return str(int(x+40)), str(int(y+h/2))
            x, y = point(".person", who)
            dest = point(".team-title", team)
            ctl("down", x, y)
            ctl("move", x, str(int(y)-9))
            ctl("move", *dest)
            ctl("wait", "150")
            ctl("up", *dest)
            ctl("wait", "300")
            data = report()
            assert who in data["channels"]["channels"][team]["members"], (who, team, data["channels"])
            return next(r["pane"] for r in data["rows"] if r["label"] == who)

        action("arrange")
        ctl("wait", "240")
        assert len(ctl("tree", ".person.locked")["nodes"]) == 1
        for who in ("Cloud", "Lime"):
            pane = next(r["pane"] for r in report()["rows"] if r["label"] == who)
            assert drag(who, "Library") == pane
            assert drag(who, "Studio") == pane
        ctl("click", ".done")
        ctl("wait", "340")
        assert not ctl("tree", ".arrangement")["count"]
        print("PASS sidebar drag and return on both hosts, original agent pane retained")
        exercise("cross", 2, "Verified")
        action("syncdemo")
        ctl("wait", "620")
        action("readback")
        ctl("wait", "620")
        snapshot = json.loads((plugin / "shared.json").read_text())
        assert isinstance(snapshot, dict) and "snapshot" in snapshot, snapshot
        remote = snapshot["snapshot"]
        assert len(remote["peers"]) == 3 and remote["source"] == "Desk"
        assert remote["teams"]["Studio"]["lead"] == "Fern"
        assert len(remote["teams"]["Studio"]["members"]) == 4
        assert all(set(m) == {"name", "device", "tab", "color"}
                   for m in remote["teams"]["Studio"]["members"])
        assert "Verified" not in str(remote) and "record of" not in str(remote)
        print("PASS private display directory round-trip, three explicit aliases, no messages or paths")
        action("home")
        ctl("click", '.nav-row[aria-label^="Default"]')
        ctl("wait", "250")
        sample_run(base / "batch.jsonl")
        ctl("surface-play", base / "batch.jsonl", "until", "2")
        ctl("wait", "350")
        def toggle():
            ctl("key", "Meta+Alt+j")
            ctl("wait", "550")

        toggle()
        assert ctl("tree", ".sf-work-head")["count"]
        assert not ctl("tree", ".sf-work-line")["count"]
        assert not ctl("tree", ".sf-tool.sf-work-now")["count"]
        assert any("Visible answer" in n.get("text", "") for n in ctl("tree", ".sf-main .sf-md")["nodes"])
        ctl("click", ".sf-work-head .sf-work-label")
        ctl("wait", "450")
        assert ctl("tree", ".sf-work-line")["count"] >= 14
        ctl("click", ".sf-work-head .sf-work-label")
        ctl("wait", "450")
        assert not ctl("tree", ".sf-work-line")["count"]
        toggle()
        assert ctl("tree", ".sf-tool")["count"] == 15
        toggle()
        assert not ctl("tree", ".sf-tool")["count"]
        assert not ctl("tree", ".sf-work-line")["count"]
        assert any("Visible answer" in n.get("text", "") for n in ctl("tree", ".sf-main .sf-md")["nodes"])
        print("PASS long Bash run, manual expansion and keyboard hide/show")
        action("splittest")
        ctl("wait", "450")
        assert (plugin / "split.txt").read_text() == "ok"
        assert marked("Fern")
        print("PASS split coordinator decoration without changing delivery eligibility")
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
