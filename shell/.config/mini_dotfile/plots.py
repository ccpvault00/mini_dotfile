"""plots [folder]: show the images of a folder in a browser: one large plot, the others as a strip on the right.

The page asks for the file list every 2 s and changes only when a file did, so nothing flickers; it follows the newest
plot until another one is picked (click, or the arrow keys).

It listens on the loopback address only, and every URL starts with a random token: other users of the machine can
reach the port but cannot guess the path. Bring the port to your own browser with `ssh -L`.
Only image files directly in the folder are served; nothing else, no subfolders, no hidden files.
Python 3.6 or newer, standard library only.
"""
import hmac
import http.server
import json
import mimetypes
import os
import secrets
import socketserver
import sys
import urllib.parse

EXT = (".png", ".jpg", ".jpeg", ".gif", ".svg", ".webp", ".pdf")
PAGE = """<!doctype html><meta charset="utf-8"><title>plots</title>
<style>
html,body{height:100%;margin:0}
body{display:flex;font-family:sans-serif;background:#fff;color:#333}
#main{flex:1;min-width:0;display:flex;flex-direction:column}
#bar{padding:6px 12px;font-size:14px;border-bottom:1px solid #ddd;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#bar a{margin-left:1em}
#view{flex:1;min-height:0;display:flex;align-items:center;justify-content:center}
#view img{max-width:100%;max-height:100%;object-fit:contain}
#side{width:190px;overflow-y:auto;background:#f0f0f0;border-left:1px solid #ccc;padding:6px;box-sizing:border-box}
.t{margin-bottom:8px;padding:4px;border:2px solid transparent;border-radius:4px;background:#fff;cursor:pointer;font-size:11px;word-break:break-all}
.t.on{border-color:#3b82f6}
.t img{display:block;width:100%;margin-bottom:2px}
</style>
<div id="main"><div id="bar"></div><div id="view"></div></div><div id="side"></div>
<script>
var items = [], last = "", picked = null, follow = true;
var bar = document.getElementById("bar"), view = document.getElementById("view"), side = document.getElementById("side");
function url(it) { return encodeURIComponent(it.name) + "?t=" + it.mtime; }
function isPdf(it) { return /\\.pdf$/i.test(it.name); }
function el(tag, text) { var e = document.createElement(tag); if (text) e.textContent = text; return e; }
function show() {
  var it = items.filter(function (i) { return i.name === picked; })[0];
  bar.textContent = ""; view.textContent = "";
  if (!it) { bar.textContent = "no images yet"; return; }
  bar.appendChild(el("b", it.name));
  bar.appendChild(el("span", "  (" + (items.indexOf(it) + 1) + " of " + items.length + ", newest first)"));
  var a = el("a", "open alone"); a.href = url(it); a.target = "_blank"; bar.appendChild(a);
  if (isPdf(it)) { var p = el("a", "PDF: open " + it.name); p.href = url(it); p.target = "_blank"; view.appendChild(p); }
  else { var img = el("img"); img.src = url(it); view.appendChild(img); }
  Array.prototype.forEach.call(side.children, function (t) { t.className = t.dataset.name === picked ? "t on" : "t"; });
}
function pick(name, byUser) {
  picked = name;
  if (byUser) follow = items.length > 0 && name === items[0].name;
  show();
  var on = side.querySelector(".on"); if (on && byUser) on.scrollIntoView({block: "nearest"});
}
function build() {
  side.textContent = "";
  items.forEach(function (it) {
    var t = el("div"); t.className = "t"; t.dataset.name = it.name;
    if (!isPdf(it)) { var img = el("img"); img.src = url(it); t.appendChild(img); }
    t.appendChild(el("span", it.name));
    t.onclick = function () { pick(it.name, true); };
    side.appendChild(t);
  });
  var still = items.some(function (i) { return i.name === picked; });
  pick(items.length && (follow || !still) ? items[0].name : picked, false);
}
function poll() {
  fetch("list.json", {cache: "no-store"}).then(function (r) { return r.text(); }).then(function (text) {
    if (text !== last) { last = text; items = JSON.parse(text); build(); }
  }).catch(function () {});
}
document.addEventListener("keydown", function (e) {
  var step = (e.key === "ArrowDown" || e.key === "ArrowRight") ? 1 : (e.key === "ArrowUp" || e.key === "ArrowLeft") ? -1 : 0;
  if (!step || !items.length) return;
  var i = items.map(function (x) { return x.name; }).indexOf(picked) + step;
  pick(items[Math.max(0, Math.min(items.length - 1, i))].name, true);
  e.preventDefault();
});
poll(); setInterval(poll, 2000);
</script>"""


def images(folder):
    """Image files directly in `folder`, newest first, as (name, mtime) pairs."""
    found = []
    for name in os.listdir(folder):
        path = os.path.join(folder, name)
        if not name.startswith(".") and name.lower().endswith(EXT) and os.path.isfile(path):
            found.append((name, os.stat(path).st_mtime))
    return sorted(found, key=lambda item: -item[1])


class Handler(http.server.BaseHTTPRequestHandler):
    folder = "."
    token = ""

    def log_message(self, *args):  # a quiet terminal: the URL stays in view
        pass

    def reply(self, status, kind, body):
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        parts = urllib.parse.unquote(urllib.parse.urlsplit(self.path).path).split("/")
        # ['', token, name]: anything else, a wrong token included, gets the same empty 404
        if len(parts) != 3 or not hmac.compare_digest(parts[1].encode(), self.token.encode()):
            return self.reply(404, "text/plain", b"")
        name = parts[2]
        listed = images(self.folder)
        if name == "":
            return self.reply(200, "text/html; charset=utf-8", PAGE.encode())
        if name == "list.json":
            rows = [{"name": found, "mtime": int(mtime * 1000)} for found, mtime in listed]
            return self.reply(200, "application/json", json.dumps(rows).encode())
        if name not in [found for found, _ in listed]:  # only names from the listing: no path can leave the folder
            return self.reply(404, "text/plain", b"")
        with open(os.path.join(self.folder, name), "rb") as handle:
            data = handle.read()
        return self.reply(200, mimetypes.guess_type(name)[0] or "application/octet-stream", data)


class Server(socketserver.ThreadingMixIn, socketserver.TCPServer):
    daemon_threads = True
    allow_reuse_address = True


def main():
    Handler.folder = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else ".")
    if not os.path.isdir(Handler.folder):
        sys.exit("plots: no such folder: " + Handler.folder)
    Handler.token = secrets.token_urlsafe(12)
    port = 20000 + os.getuid() % 20000  # the same port every time for one user, so one ssh forward keeps working
    try:
        server = Server(("127.0.0.1", port), Handler)
    except OSError:  # taken by a second `plots`, or by another user who guessed the number: any free port, said loudly
        server = Server(("127.0.0.1", 0), Handler)
        print("plots: WARNING: port %d is taken by another program, so this one uses port %d.\n"
              "  An ssh forward to %d reaches that other program: forward the new port before you open the URL,\n"
              "  or the token in it goes to the wrong place." % (port, server.server_address[1], port))
    print("plots of %s at:\n  http://127.0.0.1:%d/%s/\nCtrl+C stops it." % (Handler.folder, server.server_address[1], Handler.token))
    sys.stdout.flush()
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
