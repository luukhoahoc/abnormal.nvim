#!/usr/bin/env python3
"""Stands in for agent-browser. A picture is not a real image but a description of the page, which is enough
to see when the panel draws it. fake_chromium.py sends the pictures. The page is kept in $FAKE_BROWSER/page.json and every command in $FAKE_BROWSER/log."""
import fcntl
import json
import os
import subprocess
import sys
import time

folder = os.environ["FAKE_BROWSER"]
page_file = os.path.join(folder, "page.json")
arguments = [argument for argument in sys.argv[3:] if argument != "--json"]
name, rest = arguments[0], arguments[1:]
page = {"tab": "one", "history": ["about:blank"], "at": 0, "scroll": 0, "text": "", "done": [], "boxes": []}
if name == "open" and os.path.exists(os.path.join(folder, "slow")):
    time.sleep(0.5)
# Commands can overlap. The real one hands them to a single process, so here they take turns too.
lock = open(os.path.join(folder, "lock"), "w")
fcntl.flock(lock, fcntl.LOCK_EX)
if os.path.exists(page_file):
    with open(page_file) as file:
        page = json.load(file)
elements = [
    {"ref": "e1", "role": "heading", "name": "Sign in", "box": {"x": 10, "y": 10 - page["scroll"], "width": 200, "height": 40}},
    {"ref": "e2", "role": "textbox", "name": "Email", "box": {"x": 10, "y": 100 - page["scroll"], "width": 200, "height": 40}},
    {"ref": "e3", "role": "button", "name": "Sign in", "box": {"x": 10, "y": 200 - page["scroll"], "width": 100, "height": 40}},
    {"ref": "e4", "role": "link", "name": "Below", "box": {"x": 10, "y": 5000 - page["scroll"], "width": 100, "height": 40}},
]


def reply(data=None, error=None):
    print(json.dumps({"success": error is None, "data": data, "error": error}))
    sys.exit(1 if error else 0)


def save():
    with open(page_file + ".new", "w") as file:
        json.dump(page, file)
    os.replace(page_file + ".new", page_file)
    if not os.path.exists(os.path.join(folder, "port")):
        chromium = os.path.join(os.path.dirname(os.path.realpath(__file__)), "fake_chromium.py")
        subprocess.Popen([sys.executable, chromium], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        while not os.path.exists(os.path.join(folder, "port")):
            time.sleep(0.01)


if name not in ("screenshot", "get", "eval") and arguments != ["tab", "list"]:
    with open(os.path.join(folder, "log"), "a") as file:
        file.write(" ".join(arguments) + "\n")
if os.path.exists(os.path.join(folder, "broken")):
    reply(error="Chrome not found. Run agent-browser install")
if name == "eval":
    # The script of a note ends with its arguments, and the one that clears the notes has none.
    result = None
    if rest[0].endswith(")") and "createElement" in rest[0]:
        box, number = json.loads("[" + rest[0].rsplit("})(", 1)[1][:-1] + "]")
        kept = [y for y in page["boxes"] if 0 <= y - page["scroll"] < 800]
        page["boxes"].append(box["y"] + page["scroll"])
        result = json.dumps({"selector": os.environ.get("FAKE_SELECTOR", "#it"), "page": page["history"][page["at"]], "kept": len(kept)})
    else:
        page["boxes"] = []
    save()
    reply({"result": result})
if name in ("open", "reload", "back", "forward"):
    page["boxes"] = []
if name == "open" and rest:
    failed = "unreachable" in rest[0]
    page["history"] = page["history"][: page["at"] + 1] + ["chrome-error://chromewebdata/" if failed else rest[0]]
    page["at"] += 1
    if failed:
        save()
        reply(error="Navigation failed: net::ERR_CONNECTION_REFUSED")
elif name in ("back", "forward"):
    page["at"] = max(0, min(len(page["history"]) - 1, page["at"] + (1 if name == "forward" else -1)))
elif name == "scroll":
    page["scroll"] += int(rest[1]) * (1 if rest[0] == "down" else -1)
elif name == "fill":
    page["text"] = rest[1]
elif name in ("click", "press", "reload"):
    page["done"].append(" ".join(arguments))
elif arguments == ["get", "cdp-url"]:
    save()
    with open(os.path.join(folder, "port")) as file:
        reply({"cdpUrl": "ws://127.0.0.1:" + file.read() + "/devtools/browser/fake"})
elif arguments == ["tab", "list"]:
    save()
    active = {"active": True, "targetId": page["tab"], "url": page["history"][page["at"]]}
    reply({"tabs": [{"active": False, "targetId": "other", "url": "https://other.test"}, active]})
elif arguments[:2] == ["tab", "new"]:
    page.update(tab="two", history=[rest[1]], at=0)
elif name == "screenshot":
    with open(rest[-1], "w") as file:
        json.dump(page, file)
    reply({"annotations": elements} if "--annotate" in rest else {})
elif name == "close":
    os.remove(page_file)
    reply({})
save()
while name == "open" and rest and os.path.exists(os.path.join(folder, "loading")):
    time.sleep(0.02)
reply({"url": page["history"][page["at"]]})
