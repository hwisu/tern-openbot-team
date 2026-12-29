"""Run the real plugin in a disposable Tern, with deterministic native chat blocks."""
import json
import os
import sys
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


def run(base,phone=False):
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
    # Hold the arrival of two real replies at the controller. The headless
    # daemon suspends background block timers. The test controls arrival
    # order without replacing dispatch, reservation, receipt checks or MCP.
    path=plugin/"route.luau"
    code=path.read_text()
    point="            collected=true"
    assert code.count(point)==1
    path.write_text(code.replace(point, """
            local gate=prompt:match("WAIT_FOR_(%w+)")
            if gate and not tern.fs.exists(tern.plugin.dir.."/release-"..gate) then
                tern.timer(200,function(freshCx) collect(reply,why,freshCx) end)
                return
            end
""" + point))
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
        if phone:
            # Start with a cached roster. The remote host is offline, but its
            # team members remain in the drawer and cannot launch new tabs.
            rows=[{"name":n,"tab":n,"color":i+1,"device":"Bench" if n=="Cloud" else "Desk"}
                  for i,n in enumerate(("Fern","Lime","Sky","Cloud"))]
            snap={"schema":1,"source":"Desk","peers":{"desk":"Desk","lab":"Bench"},"revision":5,
                  "order":["Studio"],"teams":{"Studio":{"lead":"Fern","symbol":"◇","members":rows}}}
            (plugin/"shared.json").write_text(json.dumps({"snapshot":snap}))
            action("syncdemo")
            ctl("size","390","844","1")
            ctl("phone","on")
            ctl("ready")
            ctl("wait","380")
            action("mobileview")
            ctl("wait","440")
            ctl("click",".ph-menu")
            ctl("wait","480")
            people=ctl("tree",".ob-person")["nodes"]
            assert len(people)==4 and any("◆FernDesk" in p["text"] for p in people),people
            assert any("CloudBench" in p["text"] for p in people)
            assert ctl("tree",".ob-sync")["count"]==1
            ctl("click",'.ob-head[aria-label="Studio"]')
            ctl("wait","260")
            assert not ctl("tree",".ob-person")["count"]
            ctl("click",'.ob-head[aria-label="Studio"]')
            ctl("wait","260")
            ctl("click",'.ob-person[aria-label^="Lime"]')
            ctl("wait","480")
            assert "Lime" in ctl("tree",".ob-current")["nodes"][0]["text"]
            ctl("click",".ob-view")
            ctl("wait","320")
            assert not ctl("tree",".ob-person")["count"] and ctl("tree",".dw-tab")["count"]
            print("PASS phone drawer, remote roster, collapse, focus, native toggle and no borrowed identity")
            return
        members = data["channels"]["channels"]["Studio"]["members"]
        assert len({m["color"] for m in members.values()}) == 3
        header = ctl("tree", ".tn-vt .nav-head .lbl")["nodes"][0]
        assert header["text"] == "Studio" and header["rect"][0] >= 36, header
        assert not ctl("tree", ".plugin-mount")["count"]
        agent = ctl("tree", '.nav-row[aria-label^="Fern"] .vtx .lbl')["nodes"][0]
        assert 12 <= agent["rect"][0]-header["rect"][0] <= 24, (header, agent)
        print("PASS native sidebar, one-character indent and three colors")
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

        assert not ctl("tree", ".local-draft")["count"]
        action("compose")
        ctl("wait","240")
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
        ctl("click", '.nav-row[aria-label^="Sky"]')
        ctl("wait", "120")
        ctl("click", '.nav-row[aria-label^="Cloud"]')
        ctl("wait", "2600")
        assert not ctl("tree", ".local-draft")["count"]
        print("PASS native input by default, opt-in drafting, switch, outage, one submission and return to native")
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
        assert remote["nativeHosts"] is False
        assert all(set(m) == {"name", "device", "tab", "color", "session"}
                   for m in remote["teams"]["Studio"]["members"])
        assert "Verified" not in str(remote) and "record of" not in str(remote)
        print("PASS private display directory round-trip, three explicit aliases, no messages or paths")
        action("viewtest")
        assert (plugin/"view.txt").read_text()=="ok"
        action("linktest")
        links = json.loads((plugin/"link-test.json").read_text())

        def mcp(pane, tool, *, collect=True, **arguments):
            messages = [{"id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}},
                        {"method":"notifications/initialized"},{"id":2,"method":"tools/list"},
                        {"id":3,"method":"tools/call","params":{"name":tool,"arguments":arguments}}]
            wire = "".join(json.dumps(dict(m, jsonrpc="2.0"))+"\n" for m in messages)
            process = subprocess.Popen([sys.executable, ROOT/"team_mcp.py"], stdin=subprocess.PIPE,
                                        stdout=subprocess.PIPE, text=True,
                                        env=dict(os.environ, TERN_PANE=pane, OPENBOT_TEAM_BOX=links["box"]))
            process.stdin.write(wire)
            process.stdin.close()
            for _ in range(270):
                if process.poll() is not None: break
                ctl("wait","80")
                time.sleep(.016)
            assert process.wait(timeout=5)==0
            hello, tools, reply = [json.loads(line)["result"] for line in process.stdout]
            assert hello["protocolVersion"]=="2025-06-18" and {i["name"] for i in tools["tools"]}=={
                "team_members","ob","send_message","read_reply"}
            data=json.loads(reply["content"][0]["text"])
            if data["state"]=="pending" and tool!="read_reply" and collect:
                return mcp(pane,"read_reply",id=data["id"])
            if data["state"]=="pending" and collect:
                print([s[:180] for s in (base/"log").read_text().splitlines() if any(i in s.lower() for i in ("warn", "error", "fail", "except", "panic"))][-8:])
                status=report()
                print("pending",status["jobs"],[(r["label"],r["state"]) for r in status["rows"]],[(k,[x["kind"] for x in v[-3:]])for k,v in status["messages"].items()])
            return data

        team=mcp(links["Fern"],"team_members")
        assert team["state"]=="done" and team["teams"][0]["me"]=="Fern", team
        assert mcp("99999","team_members")["state"]=="error"
        assert mcp(links["Fern"],"send_message",channel="Studio",to="Cloud",message="Check",sender="Lime")["state"]=="error"
        assert mcp(links["Fern"],"send_message",channel="Library",to="Cloud",message="Check")["state"]=="error"
        sent=mcp(links["Lime"],"send_message",channel="Studio",to="Cloud",message="Check")
        assert sent.get("reply")=="Verified" and sent["from"]=="Cloud",sent
        assert mcp(links["Lime"],"read_reply",id=sent["id"])==sent
        assert mcp(links["Fern"],"read_reply",id=sent["id"])["state"]=="error"
        before = report()["messages"]["Studio"]
        action("recoverreceipt")
        for _ in range(40):
            ctl("wait","400")
            if (Path(links["box"])/("c"*32+".done")).exists(): break
        restored=mcp(links["Lime"],"read_reply",id="c"*32)
        assert restored.get("reply")=="Verified", restored
        after = report()["messages"]["Studio"]
        assert [(m["id"],m["kind"]) for m in before]==[(m["id"],m["kind"]) for m in after]
        print("PASS delayed receipt reattachment without redispatch")
        assert mcp(links["Lime"],"send_message",channel="Studio",to="Fern",message="Check")["reply"]=="Verified"
        print("PASS subscriber aliases, stdio MCP, member to remote and lead, receipt ownership and scope")
        action("obguards")
        assert (plugin/"ob.txt").read_text()=="ok"
        before=len(report()["messages"]["Studio"])
        for bad in ["#Desk request", "#Other request", "# Heading", "## section", "text #Bench check", "#Cloud","/ob #Cloud hello"]:
            assert mcp(links["Lime"],"ob",message=bad)["state"]=="error",bad
        assert len(report()["messages"]["Studio"])==before
        for line,target in [("#Bench hello","Cloud"),("#Cloud hello","Cloud"),("#Fern hello","Fern")]:
            result=mcp(links["Lime"],"ob",message=line)
            assert result.get("reply")=="Verified" and result["from"]==target,result
        old=mcp(links["Lime"],"send_message",channel=".",to="#",message="#bench hello")
        assert old.get("from")=="Cloud" and old["reply"]=="Verified",old
        sent=report()["messages"]["Studio"][before:]
        assert len(sent)==8 and all(r["text"]=="hello" and r["who"]=="Lime" for r in sent[::2])
        print("PASS #device, #member, old ACP tool, scoped targets and exactly one delivery")
        same=mcp(links["Fern"],"ob",message="#Studio local work")
        assert same.get("state")=="here" and same["request"]=="local work",same
        delegated=mcp(links["Lime"],"ob",message="#studio Delegate to Cloud")
        assert delegated.get("from")=="Fern" and delegated.get("reply")=="Merged report",delegated
        assert report()["messages"]["Studio"][-2]["who"]=="Cloud"
        action("obchannel")
        assert mcp(links["Lime"],"ob",message="#Cloud channel check")["state"]=="error"
        cross=mcp(links["Lime"],"ob",message="#Library channel check")
        assert cross.get("from")=="Cloud" and cross.get("reply")=="Lead received",cross
        assert report()["messages"]["Library"][-2]["who"]=="Studio / Lime"
        action("obchannel")
        print("PASS #channel to its leader, cross-team request, delegation and local-leader handling")
        action("paralleltest")
        before=len(report()["messages"]["Studio"])
        def send_slow(to):
            receipt=mcp(links["Fern"],"send_message",channel="Studio",to=to,
                        message="WAIT_FOR_"+to,collect=False)
            assert receipt["state"]=="pending" and receipt.get("accepted") and receipt["to"]==to,receipt
            return receipt["id"]

        one=send_slow("Lime")
        two=send_slow("Sky")
        assert one!=two and set(report()["pending"])=={one,two}
        assert mcp(links["Fern"],"ob",message="#Lime duplicate")["state"]=="error"
        assert mcp(links["Lime"],"read_reply",id=two)["state"]=="error"
        fast=mcp(links["Fern"],"ob",message="#Bench hello")
        assert fast.get("reply")=="Verified" and fast.get("from")=="Cloud",fast
        assert set(report()["pending"])=={one,two}
        for to,key,remaining in [("Sky",two,{one}),("Lime",one,set())]:
            (plugin/("release-"+to)).touch()
            answer=mcp(links["Fern"],"read_reply",id=key)
            assert answer.get("from")==to and answer.get("reply")==to,answer
            assert set(report()["pending"])==remaining
        events=report()["messages"]["Studio"][before:]
        assert len(events)==6 and [m["who"] for m in events[3:]]==["Cloud","Sky","Lime"],events
        assert not report()["jobs"]
        print("PASS two outstanding local sends, remote reply first, duplicate guard and reverse-order collection")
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
        run(Path(directory),phone=True)
    with tempfile.TemporaryDirectory(prefix="team-", dir="/tmp") as directory:
        run(Path(directory))
