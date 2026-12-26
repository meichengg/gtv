#!/usr/bin/env python3
"""thu.py <trang> <trình duyệt>[,…] [bài…] — thử GTV Lab trên máy này, trong hồ sơ trình duyệt tạm, chỉ khi không ai đang dùng máy.

Chạm phím hay chuột là dừng ngay; xong (hay dừng) thì trả lại bộ gõ và ứng dụng đang ở trước lúc đầu, đóng mọi thứ đã mở."""
import http.server, json, os, pathlib, queue, shutil, subprocess, sys, threading, time, urllib.parse
HERE = pathlib.Path(__file__).resolve().parent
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
    def __init__(self):
        self.text, self.at, self.ready, self.logs, self.cmds, self.timeline = "", 0, None, None, queue.Queue(), []
        me = self

        class H(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a): pass
            def _send(self, body, kind="application/json"):
                b = body.encode() if isinstance(body, str) else body
                self.send_response(200); self.send_header("Content-Type", kind + "; charset=utf-8"); self.send_header("Content-Length", str(len(b)))
                self.send_header("Cache-Control", "no-store"); self.end_headers(); self.wfile.write(b)
            def do_GET(self):
                p = urllib.parse.urlparse(self.path).path
                if p == "/cmd":
                    try: c = me.cmds.get(timeout=20)
                    except queue.Empty: c = {}
                    return self._send(json.dumps(c))
                f = HERE / "pages" / p.strip("/")
                return self._send(f.read_bytes(), "text/html") if f.is_file() else self._send("", "text/plain")
            def do_POST(self):
                d = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or "null"); p = self.path
                if p == "/text": me.text, me.at = d["t"], time.time(); me.timeline.append((time.time(), d["t"]))
                elif p == "/ready": me.ready = d
                elif p == "/log": me.logs = d
                self._send("{}")
        self.http = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H); self.port = self.http.server_port
        threading.Thread(target=self.http.serve_forever, daemon=True).start()

    def clear(self, text="", back=0):
        self.text, self.timeline = None, []
        self.cmds.put({"c": "clear", "text": text, "back": back})
        end = time.time() + 4
        while self.text != text and time.time() < end: time.sleep(0.01)
        return self.text == text

    def page_log(self):
        self.logs = None; self.cmds.put({"c": "log"}); end = time.time() + 3
        while self.logs is None and time.time() < end: time.sleep(0.02)
        return self.logs or []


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


def type_keys(bid, keys, ms):
    r = sh([DRV, bid, str(ms), keys], timeout=60, env=dict(os.environ, DRIVER_GUARD="1", DRIVER_HOLD="70", GTV_ID=ID, DRIVER_SOURCE="hid"))
    if r.returncode: raise Stop(f"mã {r.returncode}: {r.stderr.strip()[-200:]}")


def main():
    page, names = sys.argv[1], sys.argv[2].split(",")
    only = sys.argv[3:]
    sys.path.insert(0, str(HERE)); import bai
    tests = [t for t in bai.TESTS[page.split("?")[0].split(".")[0]] if not only or t[0] in only]
    need = float(os.environ.get("CHO", "75"))
    if idle() < need: print(f"máy đang có người dùng ({idle():.0f} giây trước): chưa chạy"); return 3
    source, app = sh([IS, "get"]).stdout.strip(), front()
    sh(["osascript", "-e", 'display notification "Chạm phím hay chuột là dừng ngay." with title "GTV đang tự thử trong cửa sổ riêng"'])
    bad = total = 0; prof = None
    try:
        for name in names:
            srv = Server(); bid, prof = launch(name, f"http://127.0.0.1:{srv.port}/{page}")
            end = time.time() + 40
            while not srv.ready and time.time() < end: time.sleep(0.1)
            if not srv.ready: print(f"{name}: trang không mở được"); close(prof) if prof else None; continue
            time.sleep(1.2); focus(prof, bid) if prof else None; time.sleep(0.6)
            print(f"== {name}: {srv.ready['how']} · {srv.ready['ua'][-46:]}", flush=True)
            for t in tests:
                nm, method, keys, want, ms = t[:5]; text, back = (t[5], t[6]) if len(t) > 6 else ("", 0)
                sh(["defaults", "write", ID, "method", "-int", "1" if method == "vni" else "0"]); sh(["notifyutil", "-p", "com.gtv.lab.reload"])
                if not sh([IS, "select", ID + ".vi"]).stdout.strip().endswith(ID + ".vi"): raise Stop("không chọn được GTV Lab")
                srv.clear(text, back); time.sleep(0.15)
                type_keys(bid, keys, ms); time.sleep(0.45 if "busy" not in page else 1.4)
                ok = srv.text == want; total += 1; bad += not ok
                extra = ""
                L = srv.page_log(); under = sorted({x[2] for x in L if x[1] == "gạch chân"})
                if not ok or os.environ.get("XEM"): extra = "\n      trang: " + " ".join(f"{a}:{b}{json.dumps(c, ensure_ascii=False) if c is not None else ''}" for a, b, c in L[-60:])
                print(f"  {'✓' if ok else '✗'} {nm:18} {srv.text!r}" + ("" if ok else f" — muốn {want!r}") + (f"  (gạch chân thoáng qua: {under})" if under else "") + extra, flush=True)
            if prof: close(prof); prof = None
    except Stop as e:
        print("DỪNG:", e)
    finally:
        if prof: close(prof)
        sh([IS, "select", source]); print(f"trả lại bộ gõ: {sh([IS, 'get']).stdout.strip()}")
        if app and app != front(): sh(["open", "-b", app])
    print(f"{total - bad}/{total} đỗ")
    return 1 if bad else 0


if __name__ == "__main__": sys.exit(main())
