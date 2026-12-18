"""plots [folder]: show the images of a folder in a browser, newest first; the page reloads every 5 s.

It listens on the loopback address only, and every URL starts with a random token: other users of the machine can
reach the port but cannot guess the path. Bring the port to your own browser with `ssh -L`.
Only image files directly in the folder are served; nothing else, no subfolders, no hidden files.
Python 3.6 or newer, standard library only.
"""
import hmac
import html
import http.server
import mimetypes
import os
import secrets
import socketserver
import sys
import urllib.parse

EXT = (".png", ".jpg", ".jpeg", ".gif", ".svg", ".webp", ".pdf")
PAGE = """<!doctype html><meta charset="utf-8"><meta http-equiv="refresh" content="5"><title>plots</title>
<style>body{font-family:sans-serif;margin:1em;background:#fafafa}img{max-width:100%%;border:1px solid #ccc;background:#fff}
h3{margin:1.2em 0 .3em;font-weight:normal}</style><p>%s, newest first</p>%s"""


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
            items = []
            for found, mtime in listed:
                link = "%s?t=%d" % (urllib.parse.quote(found), mtime)
                shown = '<a href="%s">open</a>' % link if found.lower().endswith(".pdf") else '<img src="%s">' % link
                items.append("<h3>%s</h3>%s" % (html.escape(found), shown))
            body = PAGE % (html.escape(self.folder), "".join(items) or "<p>no images yet</p>")
            return self.reply(200, "text/html; charset=utf-8", body.encode())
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
