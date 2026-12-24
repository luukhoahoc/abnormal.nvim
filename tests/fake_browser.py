#!/usr/bin/env python3
"""Stands in for agent-browser. A screenshot is not a real image but a description of the page, which is enough
to see when the panel draws it. The page is kept in $FAKE_BROWSER/page.json and every command in $FAKE_BROWSER/log."""
import json
import os
import sys

folder = os.environ["FAKE_BROWSER"]
page_file = os.path.join(folder, "page.json")
arguments = [argument for argument in sys.argv[3:] if argument != "--json"]
page = {"history": ["about:blank"], "at": 0, "scroll": 0, "text": "", "done": []}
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


name, rest = arguments[0], arguments[1:]
if name not in ("screenshot", "get"):
    with open(os.path.join(folder, "log"), "a") as file:
        file.write(" ".join(arguments) + "\n")
if os.path.exists(os.path.join(folder, "broken")):
    reply(error="Chrome not found. Run agent-browser install")
if name == "open":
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
elif name == "get":
    reply({"url": page["history"][page["at"]]})
elif name == "screenshot":
    with open(rest[-1], "w") as file:
        json.dump(page, file)
    reply({"annotations": elements} if "--annotate" in rest else {})
elif name == "close":
    os.remove(page_file)
    reply({})
save()
reply({"url": page["history"][page["at"]]})
