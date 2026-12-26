#!/usr/bin/env python3
"""thu.py <trang> <trình duyệt>[,…] [bài…] — thử GTV Lab trên máy này, trong hồ sơ trình duyệt tạm, chỉ khi không ai đang dùng máy.

Chạm phím hay chuột là dừng ngay; xong (hay dừng) thì trả lại bộ gõ và ứng dụng đang ở trước lúc đầu, đóng mọi thứ đã mở."""
import http.server, json, os, pathlib, queue, shutil, subprocess, sys, threading, time, urllib.parse
HERE = pathlib.Path(__file__).resolve().parent
PAGES = HERE.parent / "lab"
WORK = pathlib.Path(os.environ.get("GTV_WORK", HERE.parent.parent / "build/local")) / "local/may"
ID = "com.gtv.inputmethod.GTVLab"
IS, DRV = str(WORK / "is"), str(WORK / "drv")
LOG = pathlib.Path.home() / "Library/Logs/GTV-debug.log"
BROWSERS = {
    "zen": ("app.zen-browser.zen", "/Applications/Zen.app", "gecko"), "librewolf": ("net.librewolf.librewolf", "/Applications/LibreWolf.app", "gecko"),
    "helium": ("net.imput.helium", "/Applications/Helium.app", "chromium"), "safari": ("com.apple.Safari", "/Applications/Safari.app", "safari"),
}


def sh(cmd, timeout=30, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, **kw)


def idle():
    """Giây kể từ lần cuối có người chạm máy (cả điều khiển từ xa)."""
    out = sh([str(WORK / "roi")]).stdout.split()
    return min(float(x) for x in out[:1]) if out else 0


class Server:
    """Máy chủ của trang thử, cùng giao thức với `_Web` ở tools/lab/run.py: trang gửi chữ của nó (POST /t), hỏi lệnh (GET /cmd)."""

    def __init__(self):
        self.text, self.ready, self.synced, self.cmd, self.timeline, self.notes, self.events = None, None, None, "", [], [], []
        me = self

        class H(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a): pass
            def _send(self, body, kind="text/plain"):
                self.send_response(200); self.send_header("Content-Type", kind + "; charset=utf-8"); self.send_header("Content-Length", str(len(body)))
                self.send_header("Cache-Control", "no-store"); self.end_headers(); self.wfile.write(body)
            def do_GET(self):
                p = urllib.parse.urlparse(self.path).path
                if p == "/cmd":
                    c, me.cmd = me.cmd, ""
                    return self._send(c.encode())
                f = PAGES / p.strip("/")
                return self._send(f.read_bytes(), "text/html") if f.suffix == ".html" and f.is_file() else self._send(b"")
            def do_POST(self):
                body = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode("utf-8", "replace"); p = self.path
                if p == "/t": me.text = body
                elif p == "/t?sync=1": me.synced = body
                elif p == "/tl": me.timeline = json.loads(body)
                elif p == "/note": me.notes.append(body)
                elif p == "/ev": me.events += body.splitlines()
                elif p == "/ready": me.ready = body
                self._send(b"")
        self.http = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H); self.port = self.http.server_port
        threading.Thread(target=self.http.serve_forever, daemon=True).start()

    def _wait(self, done, seconds):
        end = time.time() + seconds
        while not done() and time.time() < end: time.sleep(0.02)
        return done()

    def clear(self, text="", back=0):
        self.text, self.notes, self.events = None, [], []
        self.cmd = "clear:" + json.dumps({"text": text, "back": back}) if text else "clear"
        return self._wait(lambda: self.text == text, 4)

    def sync(self):
        self.synced, self.cmd = None, "sync"
        self._wait(lambda: self.synced is not None, 6)
        return self.synced


def launch(name, url):
    bid, app, kind = BROWSERS[name]
    prof = WORK / f"hs-{name}"
    if kind == "safari": sh(["open", "-a", app, url]); return bid, None
    shutil.rmtree(prof, ignore_errors=True); prof.mkdir(parents=True)
    exe = next((pathlib.Path(app) / "Contents/MacOS").iterdir()) if name != "zen" else pathlib.Path(app) / "Contents/MacOS/zen"
    if kind == "gecko":
        prefs = {"browser.shell.checkDefaultBrowser": False, "browser.aboutwelcome.enabled": False, "browser.startup.homepage_override.mstone": "ignore", "datareporting.policy.dataSubmissionEnabled": False,
                 "browser.tabs.warnOnClose": False, "app.update.auto": False, "browser.startup.page": 0, "zen.welcome-screen.seen": True, "toolkit.telemetry.enabled": False, "trailhead.firstrun.didSeeAboutWelcome": True, "browser.sessionstore.resume_from_crash": False}
        (prof / "user.js").write_text("".join(f"user_pref({json.dumps(k)}, {json.dumps(v)});\n" for k, v in prefs.items()))
        sh(["open", "-na", app, "--args", "-profile", str(prof), "-no-remote", "-new-instance", url])
    else:
        sh(["open", "-na", app, "--args", f"--user-data-dir={prof}", "--no-first-run", "--no-default-browser-check", "--disable-sync", "--new-window", url])
    return bid, prof


def pids(prof): return [int(p) for p in sh(["pgrep", "-f", str(prof)]).stdout.split()]


def close(prof):
    for sig in ("-TERM", "-KILL"):
        for p in pids(prof): sh(["kill", sig, str(p)])
        time.sleep(0.6 if sig == "-TERM" else 0.1)
    shutil.rmtree(prof, ignore_errors=True)


def front(): return sh(["lsappinfo", "info", "-only", "bundleid", sh(["lsappinfo", "front"]).stdout.strip()]).stdout.split('"')[-2:][0]


def focus(prof, bid):
    p = pids(prof)
    if p: sh(["osascript", "-e", f'tell application "System Events" to set frontmost of (first process whose unix id is {min(p)}) to true'])


class Stop(Exception): pass


def pick_lab():
    """Chọn GTV Lab. GTV tới 1.15.9 coi mã "…GTVLab" là của chính nó và chọn lại mình ngay: tắt tiến trình bộ gõ của nó ngay trước đó (chọn lại GTV thì macOS tự chạy nó lên)."""
    for _ in range(4):
        if sh([IS, "get"]).stdout.strip() == ID + ".vi": return
        sh(["pkill", "-x", "GTVInput"]); sh([IS, "select", ID + ".vi"]); time.sleep(0.25)
    if sh([IS, "get"]).stdout.strip() != ID + ".vi": raise Stop("không chọn được GTV Lab")


WATCH = None


def check_user():
    if WATCH and WATCH.poll() is not None: raise Stop("người dùng vừa chạm máy")


def pause(seconds):
    end = time.time() + seconds
    while time.time() < end: check_user(); time.sleep(0.05)


def type_keys(bid, keys, ms):
    check_user()
    r = sh([DRV, bid, str(ms), keys], timeout=60, env=dict(os.environ, DRIVER_GUARD="1", DRIVER_HOLD="70", GTV_ID=ID, DRIVER_SOURCE="hid"))
    if r.returncode: raise Stop(f"mã {r.returncode}: {r.stderr.strip()[-200:]}")


def main():
    page, names = sys.argv[1], sys.argv[2].split(",")
    only = sys.argv[3:]
    sys.path.insert(0, str(HERE)); sys.dont_write_bytecode = True; import bai
    tests = [t for t in bai.TESTS[page.split("?")[0].split(".")[0]] if not only or t[0] in only]
    need = float(os.environ.get("CHO", "75"))
    if idle() < need: print(f"máy đang có người dùng ({idle():.0f} giây trước): chưa chạy"); return 3
    source, app = sh([IS, "get"]).stdout.strip(), front()
    global WATCH
    WATCH = subprocess.Popen([DRV, "-", "0", ""], env=dict(os.environ, DRIVER_GUARD="watch"), stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    if WATCH.stdout.readline().strip() != "đang canh": print("không canh được người dùng: không chạy"); return 4
    sh(["osascript", "-e", 'display notification "Chạm phím hay chuột là dừng ngay." with title "GTV đang tự thử trong cửa sổ riêng"'])
    bad = total = 0; prof = None
    try:
        pick_lab()              # (trước khi mở trình duyệt: ô đang có focus không tự gắn sang bộ gõ mới chọn từ một tiến trình khác)
        for name in names:
            srv = Server(); bid, prof = launch(name, f"http://127.0.0.1:{srv.port}/{page}")
            end = time.time() + 40
            while not srv.ready and time.time() < end: pause(0.1)
            if not srv.ready: print(f"{name}: trang không mở được"); close(prof) if prof else None; continue
            pause(1.2); focus(prof, bid) if prof else None; pause(0.6)
            print(f"== {name}: {srv.ready[:24]}… {srv.ready[-46:]}", flush=True)
            for t in tests:
                nm, method, keys, want, ms = t[:5]; text, back = (t[5], t[6]) if len(t) > 6 else ("", 0)
                sh(["defaults", "write", ID, "method", "-int", "1" if method == "vni" else "0"]); sh(["notifyutil", "-p", "com.gtv.lab.reload"])
                pick_lab()
                type_keys(bid, "{RIGHT}", 30); pause(0.15)            # bài trước có thể dừng giữa một từ: phím mũi tên cho bộ gõ biết từ ấy đã hết, trước khi trang tự xoá
                if "fresh" in page:                 # như trang vừa mở
                    srv.ready, srv.cmd = None, "reload"
                    while not srv.ready and time.time() < end + 60 * tests.index(t) + 60: pause(0.05)
                    pause(0.5)
                srv.clear(text, back)
                pause(0.15)
                type_keys(bid, keys, ms); pause(0.45)
                got = srv.sync(); ok = got == want and not srv.notes; total += 1; bad += not ok
                extra = "\n      trang: " + "\n             ".join(e[:180] for e in srv.events[-60:]) if srv.events and (not ok or os.environ.get("XEM")) else ""
                print(f"  {'✓' if ok else '✗'} {nm:18} {got!r}" + ("" if got == want else f" — muốn {want!r}") + (f"  ({'; '.join(srv.notes[:3])})" if srv.notes else "") + extra, flush=True)
            if prof: close(prof); prof = None
    except Stop as e:
        print("DỪNG:", e)
    finally:
        sh([IS, "select", source])              # (trước hết: người dùng có thể đang gõ rồi)
        if WATCH.poll() is None: WATCH.kill()
        if prof: close(prof)
        sh([IS, "select", source]); print(f"trả lại bộ gõ: {sh([IS, 'get']).stdout.strip()}")
        if app and app != front(): sh(["open", "-b", app])
        if source.startswith("com.gtv.inputmethod.GTV."):
            for _ in range(20):
                if sh(["pgrep", "-x", "GTVInput"]).stdout.strip(): break
                time.sleep(0.1)
            else: sh(["open", "-g", str(pathlib.Path.home() / "Library/Input Methods/GTVInput.app")])
    print(f"{total - bad}/{total} đỗ")
    return 1 if bad else 0


if __name__ == "__main__": sys.exit(main())
