#!/usr/bin/env python3
"""Panther GUI: a read-only local dashboard of every project and Panther worktree
in ~/development. Standard library only. Listens on 127.0.0.1 so nothing leaves
this computer, and never returns secrets (database URLs are reduced to type and name).

    python3 gui/server.py [--port 4747] [--https-port N]

With a local name set up (~/.panther/domain, certificate in ~/.panther/tls), it also
serves https://<name>: on macOS a LaunchDaemon opens ports 443 and 80 on 127.0.0.1 and
hands them to this process, which runs as the user; port 80 redirects to https.
"""
import argparse, ctypes, json, os, re, socket, ssl, subprocess, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse

HERE = Path(__file__).resolve().parent
DEV_ROOT = Path(os.environ.get("PANTHER_DEV_ROOT", str(Path.home() / "development")))
SKIP = {"scratch", "reports"}
MARKER = ".panther-worktree.json"
MAX_PER_REPO = 3
STALE_DAYS = 7
DEP_DIRS = ("node_modules", ".venv", "venv", "vendor")
CONF = Path(os.environ.get("PANTHER_HOME", str(Path.home() / ".panther")))
_sizes = {}
_sizes_lock = threading.Lock()
_measuring = set()


def read_domain():
    try:
        d = (CONF / "domain").read_text().strip()
    except OSError:
        return None
    return d if re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", d) else None


DOMAIN = read_domain()
ALLOWED_HOSTS = {"localhost", "127.0.0.1", "::1"} | ({DOMAIN} if DOMAIN else set())


def run(args, cwd=None):
    try:
        return subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=20).stdout.strip()
    except Exception:
        return ""


def _measure(key):
    out = run(["du", "-sk", key])
    with _sizes_lock:
        old = _sizes.get(key)
        # A du that failed or timed out keeps the last good size instead of reporting 0.
        kb = int(out.split()[0]) if out else (old[1] if old else 0)
        _sizes[key] = (time.time(), kb)
        _measuring.discard(key)
    return kb


def size_kb(path, ttl=60):
    """Disk use of a folder in KB; du does not follow symlinks, so shared folders count once.
    A size older than ttl is returned as it is and measured again in the background,
    so a page load never waits on du once a folder has been measured."""
    key, now = str(path), time.time()
    with _sizes_lock:
        hit = _sizes.get(key)
        if hit and now - hit[0] < ttl:
            return hit[1]
        if hit:
            if key not in _measuring:
                _measuring.add(key)
                threading.Thread(target=_measure, args=(key,), daemon=True).start()
            return hit[1]
    return _measure(key)


def measuring():
    with _sizes_lock:
        return bool(_measuring)


def is_repo(d):
    return (d / ".git").exists()


def find_repos():
    if not DEV_ROOT.is_dir():
        return
    for d in sorted(DEV_ROOT.iterdir()):
        if not d.is_dir() or d.name.startswith(".") or d.name in SKIP:
            continue
        if is_repo(d):
            yield d, None
        else:  # a group folder such as ~/development/operify/<repo>
            for sub in sorted(d.iterdir()):
                if sub.is_dir() and not sub.name.startswith(".") and is_repo(sub):
                    yield sub, d.name


def read_env(path):
    env = {}
    try:
        for line in path.read_text(errors="ignore").splitlines():
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                k, v = line.split("=", 1)
                env[k.strip()] = v.strip().strip('"').strip("'")
    except OSError:
        pass
    return env


def describe_db(url):
    """Type and name only: never the credentials or host details."""
    if not url or url in ("replace-me",):
        return None
    if url.startswith(("postgres://", "postgresql://")):
        u = urlparse(url)
        local = (u.hostname or "localhost") in ("localhost", "127.0.0.1", "::1")
        return {"type": "postgres", "name": u.path.lstrip("/") or "?", "local": local}
    if url.startswith(("file:", "sqlite:")):
        return {"type": "sqlite", "name": os.path.basename(url.split(":", 1)[1].lstrip("/")) or "?", "local": True}
    return {"type": url.split(":", 1)[0], "name": "", "local": False}


def git_status(wt, base):
    dirty = len([l for l in run(["git", "status", "--porcelain"], wt).splitlines() if l.strip()])
    ahead = run(["git", "rev-list", "--count", "HEAD", "--not", base, "--remotes"], wt) if base else ""
    return dirty, int(ahead) if ahead.isdigit() else 0


def worktree_info(repo, path, now):
    m = {}
    try:
        m = json.loads((path / MARKER).read_text())
    except (OSError, ValueError):
        pass
    created = m.get("created") or int(path.stat().st_mtime)
    dirty, ahead = git_status(path, m.get("base_branch"))
    shared = [s for s in m.get("shared", []) if isinstance(s, str)]
    shared_detail = [{"path": s, "kb": size_kb(repo / s)} for s in shared]
    db = m.get("database") or {}
    age = int((now - created) // 86400)
    issues = []
    if not m:
        issues.append("no marker: not made by Panther")
    if dirty:
        issues.append(f"{dirty} uncommitted change(s)")
    if ahead:
        issues.append(f"{ahead} commit(s) not merged or pushed")
    if age >= STALE_DAYS:
        issues.append(f"{age} days old")
    return {
        "name": m.get("name") or path.name.split(".", 3)[-1],
        "folder": path.name,
        "path": str(path),
        "branch": m.get("branch") or run(["git", "branch", "--show-current"], path),
        "base_branch": m.get("base_branch", ""),
        "goal": m.get("goal", ""),
        "created": created,
        "age_days": age,
        "port": m.get("port"),
        "managed": bool(m),
        "shared": shared_detail,
        "copied_files": m.get("copied_files", []),
        "database": {"type": db.get("type", "none"), "name": db.get("name", "")},
        "kb": size_kb(path),
        "dirty": dirty,
        "ahead": ahead,
        "stale": age >= STALE_DAYS,
        "safe": bool(m) and not dirty and not ahead,
        "issues": issues,
    }


def shared_deps(repo, wts):
    """The parent's dependency folders: top-level ones, plus nested ones (monorepo apps) that worktrees link to."""
    root = repo.resolve()
    paths = {d for d in DEP_DIRS}
    paths.update(s["path"] for w in wts for s in w["shared"])
    found = []
    for rel in sorted(paths):
        p = repo / rel
        try:
            inside = p.resolve().is_relative_to(root)
        except (OSError, ValueError):
            inside = False
        if inside and p.is_dir() and not p.is_symlink():
            found.append(rel)
    return found


def repo_info(repo, group, now):
    env = read_env(repo / ".env") or read_env(repo / ".env.example")
    dbfiles = [f.name for f in sorted(repo.iterdir()) if f.suffix in (".db", ".sqlite", ".sqlite3") and f.is_file()]
    total = size_kb(repo)
    wts = [worktree_info(repo, p, now) for p in sorted(repo.parent.glob(f".panther.{repo.name}.*")) if p.is_dir()]
    deps = [{"path": d, "kb": size_kb(repo / d)} for d in shared_deps(repo, wts)]
    foreign = []
    for line in run(["git", "worktree", "list", "--porcelain"], repo).splitlines():
        if line.startswith("worktree "):
            p = line[9:]
            if p != str(repo) and not os.path.basename(p).startswith(".panther."):
                foreign.append(p)
    saved = sum(s["kb"] for w in wts for s in w["shared"])
    return {
        "name": repo.name,
        "group": group,
        "path": str(repo),
        "branch": run(["git", "branch", "--show-current"], repo),
        "port": env.get("PORT"),
        "database": describe_db(env.get("DATABASE_URL")),
        "db_files": dbfiles,
        "deps": deps,
        "kb": total,
        "deps_kb": sum(d["kb"] for d in deps),
        "has_readme": (repo / "README.md").is_file(),
        "has_claude": (repo / "CLAUDE.md").is_file(),
        "worktrees": wts,
        "worktrees_kb": sum(w["kb"] for w in wts),
        "saved_kb": saved,
        "foreign": foreign,
        "limit": MAX_PER_REPO,
    }


def state():
    now = time.time()
    repos = [repo_info(r, g, now) for r, g in find_repos()]
    wts = [w for r in repos for w in r["worktrees"]]
    return {
        "generated": int(now),
        "host": socket.gethostname().split(".")[0],
        "dev_root": str(DEV_ROOT),
        "stale_days": STALE_DAYS,
        "measuring": measuring(),
        "projects": repos,
        "totals": {
            "projects": len(repos),
            "worktrees": len(wts),
            "unsaved": sum(1 for w in wts if not w["safe"]),
            "stale": sum(1 for w in wts if w["stale"]),
            "repos_kb": sum(r["kb"] - r["deps_kb"] for r in repos),
            "deps_kb": sum(r["deps_kb"] for r in repos),
            "worktrees_kb": sum(r["worktrees_kb"] for r in repos),
            "saved_kb": sum(r["saved_kb"] for r in repos),
            "foreign": sum(len(r["foreign"]) for r in repos),
        },
    }


def host_ok(req):
    """Only answer requests addressed to this computer's own names (blocks DNS rebinding)."""
    h = (req.headers.get("Host") or "").strip().lower()
    h = h[1:].split("]")[0] if h.startswith("[") else h.split(":")[0]
    return h in ALLOWED_HOSTS


class Handler(BaseHTTPRequestHandler):
    def send(self, code, body, ctype):
        data = body.encode() if isinstance(body, str) else body
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if not host_ok(self):
            return self.send(421, "unknown host", "text/plain")
        path = urlparse(self.path).path
        if path in ("/", "/index.html"):
            self.send(200, (HERE / "index.html").read_bytes(), "text/html; charset=utf-8")
        elif path == "/api/state":
            self.send(200, json.dumps(state()), "application/json")
        else:
            self.send(404, "not found", "text/plain")

    def log_message(self, *args):
        pass


class Redirect(BaseHTTPRequestHandler):
    """Port 80: send every request to https://<name>."""
    def do_GET(self):
        if not host_ok(self):
            self.send_response(421)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        self.send_response(301)
        self.send_header("Location", f"https://{DOMAIN}{self.path}")
        self.send_header("Content-Length", "0")
        self.end_headers()

    do_HEAD = do_GET

    def log_message(self, *args):
        pass


class Server(ThreadingHTTPServer):
    daemon_threads = True
    tls = None

    def finish_request(self, request, client_address):
        if self.tls:  # TLS handshake in the request's own thread, so a slow client blocks no one
            try:
                request = self.tls.wrap_socket(request, server_side=True)
            except (ssl.SSLError, OSError):
                return
        try:
            super().finish_request(request, client_address)
        finally:
            if self.tls:
                try:
                    request.close()
                except OSError:
                    pass


def launchd_sockets(name):
    """Sockets launchd opened for this job (macOS LaunchDaemon "Sockets" key), or []."""
    try:
        lib = ctypes.CDLL("/usr/lib/libSystem.B.dylib")
        fn = lib.launch_activate_socket
    except (OSError, AttributeError):
        return []
    fn.restype = ctypes.c_int
    fn.argtypes = [ctypes.c_char_p, ctypes.POINTER(ctypes.POINTER(ctypes.c_int)), ctypes.POINTER(ctypes.c_size_t)]
    fds, cnt = ctypes.POINTER(ctypes.c_int)(), ctypes.c_size_t(0)
    if fn(name.encode(), ctypes.byref(fds), ctypes.byref(cnt)) != 0:
        return []
    socks = [socket.socket(fileno=fds[i]) for i in range(cnt.value)]
    lib.free.argtypes = [ctypes.c_void_p]
    lib.free(fds)
    return socks


def from_socket(sock, handler, tls=None):
    srv = Server(sock.getsockname()[:2], handler, bind_and_activate=False)
    srv.socket.close()
    srv.socket = sock
    srv.server_address = sock.getsockname()[:2]
    srv.tls = tls
    return srv


def bound(host, port, handler, tls=None):
    srv = Server((host, port), handler)
    srv.tls = tls
    return srv


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description="Panther GUI")
    ap.add_argument("--port", type=int, default=int(os.environ.get("PANTHER_GUI_PORT", 4747)))
    ap.add_argument("--https-port", type=int, default=0, help="also serve HTTPS on this port (testing, or systems without launchd)")
    ap.add_argument("--host", default="127.0.0.1")
    a = ap.parse_args()

    tls = None
    if DOMAIN:
        cert, key = CONF / "tls" / f"{DOMAIN}.pem", CONF / "tls" / f"{DOMAIN}-key.pem"
        if cert.is_file() and key.is_file():
            tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            tls.minimum_version = ssl.TLSVersion.TLSv1_2
            tls.load_cert_chain(str(cert), str(key))

    app = launchd_sockets("app")
    servers = [from_socket(app[0], Handler) if app else bound(a.host, a.port, Handler)]
    if tls:
        servers += [from_socket(s, Handler, tls) for s in launchd_sockets("https")]
        servers += [from_socket(s, Redirect) for s in launchd_sockets("http")]
        if a.https_port:
            servers.append(bound(a.host, a.https_port, Handler, tls))

    for srv in servers:
        scheme = "https" if srv.tls else "http"
        print(f"Panther GUI: {scheme}://{srv.server_address[0]}:{srv.server_address[1]} ({'redirect' if srv.RequestHandlerClass is Redirect else 'dashboard'})", flush=True)
    if DOMAIN and tls:
        print(f"Panther GUI name: https://{DOMAIN}", flush=True)
    for srv in servers[1:]:
        threading.Thread(target=srv.serve_forever, daemon=True).start()
    servers[0].serve_forever()
