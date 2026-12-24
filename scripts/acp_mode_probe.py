#!/usr/bin/env python3
"""Do modes change in the middle of a session?

Usage: acp_mode_probe.py '<command>' <ask-mode> <full-mode>
"""
import importlib.util, os, sys

sys.argv, arguments = [sys.argv[0]], sys.argv[1:]
spec = importlib.util.spec_from_file_location("switch", os.path.join(os.path.dirname(os.path.abspath(__file__)), "acp_switch_probe.py"))
switch = importlib.util.module_from_spec(spec)
spec.loader.exec_module(switch)

agent = switch.Agent(arguments[0])
opened = agent.call("session/new", {"cwd": switch.workdir, "mcpServers": []})
session = opened["sessionId"]
start = opened["modes"]["currentModeId"]
print("starts in", start, "of", [mode["id"] for mode in opened["modes"]["availableModes"]])
for index, mode in enumerate([arguments[1], arguments[2], arguments[1], start]):
    print(mode, agent.call("session/set_mode", {"sessionId": session, "modeId": mode}), agent.asks_first(session, f"{index}.txt"))
agent.process.kill()
