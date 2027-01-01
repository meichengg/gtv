#!/usr/bin/env python3
"""thu.py <trình duyệt>[,…] <kiểu trang>[,…] [mẫu tên bài…]   |   thu.py app sdl3,tk,cherrytree [mẫu tên bài…]   |   thu.py vscode ta,ce,pt [mẫu tên bài…] — các bài web của IME Lab, chạy ngay trên máy này với bộ gõ riêng "GTV Lab" (`ime.sh`).

Trình duyệt: zen librewolf firefox helium chrome brave (hồ sơ tạm, xoá sau khi xong). Kiểu trang: `PAGE_KINDS` của tools/lab/run.py, "-" là ô thường.
Chỉ chạy khi không ai chạm máy đủ CHO giây (mặc định 60); chạm phím hay chuột là dừng ngay, trả lại bộ gõ và ứng dụng đang ở trước lúc đầu.
PHIEN=<tên>: nhớ bài nào đã chấm xong trong phiên ấy; bị cắt ngang thì lượt sau làm tiếp chứ không làm lại. XEM=1: in cả sự kiện trang nhận và nhật ký bộ gõ của bài trượt. MS=<ms>: ép nhịp gõ. MU=1: bộ gõ không được báo cú click nào (như lúc điều khiển từ xa)."""
import fnmatch, json, os, pathlib, re, shlex, shutil, signal, subprocess, sys, tempfile, time
sys.dont_write_bytecode = True
HERE = pathlib.Path(__file__).resolve().parent
WORK = pathlib.Path(os.environ.get("GTV_WORK", HERE.parent.parent / "build/local")) / "local/may"
ID = "com.gtv.inputmethod.GTVLab"
MODE = ID + "." + os.environ.get("GTV_LAB_MODE", "vi")       # (macOS 27 đòi người dùng tự bật từng chế độ: chỉ còn ".en" thì dựng một bản thử đổi vai hai chế độ)
IS, DRV = str(WORK / "is"), str(WORK / "drv")
sys.path.insert(0, str(HERE.parent / "lab"))
import run as lab                           # chỉ dùng trang thử và bảng bài: các hàm đụng tới GTV đang cài hay tắt trình duyệt của người dùng thì không
lab.DRV, lab.KEY_LOG = DRV, WORK / "keys.log"
LIEN = os.environ.get("LIEN") == "1"        # người dùng đã giao hẳn máy: họ chạm vào cũng không dừng (chỉ gõ lại bài vừa bị lẫn phím của họ); vẫn không bao giờ gõ vào cửa sổ của họ
os.environ.update(DRIVER_GUARD="window" if LIEN else "1", DRIVER_HOLD="70", GTV_ID=ID, DRIVER_KEYLOG=str(lab.KEY_LOG), DRIVER_WINDOWS=str(WORK / "cua-so"), LAB_BIN=str(WORK))
QUIET = WORK / "quiet-owners.txt"            # (mỗi dòng một mã ứng dụng trên máy này mà cửa sổ không bao giờ nhận phím)
os.environ["DRIVER_QUIET"] = ",".join(QUIET.read_text(encoding="utf-8").split()) if QUIET.exists() else ""
sh = lab.sh
WATCH = None


class Stop(Exception): pass
class Skip(Exception): pass                 # bài bấm đúp một phím bổ trợ: ở máy thật đó là phím tắt chung của ứng dụng khác (driver mã 8)


PHIEN = WORK / f"phien-{os.environ['PHIEN']}.jsonl" if os.environ.get("PHIEN") else None


def left(browser, kind, tests):
    """Các bài chưa chấm trong phiên này (`PHIEN`)."""
    if not PHIEN or not PHIEN.exists(): return tests
    seen = {(r["browser"], r["kind"], r["test"]) for r in map(json.loads, PHIEN.read_text(encoding="utf-8").splitlines())}
    return [t for t in tests if (browser, kind, t[0]) not in seen]


def keep(rows, r):
    rows.append(r)
    if PHIEN:
        with open(PHIEN, "a", encoding="utf-8") as f: f.write(json.dumps(r, ensure_ascii=False) + "\n")
    return r


def give_back_whatever_happens(source):
    """Một tiến trình riêng canh lượt thử: lượt thử chết kiểu gì (hết giờ, kill -9) thì nó chọn lại bộ gõ của người dùng và đóng trình duyệt thử. (26/12/2026: `timeout` cắt một lượt giữa
    chừng, máy người dùng nằm lại ở GTV Lab năm phút.) Xong bình thường thì `finally` của `main` xoá tệp dấu trước, và nó chỉ việc thoát."""
    mark = WORK / "dang-thu"
    try: os.write(os.open(mark, os.O_CREAT | os.O_EXCL | os.O_WRONLY), source.encode())       # (hai lượt cùng lúc: chỉ một lượt được chạy)
    except FileExistsError: return None
    q = shlex.quote
    subprocess.Popen(["/bin/sh", "-c", f"while kill -0 {os.getpid()} 2>/dev/null; do sleep 0.3; done; [ -f {q(str(mark))} ] || exit 0; {q(IS)} select {q(source)}; pkill -TERM -f {q(str(WORK) + '/hs-')}; "
                      f"sleep 2; {q(IS)} select {q(source)}; rm -rf {q(str(WORK))}/hs-*; pgrep -x GTVInput >/dev/null || open -g {q(str(pathlib.Path.home() / 'Library/Input Methods/GTVInput.app'))}; rm -f {q(str(mark))}"], start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return mark


def check_user():
    if WATCH and WATCH.poll() is not None and not LIEN: raise Stop("người dùng vừa chạm máy")


def watch_user():
    global WATCH
    WATCH = subprocess.Popen([DRV, "-", "0", ""], env=dict(os.environ, DRIVER_GUARD="watch"), stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    return WATCH.stdout.readline().strip() == "đang canh"


def patient(work, bid, prof, name):
    """Một bài; máy đã giao hẳn (`LIEN`) thì cửa sổ khác chen vào hay người dùng chạm phím chỉ làm bài ấy được gõ lại, không dừng cả lượt."""
    for turn in range(60 if LIEN else 1):
        if LIEN and WATCH.poll() is not None: watch_user()
        try: r = work()
        except Stop as e:
            if not LIEN or "hết giờ" in str(e) or turn == 59: raise
            print(f"   (bài {name}: {e} — chờ rồi gõ lại)", flush=True); since = time.time()
            while time.time() - since < 900:
                time.sleep(2)
                if not pids(prof): raise
                if sh([DRV, "-", "0", "{WAIT1}"]).returncode == 7:
                    if time.time() - since < 25: continue
                    (WORK / "cua-so").unlink(missing_ok=True)          # (cửa sổ ấy ở lại đó: đưa trang thử lên trước, chữ có vào đúng trang không thì `must_hear` xem)
                if time.time() - since > 12 or lab.front() != bid: sh(["osascript", "-e", f'tell application "System Events" to set frontmost of (first process whose unix id is {pids(prof)[0]}) to true'])
                time.sleep(0.6)
                if lab.front() == bid: break
            pick_lab(); continue
        if not r["pass"] and LIEN and WATCH.poll() is not None and turn < 6: print(f"   (bài {name}: người dùng chạm máy giữa bài — gõ lại)", flush=True); continue
        return r


def pause(seconds):
    end = time.time() + seconds
    while time.time() < end: check_user(); time.sleep(0.04)


def drv(bid, keys, ms=45):
    check_user()
    r = sh([DRV, bid, str(ms), keys], timeout=90)
    if r.returncode == 8: raise Skip
    if r.returncode: raise Stop(f"driver mã {r.returncode}: {(r.stderr or r.stdout).strip()[-160:]}")


def pick_lab():
    """Chọn GTV Lab. KHÔNG BAO GIỜ tắt tiến trình bộ gõ của người dùng: tắt vài chục lần thì macOS thôi hẳn việc nối nó lại với các ứng dụng đang mở (28/12/2026: sau 614 lần, vài
    ứng dụng đang mở chỉ còn gõ ra số; IME Lab 52235525301: từ khoảng lần thứ 45 máy nằm lại ở bàn phím US)."""
    for _ in range(4):
        if sh([IS, "get"]).stdout.strip() == MODE: return
        sh([IS, "select", MODE]); time.sleep(0.25)
    if sh([IS, "get"]).stdout.strip() != MODE: raise Stop("không chọn được GTV Lab")


def launch(name, url):
    # (webkitapp: một WKWebView trong ứng dụng thử của riêng bộ thử — như các ứng dụng nhúng xterm.js trong WebKit.)
    path, bid = (str(WORK.parent / "webkitapp/GTVThuWebKit.app"), "com.gtv.thu.webkit") if name == "webkitapp" else lab.BROWSERS[name]
    prof = pathlib.Path(tempfile.mkdtemp(prefix=f"hs-{name}.", dir=WORK))
    if name == "webkitapp": args = [url, str(prof)]
    elif name in lab.CHROMIUMS:
        args = [f"--user-data-dir={prof}", "--no-first-run", "--no-default-browser-check", "--disable-sync", "--new-window", url]
        if os.environ.get("CUASO"): args[1:1] = [f"--window-size={os.environ['CUASO'].split('@')[0]}", f"--window-position={(os.environ['CUASO'] + '@60,60').split('@')[1]}"]        # (CUASO=1100,800@40,60: cỡ và chỗ của cửa sổ thử)
    else:
        prefs = lab.FIREFOX_PREFS | ({"privacy.resistFingerprinting": False} if name == "librewolf" else {})
        (prof / "user.js").write_text("".join(f"user_pref({json.dumps(k)}, {json.dumps(v)});\n" for k, v in prefs.items()))
        args = ["-profile", str(prof), "-no-remote", "-new-instance", url]
    sh(["open", "-na", path, "--args", *args])
    return bid, prof


def pids(prof): return sorted(int(p) for p in sh(["pgrep", "-f", str(prof)]).stdout.split())


def close(prof):
    for sig in ("-TERM", "-KILL"):
        for p in pids(prof): sh(["kill", sig, str(p)])
        time.sleep(0.5 if sig == "-TERM" else 0.1)
    shutil.rmtree(prof, ignore_errors=True)


def ask(web, cmd):
    web.cmd = cmd
    end = time.time() + 4
    while (web.cmd or not web.done()) and time.time() < end: pause(0.03)


def clear(web, out):
    web.cmd = "clear"; end = time.time() + 6
    while (web.cmd or lab.read_text(out) != "" or not web.done()) and time.time() < end: pause(0.03)
    pause(0.15)


# --- Ứng dụng tự vẽ (không phải trình duyệt)
def app_tests(app):
    if app == "swingattach": return [t for t in lab.JAVA_HELPER_TESTS if "{FOCUS" not in t[2]]
    direct = lab.DELETE_RETYPE_TESTS + lab.LAST_TESTS + lab.CARET_TESTS
    tests = lab.SELFDRAWN_TESTS + direct
    return [t for t in tests if app == "cherrytree" or not re.search(r"\{(OPT|CMD|HOME|END|UP|DOWN)", t[2])]


def gtk_app():
    """Ô thử GTK 3 (`gtk_field.c`), chạy bằng bộ GTK của CherryTree trên máy này."""
    lib = pathlib.Path("/Applications/CherryTree.app/Contents/Resources/lib")
    home, exe = WORK / "gtk", WORK / "gtk/MacOS/gtk_field"
    if not (lib / "libgtk-3.0.dylib").exists(): return None
    src = HERE / "gtk_field.c"
    if not exe.exists() or exe.stat().st_mtime < src.stat().st_mtime:
        exe.parent.mkdir(parents=True, exist_ok=True)
        if not (home / "Resources").exists(): (home / "Resources").symlink_to(lib.parent)          # (các thư viện ấy tìm nhau theo @executable_path/../Resources)
        r = sh(["clang", "-O1", "-w", "-o", str(exe), str(src)] + [str(lib / f"lib{n}.dylib") for n in ("gtk-3.0", "gobject-2.0.0", "glib-2.0.0", "pango-1.0.0")], timeout=60)
        if r.returncode: raise Stop("không dựng được ô GTK: " + r.stderr[-300:])
    (home / "immodules.cache").write_text(f'"{lib}/gtk-3.0/3.0.0/immodules/im-quartz.so"\n"quartz" "Mac OS X Quartz" "gtk30" "" "ja:ko:zh:*"\n\n')
    return [str(exe)]


def swing_app():
    """Ô chữ Swing của phòng thử, chạy bằng một JDK gốc có sẵn trên máy; GTV Lab tự nạp trợ thủ của nó vào máy ảo ấy."""
    jdks = sorted(pathlib.Path.home().glob(".local/share/mise/installs/java/sapmachine-*/bin/java")) + sorted(pathlib.Path("/Library/Java/JavaVirtualMachines").glob("*/Contents/Home/bin/java"))
    return [str(jdks[-1]), str(HERE.parent / "lab/SwingField.java")] if jdks else None


class App:
    """Một ứng dụng thử: tiến trình riêng, xoá và đọc chữ qua tệp (`tools/lab/*_field.*`), hay CherryTree — bản CHÉP của ứng dụng trên máy này, thư mục nhà và tài liệu tạm."""
    def __init__(self, app):
        self.app, self.out = app, WORK / f"o-{app}.txt"
        for suffix in ("", ".ready", ".clear"): pathlib.Path(str(self.out) + suffix).unlink(missing_ok=True)
        if app == "cherrytree":
            home = self.home = pathlib.Path(tempfile.mkdtemp(prefix="hs-ct.", dir=WORK)); self.out = home / "thu.ctd"
            self.out.write_text('<?xml version="1.0" encoding="UTF-8"?>\n<cherrytree><node name="thu" unique_id="1" prog_lang="plain-text" tags="" readonly="0" custom_icon_id="0" is_bold="0" foreground="" ts_creation="1" ts_lastsave="1"><rich_text>x</rich_text></node></cherrytree>\n')
            copy = home / "CherryTree.app"; sh(["cp", "-cR", "/Applications/CherryTree.app", str(copy)]) if sh(["df", "--output=target", str(home)]).returncode else None
            if not copy.exists(): sh(["ditto", "/Applications/CherryTree.app", str(copy)], timeout=120)
            env = {"HOME": str(home), "XDG_CONFIG_HOME": str(home / "c"), "XDG_DATA_HOME": str(home / "d"), "XDG_CACHE_HOME": str(home / "k"), "PATH": os.environ["PATH"], "TMPDIR": str(home)}
            self.proc, self.bundle = subprocess.Popen([str(copy / "Contents/MacOS/CherryTree"), str(self.out)], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL), "net.giuspen.CherryTree"
        else:
            self.home = None
            cmd = gtk_app() if app.startswith("gtk") else swing_app() if app == "swingattach" else lab.self_drawn_app(app)
            if not cmd: raise Stop(f"không dựng được ứng dụng thử {app}")
            env = os.environ | ({"GTK_IM_MODULE_FILE": str(WORK / "gtk/immodules.cache")} if app.startswith("gtk") else {})
            self.proc = subprocess.Popen(cmd + [str(self.out)] + (["entry"] if app == "gtkentry" else []), env=env, stdout=subprocess.DEVNULL, stderr=open(WORK / "o-app.err", "w"))
            self.bundle = "org.python.python" if app == "tk" else ("com.sap.openjdk.java" if "sapmachine" in cmd[0] else "net.java.openjdk.java") if app == "swingattach" else ""
        self.bid = f"pid:{self.proc.pid}"

    def wait(self):
        ready, end = pathlib.Path(str(self.out) + ".ready"), time.time() + 60
        while time.time() < end and not (ready.exists() if not self.home else front_pid() == self.proc.pid): pause(0.1)
        pause(6 if self.home else 0.5)
        sh(["osascript", "-e", f'tell application "System Events" to set frontmost of (first process whose unix id is {self.proc.pid}) to true'])
        pause(0.6)
        if self.home:
            drv(self.bid, "{WIN:0.65,0.45}", 60); pause(0.8)

    def clear(self):
        if self.home: drv(self.bid, "{CMDA}{WAIT200}{BS}{WAIT1700}", 60); return
        if self.app.startswith("sdl"): drv(self.bid, "{TAB}", 60)               # (ô thử không báo con trỏ: phím này cho bộ gõ biết ô sắp khác đi, như ⏎ gửi tin ở ứng dụng thật)
        pathlib.Path(str(self.out) + ".clear").write_text("1"); end = time.time() + 5
        while (pathlib.Path(str(self.out) + ".clear").exists() or lab.read_text(self.out) != "") and time.time() < end: pause(0.03)

    def text(self):
        if self.home:
            pause(1.7); drv(self.bid, "{CMDS}", 60); pause(0.8)
            m = re.findall(r"<rich_text[^>]*>(.*?)</rich_text>", self.out.read_text(encoding="utf-8"), re.S)
            import html; return html.unescape("".join(m))
        return lab.read_text(self.out)

    def close(self):
        self.proc.terminate()
        try: self.proc.wait(3)
        except subprocess.TimeoutExpired: self.proc.kill()
        if self.home: shutil.rmtree(self.home, ignore_errors=True)


def window_of(pid):
    """Số hiệu cửa sổ lớn nhất của tiến trình (để chụp đúng cửa sổ thử, không chụp gì khác trên màn hình)."""
    code = f'import CoreGraphics; let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], 0) as! [[String: Any]]; let w = l.filter {{ $0["kCGWindowOwnerPID"] as? Int == {pid} }}.max {{ a, b in func s(_ x: [String: Any]) -> Double {{ let d = x["kCGWindowBounds"] as! [String: Double]; return d["Width"]! * d["Height"]! }}; return s(a) < s(b) }}; print(w?["kCGWindowNumber"] as? Int ?? 0)'
    return sh(["swift", "-e", code], timeout=60).stdout.strip() or "0"


def front_pid():
    out = sh(["lsappinfo", "info", "-only", "pid", sh(["lsappinfo", "front"]).stdout.strip()]).stdout
    return int((re.search(r"=\s*(\d+)", out) or [0, 0])[1])


class Code:
    """VS Code thật, một tiến trình riêng với hồ sơ tạm: ba ô chữ trong một webview (khung chat của các extension cũng ở đó: không cho bộ gõ biết con trỏ đứng đâu). Các ô tìm kiếm của chính nó thì không thử ở
    đây: đọc chữ của chúng phải mượn bảng nhớ tạm của người dùng. Phím chỉ được vào đúng tiến trình này ("pid:"), không bao giờ vào cửa sổ VS Code của người dùng."""
    bundle = lab.VSCODE_ID
    def __init__(self):
        self.home = pathlib.Path(tempfile.mkdtemp(prefix="hs-code.", dir=WORK)); self.serial = 0
        self.ext, work, user = self.home / "ext", self.home / "work", self.home / "profile/User"
        for d in (self.ext, work, user): d.mkdir(parents=True)
        for f, body in lab.VSCODE_UI_EXT.items(): (self.ext / f).write_text(body, encoding="utf-8")
        (user / "settings.json").write_text(json.dumps({"workbench.startupEditor": "none", "security.workspace.trust.enabled": False, "telemetry.telemetryLevel": "off", "update.mode": "none", "window.restoreWindows": "none",
            "workbench.tips.enabled": False, "extensions.ignoreRecommendations": True, "chat.commandCenter.enabled": False, "window.commandCenter": False, "workbench.secondarySideBar.defaultVisibility": "hidden"}))
        sh(["open", "-na", lab.VSCODE, "--args", f"--user-data-dir={self.home / 'profile'}", f"--extensionDevelopmentPath={self.ext}", "--disable-extensions", "--skip-welcome", "--skip-release-notes",
            "--disable-workspace-trust", "--new-window", str(work)])

    def wait(self):
        end = time.time() + 60
        while time.time() < end and not pids(self.home): pause(0.2)
        self.pid = pids(self.home)[0]; self.bid = f"pid:{self.pid}"; self.box = None
        while time.time() < end and front_pid() != self.pid: pause(0.2)
        pause(9)
        self.enter("ta"); self.box = bounds(self.pid)

    def enter(self, kind):
        self.serial += 1; (self.ext / "kind.txt").write_text(f"{kind} {self.serial}"); end = time.time() + 12
        while not (lab.read_text(self.ext / "ready.txt") or "").startswith(f"{self.serial} "):
            if time.time() > end: raise Stop(f"ô {kind} không sẵn sàng")
            pause(0.05)

    def keys(self, keys):
        """Chỗ bấm của bảng bài tính theo màn hình 1024×768 của phòng thử (cửa sổ từ (0, 30)): nút gửi là khoảng trống dưới ba ô, cuối dòng đầu của ô "ta" thì cách góc cửa sổ như nhau."""
        x, y, w, h = self.box
        return keys.replace("{CLICK:500,420}", f"{{CLICK:{x + w * 0.6:.0f},{y + h * 0.7:.0f}}}").replace("{CLICK:600,106}", f"{{CLICK:{x + 600:.0f},{y + 76:.0f}}}")

    def close(self): close(self.home)


def bounds(pid):
    out = sh(["osascript", "-e", f'tell application "System Events" to tell (first process whose unix id is {pid}) to get {{position, size}} of window 1']).stdout
    v = [float(n) for n in re.findall(r"-?\d+(?:\.\d+)?", out)]
    if len(v) != 4: raise Stop(f"không biết cửa sổ thử nằm ở đâu ({out.strip()!r})")
    return v


def code_tests(kind): return lab.VSCODE_UI_TESTS + lab.VSCODE_UI_SEND + (lab.VSCODE_UI_CLICK if kind == "ta" else [])


def one_code(c, kind, t):
    test, method, keys, want, ms = t[:5]
    sh(["defaults", "write", ID, "method", "-int", "1" if method == "vni" else "0"]); sh(["notifyutil", "-p", "com.gtv.lab.reload"]); pick_lab()
    c.enter(kind); pause(1.0); mark = lab.log_mark(); drv(c.bid, c.keys(keys), ms); pause(0.9); must_hear(mark, c.bundle)
    log = lab.log_since(mark).replace("\0", ""); got = lab.read_text(c.ext / "out.txt")
    r = {"browser": "vscode", "kind": kind, "test": test, "final": got, "expect": want, "pass": got == want and "\x7f" not in (got or ""), "hidden": log.count("(không có trên màn hình)")} | lab.web_flash(mark)
    if r["raw_flash"]: r["info"] = f"chữ thô hiện ra {r['raw_flash']} lần"
    if (not r["pass"] or r["raw_flash"]) and os.environ.get("XEM"): r["log"] = [l.split(" ", 1)[-1][:220] for l in log.splitlines() if "phím " in l or "session" in l or "ô web" in l or "hỏi đồng bộ" in l][:90]
    return r


def one_app(a, t):
    test, method, keys, want, ms = t[:5]
    sh(["defaults", "write", ID, "method", "-int", "1" if method == "vni" else "0"]); sh(["notifyutil", "-p", "com.gtv.lab.reload"]); pick_lab(); pause(0.15)
    a.clear(); pause(0.1); mark = lab.log_mark()
    first, ret, rest = keys.partition("{RET}")
    if ret and first: drv(a.bid, first, ms); must_hear(mark, a.bundle); keys = ret + rest
    drv(a.bid, keys, ms); pause(0.6); must_hear(mark, a.bundle)
    if os.environ.get("CHUP"): sh(["screencapture", "-x", "-o", "-l", str(window_of(a.proc.pid)), str(WORK / f"anh-{a.app}-{test}.png")])       # (CherryTree không ghi tệp ngay: xem bằng mắt)
    if a.app == "swingattach":              # (Java có lúc khựng cả giây mỗi phím: đợi chữ đứng yên)
        want_keys = len(re.sub(r"\{[^}]*\}", "", ret + rest if ret and first else keys)) + (len(first) if ret else 0)
        end, still, got = time.time() + 25, time.time(), a.text()
        while time.time() < end and (time.time() - still < 0.9 or len(re.findall(r"phím \d+ '", lab.log_since(mark).replace("\0", ""))) < want_keys):
            pause(0.1); now = a.text()
            if now != got: got, still = now, time.time()
    log = lab.log_since(mark).replace("\0", ""); got = a.text()
    composed = sum("[soạn (marked)" in l for l in log.splitlines())
    r = {"browser": a.app, "kind": "", "test": test, "final": got, "expect": want, "pass": want is None or (got == want and not composed)}
    if composed: r["info"] = f"{composed} phím bị soạn từng từ (gạch chân)"
    if not r["pass"] and os.environ.get("XEM"): r["log"] = [l.split(" ", 1)[-1][:200] for l in log.splitlines() if "phím " in l or "session" in l][:60]
    return r


def heard(mark, bid):
    """Phím của bài có tới trình duyệt thử không — theo chính bộ gõ (nó ghi ứng dụng nào nhận từng phím); tới ứng dụng khác là dừng ngay."""
    apps = re.findall(r"phím \d+ '.*?' (\S*) ?\[", lab.log_since(mark).replace("\0", ""))
    for a in apps:
        if a != bid: raise Stop(f"phím thử đang vào {a}")
    return bool(apps)


def raw_ms(timeline):
    """Con số của phím dấu (VNI) hay ký tự xoá nằm lộ trên trang lâu nhất bao nhiêu mili giây liền: dưới một khung hình thì mắt không thấy."""
    longest = since = 0
    for i, (t, text) in enumerate(timeline):
        lies = bool(re.search(r"[^\W\d_][1-9]|\x7f", text))
        if lies and not since: since = t
        if since and (not lies or i == len(timeline) - 1): longest, since = max(longest, t - since), 0
    return longest


def must_hear(mark, bid):
    end = time.time() + 2
    while not heard(mark, bid):
        if time.time() > end: raise Stop("trình duyệt thử không nhận được phím nào: có thứ khác đang giữ bàn phím")
        pause(0.03)


def viet_hoa(w):
    """Chữ trong tài liệu khi trang tự viết hoa đầu câu (`gdocs.html?hoa=1`): chỉ từ nào đã hết."""
    ps = w.split("\u23ce"); big = lambda m: m.group(1) + m.group(2)[0].upper() + m.group(2)[1:]
    for i, p in enumerate(ps):
        p = re.sub(r"(^|\. )([^ .,]+)(?=[ .,])", big, p)
        ps[i] = p if i == len(ps) - 1 else re.sub(r"(^|\. )([^ .,]+)$", big, p)
    return "\u23ce".join(ps)


def one(bid, name, kind, web, out, ready, t):
    """Một bài, theo đúng trình tự của `run_apps`."""
    test, method, keys, want, ms = t[:5]
    if "hoa" in kind and want is not None: want = [viet_hoa(w) for w in (want if isinstance(want, list) else [want])]
    if kind.startswith("docsfreshsan") and want is not None and "{CMDA}" not in keys:        # (tài liệu có sẵn chữ, con trỏ đứng giữa: `gdocs.html?san=…`)
        want = ["Nam " + w + "nay trời đẹp" for w in (want if isinstance(want, list) else [want])]
    cold = keys.startswith("{COLD}"); keys = keys.removeprefix("{COLD}").removeprefix("{NOPLACE}")
    sh(["defaults", "write", ID, "method", "-int", "1" if method == "vni" else "0"])
    sh(["defaults", "write", ID, "labGeckoProof", "-string", "none"] if cold or t[2].startswith("{NOPLACE}") else ["defaults", "delete", ID, "labGeckoProof"])
    sh(["notifyutil", "-p", "com.gtv.lab.reload"]); pick_lab(); pause(0.1)
    if kind == "slate" or kind.startswith(("wterm", "xterm", "docs")) or kind.removesuffix("slow") in lab.EDITORS: drv(bid, "{RIGHT}", 30); pause(0.1)
    if kind.startswith("docsfresh"):
        ready.unlink(missing_ok=True); web.cmd = "reload"; end = time.time() + 20
        while not ready.exists() and time.time() < end: pause(0.05)
        pause(0.6)
    clear(web, out)
    if cold and not kind.startswith("docsfresh"): ask(web, "blur"); pause(0.3); ask(web, "refocus"); pause(0.3)
    web.notes = []; mark = lab.log_mark(); ev = pathlib.Path(str(out) + ".ev"); ev.unlink(missing_ok=True)
    for i, part in enumerate(keys.split("{BACK}")):
        if i: pause(0.5); ask(web, "blur"); pause(0.3); ask(web, "refocus"); pause(0.3)
        for j, piece in enumerate(re.split(r"\{AT:(\w:\d+)\}", part)):
            if j % 2: f, n = piece.split(":"); drv(bid, "{CLICK:%s,%s}" % web.spot(f, int(n)), 60); pause(0.25)
            elif piece:
                piece = web.inline(piece)
                # ⏎ chỉ được bấm khi trang vừa nhận được phím: chữ thử mà rơi vào ô hỏi của ứng dụng khác thì ⏎ là gửi nó đi.
                first, ret, rest = piece.partition("{RET}")
                if ret and first and not heard(mark, bid):
                    drv(bid, first, int(os.environ.get("MS", ms))); must_hear(mark, bid); piece = ret + rest
                elif ret: must_hear(mark, bid)
                drv(bid, piece, int(os.environ.get("MS", ms)))
    pause(0.6)
    must_hear(mark, bid)
    got = web.sync()
    if kind.endswith("slow"):               # trang còn đang xử lý phím dồn, và bộ gõ sửa phần còn nợ 1,1 giây sau phím cuối (`Session.webDebtWatch`): đọc khi chữ đã đứng yên
        end = time.time() + 7; still = time.time()
        while time.time() < end and time.time() - still < 1.7:
            pause(0.1); now = web.sync()
            if now != got: got, still = now, time.time()
    log = lab.log_since(mark).replace("\0", "")
    composed = sum("[soạn (marked)" in l for l in log.splitlines())
    ok = want is None or (got in (want if isinstance(want, list) else [want]) and "\x7f" not in (got or "") and not web.notes and not composed)
    r = {"browser": name, "kind": kind, "test": test, "final": got, "expect": want, "pass": ok, "raw_flash": lab.web_flash(mark)["raw_flash"], "raw_ms": raw_ms(web.timeline)}
    if web.notes: r["info"] = "; ".join(web.notes[:3])
    if composed: r["info"] = f"{composed} phím bị soạn từng từ (gạch chân)"
    if (not ok or r["raw_ms"] > 17 or os.environ.get("GHI")) and os.environ.get("XEM"):          # (GHI=1: ghi sự kiện của mọi bài)
        r["events"] = ev.read_text(encoding="utf-8").splitlines()[:int(os.environ.get("SOSK", 60))] if ev.exists() else []
        r["log"] = [l.split(" ", 1)[-1][:200] for l in log.splitlines() if "phím " in l or "session" in l or "ô web" in l][:70]
        r["seen"] = [(round(t), x[-40:]) for t, x in web.timeline][-80:]                # chữ người dùng nhìn thấy, theo mili giây của trang
    return r


def main():
    global WATCH
    if len(sys.argv) < 3: print(__doc__); return 2
    names, kinds, want = sys.argv[1].split(","), ["" if k == "-" else k for k in sys.argv[2].split(",")], sys.argv[3:]
    if (HERE.parent / "lab/driver.swift").stat().st_mtime > pathlib.Path(DRV).stat().st_mtime: print("driver cũ hơn mã của nó (các chốt an toàn nằm ở đó): chạy ime.sh trước"); return 5
    idle, need = int(sh([str(WORK / "roi")]).stdout or 0), int(os.environ.get("CHO", "60"))
    if idle < need: print(f"máy đang có người dùng ({idle} giây trước): chưa chạy"); return 3
    if (WORK / "dang-thu").exists(): print("lượt trước còn đang được dọn: chưa chạy"); return 6
    source, app = sh([IS, "get"]).stdout.strip(), lab.front()
    if source.startswith(ID): source = "com.gtv.inputmethod.GTV.vi"; sh([IS, "select", source])          # (không bao giờ coi bộ gõ thử là của người dùng)
    signal.signal(signal.SIGTERM, lambda *_: (_ for _ in ()).throw(Stop("hết giờ")))
    if not watch_user(): print("không canh được người dùng: không chạy"); return 4
    sh(["osascript", "-e", f'display notification "{"Cần máy thì nhắn cho Claude." if LIEN else "Chạm phím hay chuột là dừng ngay."}" with title "GTV đang tự thử trong cửa sổ riêng"'])
    prof = web = None; rows = []; at = ""; start = time.time(); lab.KEY_LOG.unlink(missing_ok=True); mark = give_back_whatever_happens(source)
    if not mark: WATCH.kill(); print("lượt khác vừa bắt đầu: chưa chạy"); return 6
    try:
        sh(["defaults", "write", ID, "labBlind", "-bool", "YES"] if os.environ.get("MU") else ["defaults", "delete", ID, "labBlind"])
        pick_lab()              # (trước khi mở trình duyệt: ô đang có focus không tự gắn sang bộ gõ mới chọn từ một tiến trình khác)
        for name in kinds if names == ["app"] else []:
            at = f"mở {name}"; tests = [t for t in app_tests(name) if not want or any(fnmatch.fnmatch(t[0], w) for w in want)]
            prof = running = App(name); running.wait(); (WORK / "cua-so").unlink(missing_ok=True); mine = []
            for n, t in enumerate(tests):
                at = f"{name}, bài {t[0]} (thứ {n + 1}/{len(tests)})"
                try: mine.append(one_app(running, t)); rows.append(mine[-1])
                except Skip: print(f"   bỏ {t[0]}: bấm đúp phím bổ trợ")
            running.close(); prof = None; at = ""
            print(f"== {name}: {sum(r['pass'] for r in mine)}/{len(mine)}", flush=True)
            for r in mine:
                if r["pass"]: continue
                print(f"   ✗ {r['test']:26} {r['final']!r} — muốn {r['expect']!r} {r.get('info', '')}")
                for l in r.get("log", []): print("        ", l[:190])
        if names == ["vscode"]:
            at = "mở VS Code"; prof = code = Code(); code.wait(); (WORK / "cua-so").unlink(missing_ok=True)
            for kind in kinds:
                tests = left("vscode", kind, [t for t in code_tests(kind) if not want or any(fnmatch.fnmatch(t[0], w) for w in want)]); mine = []
                for n, t in enumerate(tests):
                    at = f"VS Code {kind}, bài {t[0]} (thứ {n + 1}/{len(tests)})"
                    try: mine.append(keep(rows, one_code(code, kind, t)))
                    except Skip: print(f"   bỏ {t[0]}: bấm đúp phím bổ trợ")
                at = ""; print(f"== vscode {kind}: {sum(r['pass'] for r in mine)}/{len(mine)}, bài có chữ thô hiện ra: {sum(r['raw_flash'] > 0 for r in mine)}, ô giấu con trỏ: {sum(r['hidden'] > 0 for r in mine)}", flush=True)
                for r in mine:
                    if r["pass"] and not r["raw_flash"]: continue
                    print(f"   {'✗' if not r['pass'] else '~'} {r['test']:26} {r['final']!r} — muốn {r['expect']!r} {r.get('info', '')}")
                    for l in r.get("log", []): print("        ", l[:200])
            code.close(); prof = None
        for name in names if names not in (["app"], ["vscode"]) else []:
            for kind in kinds:
                pool = json.loads(pathlib.Path(os.environ["BAI"]).read_text(encoding="utf-8")) if os.environ.get("BAI") else lab.web_tests(kind)       # (BAI=<tệp>: các phiên ngẫu nhiên, kết quả chấp nhận được là một danh sách)
                tests = [t for t in pool if (not want or any(fnmatch.fnmatch(t[0], w) for w in want)) and not re.search(r"\{RAW|\{LATE|IMESTALL|\{FOCUS", t[2])
                         and not (t[4] < 5 and "{BS}" in t[2])]          # (⌫ dồn 3 ms một phím ở trình duyệt: có ứng dụng nào đó trên máy phát lại phím, bộ canh tưởng là người dùng)
                tests = left(name, kind, [t for t in tests if t[3] is not None or want])                # (bài chỉ để ghi lại, không chấm: phòng thử lo)
                if not tests: continue
                out, ready = WORK / "thu.txt", WORK / "thu.ready"; out.write_text(""); ready.unlink(missing_ok=True)
                web = lab._Web(out, ready); bid, prof = launch(name, f"http://127.0.0.1:{web.port}/{re.sub(r'slow=[0-9]+', 'slow=' + os.environ['CHAM'], lab.PAGE_KINDS[kind]) if os.environ.get('CHAM') else lab.PAGE_KINDS[kind]}")
                end = time.time() + 110             # (Helium: bộ chặn quảng cáo của nó giữ mọi yêu cầu tới khi tải xong danh sách, hồ sơ mới thì lần nào cũng tải)
                while not ready.exists() and time.time() < end: pause(0.1)
                if not ready.exists(): print(f"{name}/{kind}: trang không mở được"); close(prof); prof = None; continue
                pause(1.0)
                if pids(prof): sh(["osascript", "-e", f'tell application "System Events" to set frontmost of (first process whose unix id is {pids(prof)[0]}) to true'])
                (WORK / "cua-so").unlink(missing_ok=True)       # (từ đây, cửa sổ của ứng dụng khác mà hiện ra là dừng)
                pause(0.5); drv(bid, "{ESC}", 40); pause(0.2); drv(bid, "khoi dong ", 45); pause(0.8)
                mine = []
                for n, t in enumerate(tests):
                    at = f"{name} {kind or 'ô thường'}, bài {t[0]} (thứ {n + 1}/{len(tests)})"
                    try: mine.append(keep(rows, patient(lambda: one(bid, name, kind, web, out, ready, t), bid, prof, t[0])))
                    except Skip: print(f"   bỏ {t[0]}: bấm đúp phím bổ trợ"); web.sync()          # (bài ấy đã gõ được nửa chừng: những gì trang vẽ lúc đó không phải của bài sau)
                at = ""
                print(f"== {name} {kind or 'ô thường'}: {sum(r['pass'] for r in mine)}/{len(mine)}, bài có chữ thô hiện ra: {', '.join(r['test'] for r in mine if r['raw_flash']) or 0}", flush=True)
                for r in mine:
                    if r["pass"]: continue
                    print(f"   ✗ {r['test']:26} {r['final']!r} — muốn {r['expect']!r} {r.get('info', '')}")
                    for l in r.get("events", []) + r.get("log", []): print("        ", l[:190])
                close(prof); prof = None; web.close(); web = None
    except Stop as e:
        print("DỪNG:", e, "— ở", at or "lúc mở trang")
        for r in rows:
            if not r["pass"]: print(f"   ✗ {r['browser']} {r['kind']} {r['test']:26} {r['final']!r} — muốn {r['expect']!r} {r.get('info', '')}")
    finally:
        sh([IS, "select", source])              # (trước hết: người dùng có thể đang gõ rồi)
        if WATCH.poll() is None: WATCH.kill()
        if isinstance(prof, (App, Code)): prof.close()
        elif prof: close(prof)
        sh(["defaults", "delete", ID, "labGeckoProof"]); sh(["defaults", "delete", ID, "labBlind"]); sh([IS, "select", source])
        for _ in range(8):
            if sh([IS, "get"]).stdout.strip() == source: mark.unlink(missing_ok=True); break
            time.sleep(0.25); sh([IS, "select", source])
        if app and app != lab.front(): sh(["open", "-b", app])
        if source.startswith("com.gtv.inputmethod.GTV."):
            for _ in range(20):
                if sh(["pgrep", "-x", "GTVInput"]).stdout.strip(): break
                time.sleep(0.1)
            else: sh(["open", "-g", str(pathlib.Path.home() / "Library/Input Methods/GTVInput.app")])
    with open(WORK / "ket-qua.jsonl", "a", encoding="utf-8") as f: f.writelines(json.dumps(r, ensure_ascii=False) + "\n" for r in rows)
    print(f"{sum(r['pass'] for r in rows)}/{len(rows)} đỗ, {time.time() - start:.0f} giây; trả lại {sh([IS, 'get']).stdout.strip().rsplit('.', 2)[-2:]}")
    return 0 if all(r["pass"] for r in rows) else 1


if __name__ == "__main__": sys.exit(main())
