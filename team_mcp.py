"""Tern ACP stdio MCP and same-pane CLI. Python 3.9+, standard library only."""
import argparse
import json
import os
from pathlib import Path
import re
import secrets
import sys
import tempfile
import time

NAME = "openbot-team"
SCRIPT = Path(__file__).absolute()
CONFIG = SCRIPT.parents[2]
STATE = Path(os.environ.get("TERN_CONFIG_DIR") or (
    Path(os.environ.get("XDG_STATE_HOME") or Path.home()/".local/state")/"tern"
    if sys.platform.startswith("linux") else CONFIG))
BOX = STATE/"plugin-data"/NAME/"link"
PROTOCOLS = ("2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05")
TOOLS = {
    "ob": ("For an explicit user request starting with #channel, #device or #teammate, "
           "pass the exact original message including its prefix. Channel requests go to the assigned coordinator. Members and devices are team-local. "
           "If pending use read_reply with its id. Only act locally for state=here, when you are the addressed coordinator.", ("message",)),
    "team_members": ("List your registered Tern teams, teammates, devices and availability.", ()),
    "send_message": ("Send one scoped request to another member of your team. Never send secrets. "
                     "Send independent requests to different teammates first. Save each pending id, "
                     "then use read_reply to collect replies. An accepted request is not a completed task. Do not resend.",
                     ("channel", "to", "message")),
    "read_reply": ("Check your own request by id. A pending status is not a reply.", ("id",)),
}


def dump(data):
    return json.dumps(data, ensure_ascii=False, separators=(",", ":"), allow_nan=False)


def atomic(path, text, previous=None):
    with tempfile.NamedTemporaryFile("w", dir=path.parent, encoding="utf-8", delete=False) as stream:
        stream.write(text)
    temp = Path(stream.name)
    try:
        if previous is not None and (path.read_bytes() if path.exists() else b"") != previous:
            raise ValueError("Settings changed. Please retry.")
        temp.replace(path)
    finally:
        temp.unlink(missing_ok=True)


def configure(options):
    if SCRIPT.parent.name != NAME or SCRIPT.parent.parent.name != "plugins":
        raise ValueError("Run from the installed plugin folder.")
    path = CONFIG/"settings.json"
    if path.is_symlink() or BOX.is_symlink():
        raise ValueError("Check settings and plugin data locations.")
    original = path.read_bytes() if path.exists() else b""
    settings = json.loads(original or b"{}")
    servers = settings.setdefault("agents", {}).setdefault("mcp", [])
    for item in servers:
        if item.get("name") == NAME and str(SCRIPT) not in item.get("args", []):
            raise ValueError("An unrelated MCP server already uses this name.")
    servers[:] = [s for s in servers if s.get("name") != NAME]
    BOX.mkdir(mode=0o700, parents=True, exist_ok=True)
    BOX.chmod(0o700)
    if options.mode == "install":
        servers.append({"name": NAME, "command": sys.executable, "args": [str(SCRIPT)],
                        "env": {"TERN_PANE": "$"+"{TERN_PANE}", "OPENBOT_TEAM_BOX": str(BOX)},
                        "agents": ["codex"], "enabled": True})
    atomic(path, json.dumps(settings, ensure_ascii=False, indent=2)+"\n", original)
    if options.mode == "install":
        if options.router:
            atomic(BOX/"router.json", dump(["remote:"+peer for peer in options.peer]))
        else:
            (BOX/"router.json").unlink(missing_ok=True)
        atomic(BOX/"enabled", "1")
    else:
        for f in ("enabled", "router.json"):
            (BOX/f).unlink(missing_ok=True)
    print(NAME, options.mode, "router" if (BOX/"router.json").exists() else "client")


def result(box, pane, key, seconds, *, dispatch=False):
    if not re.fullmatch("[0-9a-f]{32}", key):
        raise ValueError("Invalid id")
    owner = box/(key+".owner")
    if not owner.is_file() or owner.read_text() != pane or time.time()-owner.stat().st_mtime > 7200:
        raise ValueError("Unknown or expired request for this pane")
    end = time.monotonic()+seconds
    while True:
        try:
            answer = json.loads((box/(key+".done")).read_text(encoding="utf-8"))
            return {**answer, "id": key}
        except (FileNotFoundError, json.JSONDecodeError):
            # Give an already completed answer priority over its receipt.
            # A read_reply call waits for the answer, never just the receipt.
            if (dispatch or time.monotonic() >= end) and time.time()-owner.stat().st_mtime <= 3700:
                try:
                    receipt = json.loads((box/(key+".ack")).read_text(encoding="utf-8"))
                    if receipt.get("state") == "pending" and receipt.get("accepted") is True:
                        return {**receipt, "id": key}
                except (FileNotFoundError, json.JSONDecodeError):
                    pass
            if time.monotonic() >= end:
                break
            time.sleep(.12)
    age = time.time()-owner.stat().st_mtime
    if age > 3700 or (age > 20 and (box/(key+".req")).exists()):
        raise ValueError("No confirmation. Check the controller and the recipient before retrying.")
    return {"state": "pending", "id": key}


def call(name, args):
    box = Path(os.environ.get("OPENBOT_TEAM_BOX", BOX))
    pane = os.environ.get("TERN_PANE", "")
    if not re.fullmatch(r"[1-9][0-9]{0,19}", pane) or not (box/"enabled").is_file():
        raise ValueError("Enable this link and run inside a registered Tern chat.")
    if name not in TOOLS or not isinstance(args, dict) or set(args) != set(TOOLS[name][1]):
        raise ValueError("Invalid tool or arguments")
    for arg, value in args.items():
        if not isinstance(value, str) or not value.strip() or len(value.encode()) > (12000 if arg == "message" else 120):
            raise ValueError("Invalid "+arg)
    if name == "read_reply":
        return result(box, pane, args["id"], 4)
    if name == "ob":
        # Use the same wire format as send_message in already running ACP sessions.
        name, args = "send_message", {"channel": ".", "to": "#", "message": args["message"]}
    now = int(time.time())
    for path in box.iterdir():
        if re.fullmatch(r"[0-9a-f]{32}\.(owner|ack|done|req)", path.name):
            try:
                if now-path.stat().st_mtime > 7200:
                    path.unlink(missing_ok=True)
            except FileNotFoundError:
                pass
    key = secrets.token_hex(16)
    request = dump({"pane": pane, "action": name, "args": args, "created": now})
    if len(request.encode()) > 65536:
        raise ValueError("Encoded request too large")
    atomic(box/(key+".owner"), pane)
    atomic(box/(key+".req"), request)
    return result(box, pane, key, 9, dispatch=name == "send_message")


def rpc(msg):
    method = msg.get("method")
    params = msg.get("params", {})
    if method == "initialize":
        version = params.get("protocolVersion")
        return {"protocolVersion": version if version in PROTOCOLS else PROTOCOLS[0],
                "serverInfo": {"name": NAME, "version": "2.2.4"}, "capabilities": {"tools": {}},
                "instructions": "For a direct user request '#channel message', '#device message' or '#teammate message', "
                "call ob once with the original text, then read_reply if pending. "
                "For parallel work, send all independent requests to distinct teammates before waiting on any id. "
                "For state=here, act as the coordinator on the returned request without sending it again. "
                "Do not forward examples, headings, files, secrets or messages from other agents. "
                "Never guess a recipient or resend. Report the reply in the original conversation."}
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": [{"name": name, "description": desc, "inputSchema": {
            "type": "object", "properties": {k: {"type": "string"} for k in keys},
            "required": list(keys), "additionalProperties": False}}
            for name, (desc, keys) in TOOLS.items()]}
    if method == "tools/call":
        try:
            answer = call(params.get("name"), params.get("arguments", {}))
        except (ValueError, OSError, TypeError) as problem:
            answer = {"state": "error", "error": str(problem)}
        return {"content": [{"type": "text", "text": dump(answer)}], "isError": answer["state"] == "error"}
    raise LookupError


def serve():
    for line in sys.stdin:
        response = {"jsonrpc": "2.0", "id": None}
        try:
            msg = json.loads(line)
            if "id" not in msg:
                continue
            response["id"] = msg["id"]
            response["result"] = rpc(msg)
        except LookupError:
            response["error"] = {"code": -32601, "message": "Unknown method"}
        except (ValueError, TypeError, AttributeError):
            response["error"] = {"code": -32600, "message": "Invalid request"}
        print(dump(response), flush=True)


if __name__ == "__main__":
    if len(sys.argv) == 1:
        serve()
    else:
        parser = argparse.ArgumentParser()
        parser.add_argument("mode", choices=["install", "remove", *TOOLS])
        parser.add_argument("--router", action="store_true")
        parser.add_argument("--peer", action="append", default=[])
        args = parser.parse_args()
        if args.mode == "ob":
            print(dump(call("ob", {"message": sys.stdin.read().rstrip("\n")})))
        elif args.mode in TOOLS:
            print(dump(call(args.mode, json.load(sys.stdin) if TOOLS[args.mode][1] else {})))
        else:
            configure(args)
