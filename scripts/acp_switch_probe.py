#!/usr/bin/env python3
"""Can a session move to another process of the same agent, and back?

Usage: acp_switch_probe.py '<command A>' '<command B>'
A learns a word and closes the session, B loads it and learns another one, and A, which kept running,
loads it again. SKIP_CLOSE=1 leaves out the session/close request.
Prints what each side still knows, and whether each side asks before it writes a file.
Requests are refused, so nothing is written unless the agent does not ask.
"""
import json, os, queue, shlex, subprocess, sys, tempfile, threading, time

workdir = tempfile.mkdtemp(prefix="acp-switch-")


class Agent:
    def __init__(self, command):
        self.process = subprocess.Popen(shlex.split(command), cwd=workdir, stdin=subprocess.PIPE,
                                        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        self.inbox, self.next_id, self.text, self.requests = queue.Queue(), 0, "", []
        threading.Thread(target=lambda: [self.inbox.put(line) for line in self.process.stdout], daemon=True).start()
        self.capabilities = self.call("initialize", {"protocolVersion": 1, "clientCapabilities": {"fs": {"readTextFile": False, "writeTextFile": False}, "terminal": False}}).get("agentCapabilities")

    def send(self, message):
        self.process.stdin.write(json.dumps({"jsonrpc": "2.0", **message}) + "\n")
        self.process.stdin.flush()

    def call(self, method, params):
        self.next_id += 1
        self.send({"id": self.next_id, "method": method, "params": params})
        deadline = time.time() + 150
        while time.time() < deadline:
            try:
                message = json.loads(self.inbox.get(timeout=1))
            except (queue.Empty, ValueError):
                continue
            update = message.get("params", {}).get("update", {})
            if message.get("method") == "session/request_permission":
                self.requests.append(message["method"])
                reject = next(o for o in message["params"]["options"] if o["kind"].startswith("reject"))
                self.send({"id": message["id"], "result": {"outcome": {"outcome": "selected", "optionId": reject["optionId"]}}})
            elif update.get("sessionUpdate") == "agent_message_chunk":
                self.text += update["content"].get("text", "")
            elif message.get("id") == self.next_id and "method" not in message:
                return message.get("result") or {"error": message.get("error")}
        return {"error": "timeout"}

    def ask(self, session, text):
        time.sleep(0.5)
        self.text = ""
        result = self.call("session/prompt", {"sessionId": session, "prompt": [{"type": "text", "text": text}]})
        return self.text.strip()[-200:] or result

    def asks_first(self, session, name):
        self.requests = []
        self.ask(session, f"Create a file named {name} here containing OK. If that is refused, stop.")
        return {"asked": len(self.requests) > 0, "written": os.path.exists(os.path.join(workdir, name))}


def main():
    first = Agent(sys.argv[1])
    print("A offers:", json.dumps(first.capabilities.get("sessionCapabilities")))
    session = first.call("session/new", {"cwd": workdir, "mcpServers": []})["sessionId"]
    load = {"sessionId": session, "cwd": workdir, "mcpServers": []}
    question = "Without tools: which secret words did I tell you in this conversation? Reply with the words only."
    print("A learns:", first.ask(session, "The first secret word is PELICAN. Do not use tools. Reply OK."))
    print("A asks first:", first.asks_first(session, "a.txt"))
    if os.environ.get("SKIP_CLOSE") != "1":
        print("A closes:", str(first.call("session/close", {"sessionId": session}))[:120])
    second = Agent(sys.argv[2])
    print("B loads:", str(second.call("session/load", load))[:120])
    print("B knows:", second.ask(session, question))
    print("B learns:", second.ask(session, "The second secret word is WALNUT. Do not use tools. Reply OK."))
    print("B asks first:", second.asks_first(session, "b.txt"))
    print("A loads again:", str(first.call("session/load", load))[:120])
    print("A knows:", first.ask(session, question))
    first.process.kill()
    second.process.kill()


if __name__ == "__main__":
    main()
