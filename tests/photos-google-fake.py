#!/usr/bin/env python3
"""A stand-in for the parts of Google that rime-photos-backup talks to, on 127.0.0.1. Nothing here reaches Google.

    photos-google-fake.py <folder>      prints its port; keeps what it was sent in <folder>/state.json

<folder>/orders holds words that make it misbehave: full, signedout, refuse-dng, drop-once, lose-create, busy-once.
It follows Google's own description of each call (docs/photos.md) and answers 400 to what that doesn't allow.
"""
import base64
import hashlib
import http.server
import json
import sys
import urllib.parse
from pathlib import Path

HERE = Path(sys.argv[1])
S = {"items": [], "drive": {}, "uploads": {}, "codes": {}, "calls": [], "revoked": 0, "sessions": {}, "most": 0}
ONCE = set()
SCOPES = ["https://www.googleapis.com/auth/" + s for s in ("photoslibrary.appendonly", "photospicker.mediaitems.readonly", "drive.file")]


def order(word):
    try:
        return word in (HERE / "orders").read_text().split()
    except OSError:
        return False


def once(word):
    if order(word) and word not in ONCE:
        ONCE.add(word)
        return True
    return False


class Google(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def answer(self, status, what=b"", **head):
        body = what if isinstance(what, bytes) else json.dumps(what).encode()
        self.send_response(status)
        for k, v in head.items():
            self.send_header(k.replace("_", "-"), str(v))
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
        (HERE / "state.part").write_text(json.dumps({k: v for k, v in S.items() if k != "uploads"}, default=str))
        (HERE / "state.part").replace(HERE / "state.json")

    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        h, got, kept = hashlib.sha256(), 0, b""
        while got < n:
            bite = self.rfile.read(min(65536, n - got))
            if not bite:
                break
            got += len(bite)
            h.update(bite)
            kept += bite
        return kept

    def do_GET(self): self.go("GET")
    def do_POST(self): self.go("POST")
    def do_PUT(self): self.go("PUT")
    def do_DELETE(self): self.go("DELETE")

    def go(self, method):
        u = urllib.parse.urlsplit(self.path)
        host, _, path = u.path[1:].partition("/")
        q = dict(urllib.parse.parse_qsl(u.query))
        body = self.body()
        S["calls"].append(f"{method} {host}/{path}")
        me = f"http://127.0.0.1:{self.server.server_port}"
        up = self.headers.get("X-Goog-Upload-Command")

        if host == "accounts.google.com":
            code = "code-" + str(len(S["codes"]))
            S["codes"][code] = q
            return self.answer(302, Location=q["redirect_uri"] + "?" + urllib.parse.urlencode({"code": code, "state": q["state"]}))
        if host == "oauth2.googleapis.com":
            f = dict(urllib.parse.parse_qsl(body.decode()))
            if path == "revoke":
                S["revoked"] += 1
                return self.answer(200, {})
            if f.get("grant_type") == "authorization_code":
                a = S["codes"].pop(f["code"], None)
                proof = base64.urlsafe_b64encode(hashlib.sha256(f["code_verifier"].encode()).digest()).rstrip(b"=").decode()
                if not a or proof != a["code_challenge"] or f["redirect_uri"] != a["redirect_uri"]:
                    return self.answer(400, {"error": "invalid_grant"})
                return self.answer(200, {"access_token": "at", "refresh_token": "rt", "expires_in": 3600, "scope": " ".join(SCOPES[:1] if order("untick") else SCOPES)})
            if f.get("refresh_token") != "rt" or order("signedout"):
                return self.answer(400, {"error": "invalid_grant"})
            return self.answer(200, {"access_token": "at", "expires_in": 3600})
        if self.headers.get("Authorization") != "Bearer at":
            return self.answer(401, {})
        if once("busy-once"):
            return self.answer(429, {"error": {"code": 429}})

        if host == "photoslibrary.googleapis.com" and path == "v1/uploads":
            if self.headers.get("X-Goog-Upload-Protocol") == "raw":
                token = f"token-{len(S['uploads'])}"
                S["uploads"][token] = {"data": body, "whole": True}
                return self.answer(200, token.encode())
            if up == "start":
                ident = f"up-{len(S['uploads'])}"
                S["uploads"][ident] = {"data": b"", "size": int(self.headers["X-Goog-Upload-Raw-Size"]), "whole": False}
                return self.answer(200, X_Goog_Upload_URL=f"{me}/photoslibrary.googleapis.com/v1/uploads?upload_id={ident}", X_Goog_Upload_Chunk_Granularity=262144)
            it = S["uploads"].get(q.get("upload_id"))
            if not it:
                return self.answer(404)
            if up == "query":
                return self.answer(200, X_Goog_Upload_Status="final" if it["whole"] else "active", X_Goog_Upload_Size_Received=len(it["data"]))
            if int(self.headers["X-Goog-Upload-Offset"]) != len(it["data"]) or "finalize" not in up and len(body) % 262144:
                return self.answer(400, b"wrong place")
            if once("drop-once"):
                it["data"] += body[:262144]         # the first part arrived, and then the line went
                self.close_connection = True
                self.connection.close()
                return None
            it["data"] += body
            if "finalize" in up:
                it["whole"] = len(it["data"]) == it["size"]
                return self.answer(200, q["upload_id"].encode()) if it["whole"] else self.answer(400)
            return self.answer(200)
        if host == "photoslibrary.googleapis.com" and path == "v1/mediaItems:batchCreate":
            out = []
            new = json.loads(body)["newMediaItems"]
            if len(new) > 50:
                return self.answer(400)
            for n in new:
                m = n["simpleMediaItem"]
                it = S["uploads"].get(m["uploadToken"])
                if not it or not it["whole"]:
                    out.append({"uploadToken": m["uploadToken"], "status": {"code": 3, "message": "Failed: There was an error while trying to create this media item."}})
                    continue
                if order("full"):
                    out.append({"uploadToken": m["uploadToken"], "status": {"code": 8, "message": "The remaining storage in the user's account is not enough to perform this operation."}})
                    continue
                if order("refuse-dng") and m["fileName"].endswith(".dng"):
                    out.append({"uploadToken": m["uploadToken"], "status": {"code": 3, "message": "NOT_IMAGE: There was an error while trying to create this media item."}})
                    continue
                h = hashlib.sha256(it["data"]).hexdigest()
                had = [i for i in S["items"] if i["token"] == m["uploadToken"]]
                if not had:
                    had = [{"id": f"item-{len(S['items'])}", "name": m["fileName"], "hash": h, "size": len(it["data"]), "token": m["uploadToken"]}]
                    S["items"] += had
                out.append({"uploadToken": m["uploadToken"], "status": {"message": "Success"}, "mediaItem": {"id": had[0]["id"], "productUrl": f"https://photos.google.com/lr/photo/{had[0]['id']}"}})
            if once("lose-create"):
                self.close_connection = True
                self.connection.close()
                return None
            return self.answer(200, {"newMediaItemResults": out})

        if host == "photospicker.googleapis.com":
            if path == "v1/sessions" and method == "POST":
                S["sessions"]["one"] = 0
                return self.answer(200, {"id": "one", "pickerUri": f"{me}/picker", "pollingConfig": {"pollInterval": "3s", "timeoutIn": "600s"}, "mediaItemsSet": False})
            if path == "v1/sessions/one" and method == "GET":
                S["sessions"]["one"] += 1
                return self.answer(200, {"id": "one", "mediaItemsSet": S["sessions"]["one"] > 2, "pollingConfig": {"pollInterval": "3s", "timeoutIn": "600s"}})
            if path == "v1/sessions/one" and method == "DELETE":
                S["sessions"]["one"] = -1
                return self.answer(200, {})
            if path == "v1/mediaItems":
                pics = [("../../.bad name.jpg", "PHOTO"), ("IMG 1.jpg", "PHOTO"), ("IMG 1.jpg", "PHOTO")]
                i = int(q.get("pageToken") or 0)
                name, kind = pics[i]
                return self.answer(200, {"mediaItems": [{"id": str(i), "createTime": "2024-05-06T07:08:09Z", "type": kind, "mediaFile": {"baseUrl": f"{me}/lh3.googleusercontent.com/{i}", "mimeType": "image/jpeg", "filename": name}}],
                                         **({"nextPageToken": str(i + 1)} if i + 1 < len(pics) else {})})
        if host == "lh3.googleusercontent.com":
            return self.answer(200, (HERE / "picked.jpg").read_bytes()) if path.endswith("=d") else self.answer(403)

        if host == "www.googleapis.com":
            if path == "drive/v3/about":
                used = sum(i["size"] for i in S["items"]) + sum(d["size"] for d in S["drive"].values())
                limit = 4_000_000_000_000
                return self.answer(200, {"storageQuota": {"limit": str(limit), "usage": str(int(limit * 0.9) if order("nearly") else 612_000_000_000 + used)}})
            if path == "drive/v3/files/generateIds":
                return self.answer(200, {"ids": [f"file-{len(S['drive'])}"]})
            if path == "drive/v3/files" and method == "GET":
                return self.answer(200, {"files": [{"id": i} for i, d in S["drive"].items() if d["folder"]]})
            if path == "drive/v3/files":
                S["drive"]["folder"] = {"name": json.loads(body)["name"], "folder": True, "size": 0}
                return self.answer(200, {"id": "folder"})
            if path == "upload/drive/v3/files" and method == "POST":
                m = json.loads(body)
                ident = "d-" + m["id"]
                S["uploads"][ident] = {"data": b"", "size": int(self.headers["X-Upload-Content-Length"]), "whole": False, **m}
                return self.answer(200, Location=f"{me}/www.googleapis.com/upload/drive/v3/files?upload_id={ident}")
            if path == "upload/drive/v3/files":
                it = S["uploads"][q["upload_id"]]
                span = self.headers["Content-Range"].removeprefix("bytes ").split("/")[0]
                if span != "*":
                    if int(span.split("-")[0]) != len(it["data"]):
                        return self.answer(400)
                    it["data"] += body
                if len(it["data"]) == it["size"]:
                    S["drive"][it["id"]] = {"name": it["name"], "folder": False, "size": it["size"], "in": it["parents"], "hash": hashlib.sha256(it["data"]).hexdigest()}
                    return self.answer(200, {"id": it["id"]})
                return self.answer(308, **({"Range": f"bytes=0-{len(it['data']) - 1}"} if it["data"] else {}))
        return self.answer(404)


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Google)
print(server.server_port, flush=True)
server.serve_forever()
