#!/usr/bin/env python3
"""Stands in for the Chromium of fake_browser.py. Sends the page as a picture whenever it changes, like the real one
does over its WebSocket, and ends when the page file is gone. Its port is kept in $FAKE_BROWSER/port."""
import base64
import json
import os
import socket
import threading
import time

folder = os.environ["FAKE_BROWSER"]
page_file = os.path.join(folder, "page.json")


def read_exactly(connection, count):
    received = b""
    while len(received) < count:
        more = connection.recv(count - len(received))
        if not more:
            raise ConnectionError
        received += more
    return received


def read_message(connection):
    head = read_exactly(connection, 2)
    assert head[0] == 0x81 and head[1] >= 0x80, "clients send whole, masked messages"
    length = head[1] - 0x80
    if length == 126:
        length = int.from_bytes(read_exactly(connection, 2), "big")
    mask = read_exactly(connection, 4)
    return json.loads(bytes(byte ^ mask[index % 4] for index, byte in enumerate(read_exactly(connection, length))))


def frame(kind, payload):
    size = len(payload)
    if size < 126:
        return bytes([kind, size]) + payload
    if size < 65536:
        return bytes([kind, 126]) + size.to_bytes(2, "big") + payload
    return bytes([kind, 127]) + size.to_bytes(8, "big") + payload


def serve(connection):
    try:
        request = b""
        while b"\r\n\r\n" not in request:
            request += connection.recv(4096)
        tab = request.split(b" ")[1].decode().rsplit("/", 1)[1]
        connection.sendall(b"HTTP/1.1 101 Switching Protocols\r\n\r\n")
        message = read_message(connection)
        assert message["method"] == "Page.startScreencast" and message["params"]["format"] == "png"
        connection.sendall(frame(0x89, b"ping"))
        head = read_exactly(connection, 2)
        assert head[0] == 0x8A, "a ping gets an answer"
        assert read_exactly(connection, head[1] - 0x80 + 4)[4:] == b"ping"
        sent = None
        while True:
            with open(page_file) as file:
                page = file.read()
            if page != sent and json.loads(page)["tab"] == tab:
                sent = page
                picture = {"data": base64.b64encode(page.encode()).decode(), "sessionId": 1}
                payload = json.dumps({"method": "Page.screencastFrame", "params": picture}).encode()
                # In two frames, which a WebSocket may always do.
                connection.sendall(frame(0x01, payload[:50]) + frame(0x80, payload[50:]))
                assert read_message(connection)["method"] == "Page.screencastFrameAck"
            time.sleep(0.02)
    except (OSError, ValueError):
        connection.close()


server = socket.create_server(("127.0.0.1", 0))
with open(os.path.join(folder, "port.new"), "w") as file:
    file.write(str(server.getsockname()[1]))
os.replace(os.path.join(folder, "port.new"), os.path.join(folder, "port"))
server.settimeout(0.05)
while os.path.exists(page_file):
    try:
        threading.Thread(target=serve, args=(server.accept()[0],), daemon=True).start()
    except TimeoutError:
        pass
os.remove(os.path.join(folder, "port"))
