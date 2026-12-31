#!/usr/bin/env python3
"""A niri for tests: its IPC socket, with three workspaces on this output, one
on another, and four windows. It answers the event stream, does what a moved,
focused or closed window needs, and writes every action to a log.

    fake-niri.py SOCKET LOG

Window 4 ("Stuck") is never moved: niri said no.
"""
import json
import os
import socketserver
import sys
import threading

path, log = sys.argv[1], sys.argv[2]
lock = threading.Lock()
streams = []


def ws(i, idx, out, active=False):
    return {"id": i, "idx": idx, "name": None, "output": out, "is_urgent": False,
            "is_active": active, "is_focused": active and out == "HEADLESS-1", "active_window_id": None}


def win(i, title, app, space, col, tile, w, h):
    return {"id": i, "title": title, "app_id": app, "pid": 1, "workspace_id": space, "is_focused": i == 1,
            "is_floating": False, "is_urgent": False, "focus_timestamp": {"secs": 100 - i, "nanos": 0},
            "layout": {"pos_in_scrolling_layout": [col, tile], "tile_size": [w, h], "window_size": [int(w), int(h)],
                       "tile_pos_in_workspace_view": None, "window_offset_in_tile": [0.0, 0.0]}}


spaces = [ws(11, 1, "HEADLESS-1", True), ws(12, 2, "HEADLESS-1"), ws(13, 3, "HEADLESS-1"), ws(21, 1, "DP-9", True)]
windows = {w["id"]: w for w in (win(1, "Left", "labLeft", 11, 1, 1, 940.0, 1000.0), win(2, "Right", "labRight", 11, 2, 1, 940.0, 1000.0),
                                win(3, "Alone", "labAlone", 12, 1, 1, 940.0, 1000.0), win(4, "Stuck", "labStuck", 12, 2, 1, 460.0, 1000.0))}


def tell(event):
    for f in list(streams):
        try:
            f.write((json.dumps(event) + "\n").encode()); f.flush()
        except OSError:
            streams.remove(f)


def act(name, args):
    if name == "MoveWindowToWorkspace" and args["window_id"] != 4:
        w = windows[args["window_id"]]
        old = w["workspace_id"]
        w["workspace_id"] = args["reference"]["Id"]
        w["layout"]["pos_in_scrolling_layout"] = [1 + sum(1 for o in windows.values() if o is not w and o["workspace_id"] == w["workspace_id"]), 1]
        tell({"WindowOpenedOrChanged": {"window": w}})
        left = sorted((o for o in windows.values() if o["workspace_id"] == old), key=lambda o: o["layout"]["pos_in_scrolling_layout"][0])
        for n, o in enumerate(left):
            o["layout"]["pos_in_scrolling_layout"][0] = n + 1
        tell({"WindowLayoutsChanged": {"changes": [[o["id"], o["layout"]] for o in left]}})
    elif name == "FocusWorkspace":
        ref = args["reference"]
        got = [s for s in spaces if s["output"] == "HEADLESS-1" and (s["id"] == ref.get("Id") or s["idx"] == ref.get("Index"))]
        if got:
            tell({"WorkspaceActivated": {"id": got[0]["id"], "focused": True}})
    elif name == "CloseWindow" and args.get("id") in windows:
        del windows[args["id"]]
        tell({"WindowClosed": {"id": args["id"]}})


class Client(socketserver.StreamRequestHandler):
    def handle(self):
        for line in self.rfile:
            ask = json.loads(line)
            with lock:
                self.wfile.write(b'{"Ok":"Handled"}\n'); self.wfile.flush()
                if ask == "EventStream":
                    streams.append(self.wfile)
                    tell({"WorkspacesChanged": {"workspaces": spaces}})
                    tell({"WindowsChanged": {"windows": list(windows.values())}})
                elif isinstance(ask, dict) and "Action" in ask:
                    (name, args), = ask["Action"].items()
                    with open(log, "a") as f:
                        f.write(json.dumps([name, args]) + "\n")
                    act(name, args)


class Server(socketserver.ThreadingUnixStreamServer):
    daemon_threads = True


if os.path.exists(path):
    os.unlink(path)
Server(path, Client).serve_forever()
