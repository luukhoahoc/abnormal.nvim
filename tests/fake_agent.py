#!/usr/bin/env python3
"""An ACP agent without a model, so tests are fast and give the same result every time.

The first word of the prompt picks the behaviour:
  say <text>           streams the text back
  count <name> <n>     streams n lines, one every 10 ms
  edit <file>          asks before appending to the file, in omp's edit format
  run <command>        asks before a pretend shell command
  /echo                streams back everything the client sent along with the command
  context              streams back everything the client sent along with the prompt
  fail                 answers with an error
  die                  streams a word and exits
  /title               sends the session title, "Named <n>" on the nth request, and a line of chat
"""
import json
import os
import sys
import threading
import time

lock = threading.Lock()
answers = {}
sessions = {}
titles = {}
next_id = 1000


def send(message):
    with lock:
        sys.stdout.write(json.dumps({"jsonrpc": "2.0", **message}) + "\n")
        sys.stdout.flush()


def update(session, name, **fields):
    send({"method": "session/update", "params": {"sessionId": session, "update": {"sessionUpdate": name, **fields}}})


def say(session, text):
    update(session, "agent_message_chunk", content={"type": "text", "text": text})


def ask(session, tool_call):
    global next_id
    with lock:
        next_id += 1
        request = next_id
    event = answers[request] = threading.Event()
    options = [{"optionId": kind, "name": kind, "kind": kind} for kind in ("allow_once", "allow_always", "reject_once")]
    send({"id": request, "method": "session/request_permission",
          "params": {"sessionId": session, "toolCall": tool_call, "options": options}})
    event.wait(20)
    outcome = answers[request]
    return isinstance(outcome, dict) and outcome.get("optionId", "").startswith("allow")


def edit(session, name):
    call = f"{session}-edit"
    path = os.path.join(sessions[session], name)
    raw = {"input": f"@@:open {name}\n@@:find\none\n@@:after\nadded by {session}"}
    update(session, "tool_call", toolCallId=call, title="edit", kind="edit", status="pending", rawInput=raw)
    if not ask(session, {"toolCallId": call, "status": "pending", "rawInput": raw}):
        update(session, "tool_call_update", toolCallId=call, status="failed",
               content=[{"type": "content", "content": {"type": "text", "text": "The user refused"}}])
        return
    with open(path) as file:
        old = file.read()
    new = old.replace("one\n", f"one\nadded by {session}\n", 1)
    with open(path, "w") as file:
        file.write(new)
    update(session, "tool_call_update", toolCallId=call, status="completed",
           content=[{"type": "diff", "path": path, "oldText": old, "newText": new}])


def run(session, command):
    call = f"{session}-run"
    update(session, "tool_call", toolCallId=call, title="$ " + command, kind="execute", status="pending", rawInput={"command": command})
    allowed = ask(session, {"toolCallId": call, "title": command[:10], "kind": "execute", "status": "pending", "rawInput": {"command": command}})
    update(session, "tool_call_update", toolCallId=call, status="completed" if allowed else "failed",
           content=[{"type": "content", "content": {"type": "text", "text": "output"}}])


def prompt(request, session, message_parts):
    text = message_parts[0]["text"]
    word, _, rest = text.partition(" ")
    context = "".join(part.get("text", "") for part in message_parts)
    if word == "say":
        for piece in rest.split(" "):
            say(session, piece + " ")
    elif word == "count":
        name, count = rest.split()
        for index in range(int(count)):
            say(session, f"{name}-{index + 1}\n")
            time.sleep(0.01)
    elif word == "edit":
        edit(session, rest)
    elif word == "run":
        run(session, rest)
    elif word in ("context", "/echo"):
        say(session, context)
    elif word == "die":
        say(session, "last words")
        os._exit(1)
    elif word == "/title":
        titles[session] = titles.get(session, 0) + 1
        update(session, "session_info_update", title=f"Named {titles[session]}")
        say(session, "Session renamed")
    elif word == "fail":
        send({"id": request, "error": {"code": -32603, "message": "The fake agent failed"}})
        return
    send({"id": request, "result": {"stopReason": "end_turn"}})


for line in sys.stdin:
    message = json.loads(line)
    method, params, request = message.get("method"), message.get("params", {}), message.get("id")
    if method == "initialize":
        send({"id": request, "result": {"protocolVersion": 1, "agentCapabilities": {"loadSession": True}, "authMethods": []}})
    elif method == "session/new":
        session = f"fake-{len(sessions) + 1}"
        sessions[session] = params["cwd"]
        send({"id": request, "result": {"sessionId": session}})
    elif method == "session/load":
        session = params["sessionId"]
        sessions[session] = params["cwd"]
        update(session, "user_message_chunk", content={"type": "text", "text": "an old message"})
        say(session, "an old answer")
        send({"id": request, "result": {}})
    elif method == "session/prompt":
        threading.Thread(target=prompt, args=(request, params["sessionId"], params["prompt"]), daemon=True).start()
    elif request in answers and "result" in message:
        event, answers[request] = answers[request], message["result"].get("outcome", {})
        event.set()
    elif request is not None and method:
        send({"id": request, "result": {}})
