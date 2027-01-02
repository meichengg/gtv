#!/usr/bin/env python3
"""IME Lab — chạy trên runner macOS của GitHub Actions (máy ảo dùng một lần, không bao giờ trên máy thật).

Với từng terminal: mở ứng dụng, gõ phím giả qua HID (đi qua bộ gõ GTV như bàn phím thật), rồi
- capture: chương trình trong terminal ghi lại từng byte nhận được -> dòng cuối cùng + độ nguyên khối của mỗi lần xoá;
- fish:    gõ vào fish thật rồi đọc dòng lệnh (commandline) -> kiểm tra gợi ý lệnh / Ctrl+E.
Mỗi bài chụp màn hình. Kết quả: $OUT/results.json, $OUT/summary.md (+ $GITHUB_STEP_SUMMARY).

Biến môi trường: TERMS="terminal iterm2 ghostty kitty wezterm rex", METHODS="vni telex",
STYLES="marked inline deferred direct" (cách gõ trong terminal, xem Settings.terminalMode), OUT=lab-out
"""
import json
import os
import pathlib
import re
import shutil
import signal
import subprocess
import sys
import time

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from analyze import analyze  # noqa: E402

# tools/lab/lab.env (nếu có) ghi đè TERMS/METHODS/STYLES — để chạy lab bằng push mà không cần input.
_cfg = pathlib.Path(__file__).resolve().parent / "lab.env"
if _cfg.exists():
    for _line in _cfg.read_text().splitlines():
        if "=" in _line and not _line.lstrip().startswith("#"):
            _k, _v = _line.split("=", 1)
            os.environ[_k.strip()] = _v.strip()

L = pathlib.Path("/tmp/l")
OUT = pathlib.Path(os.environ.get("OUT", "lab-out")).resolve()
DRV = str(L / "drv")
IM = pathlib.Path.home() / "Library/Input Methods/GTVInput.app"

TERMINALS = {
    "terminal": ("com.apple.Terminal", "/System/Applications/Utilities/Terminal.app"),
    "iterm2": ("com.googlecode.iterm2", "/Applications/iTerm.app"),
    "ghostty": ("com.mitchellh.ghostty", "/Applications/Ghostty.app"),
    "kitty": ("net.kovidgoyal.kitty", "/Applications/kitty.app"),
    "wezterm": ("com.github.wez.wezterm", "/Applications/WezTerm.app"),
    # (Bản dựng 2147 trở đi gói tên "Rex.app"; trước đó "Rex Beta.app".)
    "rex": ("com.superlogical.rex", next((a for a in ("/Applications/Rex.app", "/Applications/Rex Beta.app")
                                         if pathlib.Path(a).exists()), "/Applications/Rex.app")),
    "muxy": ("com.muxy.app", "/Applications/Muxy.app"),
    "herdr": ("dev.herdr.app", "/Applications/Herdr.app"),
    "tern": ("so.stencil.tern", "/Applications/Tern.app"),
    # Terminal xterm.js trong ứng dụng Electron: ô nhập liệu là ô web của Chromium (textarea ẩn của xterm.js), không phải view
    # terminal riêng. Orca: xterm.js có lớp nhận chữ riêng (chữ gõ vào được gửi xuống shell rồi ô bị xoá trắng); VS Code:
    # xterm.js nguyên bản (phím thường không bao giờ vào ô).
    "orca": ("com.stablyai.orca", "/Applications/Orca.app"),
    "vscodeterm": ("com.microsoft.VSCode", "/Applications/Visual Studio Code.app"),
}

# (tên, kiểu gõ, phím, mong đợi, ms giữa 2 phím)
TERMINAL_IDS = ["com.apple.Terminal", "com.googlecode.iterm2", "net.kovidgoyal.kitty", "io.alacritty",
                "com.github.wez.wezterm", "dev.warp.Warp-Stable", "com.mitchellh.ghostty", "com.superlogical.rex",
                "com.muxy.app", "dev.herdr.app", "so.stencil.tern"]

CAPTURE = [
    # Từ đầu tiên mà phím thứ hai đã là phím dấu: terminal trong ô web (Orca) vừa nhận focus chưa có bằng chứng nó là terminal.
    ("vni-first", "vni", "d9a5i ho5c d9i a1 o6ng", "đại học đi á ông", 45),
    # ⌫ lùi về từ trước rồi đổi dấu, thêm dấu, gõ nốt từ ấy.
    ("vni-bs-words", "vni", "cha2o {BS}1 ba5n nha{BS}{BS}{BS}{BS}{BS}n2 vie6 {BS}t5", "cháo bàn việt", 90),
    ("telex-bs-words", "telex", "chafo {BS}s bajn nha{BS}{BS}{BS}{BS}{BS}nf viee {BS}tj", "cháo bàn việt", 90),
    ("vni-words", "vni", "Vie65t Nam, to6i ye6u tie61ng Vie65t d9a5i ho5c.", "Việt Nam, tôi yêu tiếng Việt đại học.", 45),
    ("vni-fast", "vni", "Vie65t Nam, to6i ye6u tie61ng Vie65t d9a5i ho5c.", "Việt Nam, tôi yêu tiếng Việt đại học.", 12),
    ("vni-backspace", "vni", "tie61ng{BS}{BS}{BS}e65t ", "tiệt ", 45),
    ("telex-words", "telex", "Vieetj Nam, tooi yeeu tieengs Vieetj ddaij hocj.", "Việt Nam, tôi yêu tiếng Việt đại học.", 45),
    # Gõ thừa một chữ (từ hết là tiếng Việt, về phím thô), ⌫ ngay rồi gõ tiếp: từ phải có dấu lại. Phím thanh gõ trước mũ / móc.
    ("vni-typo", "vni", "tie61nj{BS}g d9a38nv{BS}g hoi3{BS}c5 nhieu762", "tiếng đẳng học nhiều", 45),
    ("telex-typo", "telex", "vieejtg{BS} nam hoafn{BS} tieesnk{BS}g", "việt nam hòa tiếng", 45),
    # ⌘V giữa từ: phím đi vòng bộ gõ (sổ phím phải thấy), chữ dán không được bị xoá. Bộ nhớ tạm: PASTE.
    ("vni-paste", "vni", "tie{CMDV}{WAIT300}6 to6i", "tie/tmp6 tôi", 45),
    # Ứng dụng treo (SIGSTOP) giữa từ: phím dồn lại rồi tới cùng lúc — không bỏ từ oan, chữ vẫn đúng. Log: thời điểm
    # sự kiện của phím dồn lại là lúc bấm hay lúc ứng dụng nhận ("tới sau … ms" trong GTV-debug.log).
    ("vni-stall", "vni", "Vi{STOP}e65t{WAIT600}{CONT}{WAIT800} Nam", "Việt Nam", 120),
    # Từ kết thúc bằng phím dấu, không gõ gì thêm: chữ phải tự đúng (người dùng 2026-12-23: "cu5", gõ thêm "t" mới ra "cụt").
    ("vni-last-tone", "vni", "cu5", "cụ", 110),
    ("telex-last-tone", "telex", "xin cuj", "xin cụ", 110),
    ("vni-last-stall", "vni", "xin {STOP}cu5{WAIT600}{CONT}{WAIT900}", "xin cụ", 120),
    ("vni-burst", "vni", "xin {BUSYFRONT}cha2o d9a38ng ca61p tu{WAIT1700}ye65t", "xin chào đẳng cấp tuyệt", 110),
    # Dừng tay giữa từ rồi mới gõ dấu.
    ("vni-pause-tone", "vni", "xin cu{WAIT8000}5", "xin cụ", 110),
    # Từ đầu tiên sau khi focus vào terminal, viết hoa: ô nhập ẩn của xterm.js giữ chữ hoa như một ô thường, chưa có gì cho biết nó là terminal (`run_capture`
    # đưa focus đi rồi về trước các bài này). Kèm cảnh gõ nhầm rồi ⌫.
    ("vni-cap-tone", "vni", "O73 d9a6y", "Ở đây", 110),
    ("vni-cap-last", "vni", "U72", "Ừ", 110),
    ("vni-cap-fast", "vni", "O73 d9a6y a5", "Ở đây ạ", 55),
    ("vni-cap-word", "vni", "D9u1ng ro62i", "Đúng rồi", 70),
    ("vni-cap-typo", "vni", "A8b{BS}n d9a4", "Ăn đã", 110),
    ("vni-cap-typo-two", "vni", "U7hb{BS}{BS}ng", "Ưng", 90),
    ("vni-cap-typo-last", "vni", "A5g{BS}", "Ạ", 110),
    ("vni-cap-typo-raw", "vni", "Ag{BS}2", "À", 110),
    ("telex-cap-word", "telex", "DDos quas", "Đó quá", 110),
    ("telex-cap-typo", "telex", "Owrb{BS} ddaay", "Ở đây", 110),
]
PASTE = "/tmp"
# Phím đặc biệt có tới bộ gõ không (khi không có marked text) — xem GTV-debug.log, dòng "phím <mã>".
KEYS_SEEN = "ab{LEFT}{RIGHT}{BS}{TAB}{CE}{CA}{UP}{DOWN}{ESC}{CW}c"

FISH = [
    # Lỗi người dùng báo: gõ ./suo rồi Ctrl+E phải nhận gợi ý của fish.
    # Mỗi bài có một từ tiếng Việt làm đối chứng: GTV không xử lý phím thì bài không thể PASS.
    ("fish-ctrl-e", "vni", "echo vie65t ./suo{WAIT400}{CE}", "echo việt ./suoddms-quickstart-6.0.23.tar/", 45),
    ("fish-vietnamese", "vni", "echo Vie65t Nam d9a5i ho5c", "echo Việt Nam đại học", 45),
    # Phím terminal có thể tự xử lý không qua bộ gõ: không được xoá nhầm, gõ tiếp vẫn đúng.
    ("fish-arrow", "vni", "echo vie65t tie{LEFT}{WAIT300}6", "echo việt ti6e", 45),
    ("fish-backspace", "vni", "echo tie61ng{BS}{BS}{BS}{WAIT300}e65t", "echo tiệt", 45),
    ("fish-ctrl-a", "vni", "echo vie65t tie{CA}{WAIT300}6", "6echo việt tie", 45),
    ("fish-paste", "vni", "echo vie65t tie{CMDV}{WAIT300}6 to6i", "echo việt tie/tmp6 tôi", 45),
    # Tab tự hoàn thành (Muxy, Terminal.app: đi vòng bộ gõ) rồi dừng tay, gõ tiếp một từ có dấu.
    ("fish-tab", "vni", "cd suo{TAB}{WAIT500}ta1", "cd suoddms-quickstart-6.0.23.tar/tá", 45),
    # Mũi tên lùi về một từ đã gõ rồi đổi dấu nó (người dùng 2026-12-23: "lớn " ← 2 phải ra "lờn").
    ("fish-left-tone", "vni", "echo lo71n x{LEFT}{LEFT}2", "echo lờn x", 150),
    ("fish-left-many", "vni", "echo cha2o ba5n{LEFT}{LEFT}{LEFT}{LEFT}1", "echo cháo bạn", 110),
    ("fish-left-telex", "telex", "echo lowns x{LEFT}{LEFT}f", "echo lờn x", 150),
    ("fish-left-plain", "vni", "echo chao ban{LEFT}{LEFT}{LEFT}{LEFT}2", "echo chào ban", 110),
    ("fish-left-bs", "vni", "echo lo71n x{LEFT}{LEFT}{BS}2", "echo lờ x", 150),
    ("fish-left-right", "vni", "echo lo71n x{LEFT}{LEFT}{LEFT}{RIGHT}2", "echo lờn x", 150),
    ("fish-left-word", "vni", "echo lo71n x{LEFT}{LEFT}cha2o", "echo lớnchào x", 150),
    # Đúng cảnh người dùng gõ: từ, dấu cách, một lần ←, phím dấu. Rồi gõ nhầm một chữ và ⌫ ngay.
    ("fish-left-space", "vni", "echo xin lo71n {LEFT}2", "echo xin lờn ", 150),
    ("fish-left-add", "vni", "echo xin ba {LEFT}n5", "echo xin bạn ", 150),
    ("fish-typo", "vni", "echo tie61nj{BS}g d9a38nv{BS}g", "echo tiếng đẳng", 90),
]


# Ứng dụng thường (không phải terminal): ô Cocoa (NSTextView, GTV thay chữ trực tiếp) và ô Java Swing (GTV phải nhận ra Java
# và gõ bằng marked text). Mỗi ô ghi nội dung ra file. (tên, kiểu gõ, phím, mong đợi, ms giữa 2 phím)
APP_TESTS = [
    ("vni-words", "vni", "Vie65t Nam, d9a5i ho5c d9a38ng ", "Việt Nam, đại học đẳng ", 45),
    ("vni-fast", "vni", "Vie65t Nam, d9a5i ho5c d9a38ng ", "Việt Nam, đại học đẳng ", 12),
    ("telex-words", "telex", "Vieetj Nam, ddaij hocj ", "Việt Nam, đại học ", 45),
    ("vni-backspace", "vni", "tie61ng{BS}{BS}{BS}e65t ", "tiệt ", 45),
    # Phím kết thúc từ không phải chữ: chữ được chốt và phím vẫn có tác dụng (Java nuốt phím sau khi bộ gõ chốt marked
    # text nếu GTV không bật lại cờ phát phím: "việtx").
    # Java: từ đang gạch chân được chốt sau 1 s không gõ (GTV), nên phím đó tới Java như thường.
    ("vni-arrow", "vni", "vie65t{WAIT1300}{LEFT}x ", "việx t", 45),
    ("vni-shortcut", "vni", "vie65t{WAIT1300}{CMDA}{BS}xyz ", "xyz ", 45),
    # Đối chứng: mũi tên khi không có từ đang gõ; mũi tên ngay sau từ (Java: bị nuốt — chỉ ghi lại, không chấm).
    ("vni-arrow-plain", "vni", "ab {LEFT}x ", "abx  ", 45),
    ("vni-arrow-fast", "vni", "vie65t{LEFT}x ", None, 45),
    ("vni-enter", "vni", "vie65t{RET}nam ", "việt\nnam ", 45),
    ("vni-punct", "vni", "d9a38ng, vie65t.", "đẳng, việt.", 45),
    # ⌫ bấm ngay sau phím dấu (3 ms).
    ("vni-bs-burst", "vni", "ho5{BS}a d9{BS}e ", "ha e ", 3),
    # Gõ rất nhanh (3 ms giữa hai phím): người dùng báo "gõ nhanh thì không ra dấu mà ra số".
    ("vni-fast3", "vni", "d9a38ng ca61p tuye65t d9o61i ", "đẳng cấp tuyệt đối ", 3),
    # ⌥⌫ (xoá cả từ) rồi gõ tiếp: người dùng báo "ấn ⌥⌫ xong không gõ dấu được nữa". Chờ 1,3 s trước ⌥⌫: ô Java soạn từng từ
    # nuốt phím bấm ngay sau từ (xem vni-arrow).
    ("vni-optbs", "vni", "tie61ng vie65t{WAIT1300}{OPTBS}d9a38ng ca61p ", "tiếng đẳng cấp ", 45),
    # Từ viết tắt có đ (đ đứng đầu không bị trả về phím gõ; đ không đứng đầu), tên riêng viết k trước a, số dính liền chữ.
    ("vni-abbrev", "vni", "HD9 d9c ND9-CP Ba81c Ka5n i18n ", "HĐ đc NĐ-CP Bắc Kạn i18n ", 45),
    ("telex-abbrev", "telex", "HDD ddc keeper Kanj ", "HĐ đc keeper Kạn ", 45),
    # Gõ thừa một chữ (từ hết là tiếng Việt, về phím thô), ⌫ ngay rồi gõ tiếp: từ phải có dấu lại. Phím thanh gõ trước mũ / móc.
    ("vni-typo", "vni", "tie61nj{BS}g d9a38nv{BS}g hoi3{BS}c5 nhieu762 ", "tiếng đẳng học nhiều ", 45),
    ("telex-typo", "telex", "vieejtg{BS} nam hoafn{BS} tieesnk{BS}g ", "việt nam hòa tiếng ", 45),
    # ⌫ lùi về từ trước rồi đổi dấu, thêm dấu, gõ nốt từ ấy.
    ("vni-bs-words", "vni", "cha2o {BS}1 ba5n nha{BS}{BS}{BS}{BS}{BS}n2 vie6 {BS}t5 ", "cháo bàn việt ", 90),
    ("telex-bs-words", "telex", "chafo {BS}s bajn nha{BS}{BS}{BS}{BS}{BS}nf viee {BS}tj ", "cháo bàn việt ", 90),
    # Ứng dụng bận 1,2 giây rồi nhận phím dồn cục (máy khựng): không phím dấu nào rơi, không chữ nào nhảy chỗ.
    ("vni-burst", "vni", "xin {BUSYFRONT}cha2o d9a38ng ca61p tu{WAIT1700}ye65t ", "xin chào đẳng cấp tuyệt ", 110),
    ("telex-burst", "telex", "xin {BUSYFRONT}chaof ddawngr caaps tu{WAIT1700}yeetj ", "xin chào đẳng cấp tuyệt ", 110),
]
# Từ kết thúc bằng phím dấu và KHÔNG gõ gì thêm: chữ phải tự đúng. Mọi bài cũ đều gõ thêm một phím sau dấu, nên không thấy lỗi người dùng báo
# 2026-12-23 ở VS Code: "cụ" nằm lại là "cu5" tới khi gõ thêm "t".
LAST_TESTS = [
    ("last-tone", "vni", "cu5", "cụ", 110),
    ("last-tone-slow", "vni", "cu5", "cụ", 230),
    ("last-tone-fast", "vni", "cu5", "cụ", 40),
    ("last-cap", "vni", "Cu5", "Cụ", 110),
    ("last-d9", "vni", "d9", "đ", 110),
    ("last-cap-d9", "vni", "D9", "Đ", 110),
    ("last-telex", "telex", "cuj", "cụ", 110),
    ("last-telex-w", "telex", "w", "ư", 110),
    ("last-second", "vni", "xin cu5", "xin cụ", 110),
    ("last-cmdbs-again", "vni", "cu5{WAIT400}{CMDBS}{WAIT250}cu5{WAIT400}{CMDBS}{WAIT250}cu5", "cụ", 110),
    ("last-bs-again", "vni", "cu5{WAIT400}{BS}{BS}{WAIT200}cu5", "cụ", 110),
    ("last-burst", "vni", "xin {BUSYFRONT}cu5{WAIT1700}", "xin cụ", 110),
]
# Con trỏ tới cuối một từ bằng cách khác với gõ liền (mũi tên, Home / End, ⌘← ⌥←) thì từ đó được gõ tiếp (người dùng 2026-12-23: gõ "lớn", dấu
# cách, ←, 2 phải ra "lờn").
CARET_TESTS = [
    ("caret-left", "vni", "lo71n {LEFT}2", "lờn ", 150),
    ("caret-left-fast", "vni", "lo71n {LEFT}2", "lờn ", 60),
    ("caret-left-pause", "vni", "lo71n {LEFT}{WAIT700}2", "lờn ", 110),
    ("caret-left-idle", "vni", "lo71n {WAIT1500}{LEFT}{WAIT1500}2", "lờn ", 110),
    ("caret-left-many", "vni", "cha2o ba5n {LEFT}{LEFT}{LEFT}{LEFT}{LEFT}1", "cháo bạn ", 110),
    ("caret-left-telex", "telex", "lowns {LEFT}f", "lờn ", 150),
    ("caret-left-letter", "vni", "ba {LEFT}n5", "bạn ", 150),
    ("caret-left-word", "vni", "lo71n {LEFT}cha2o", "lớnchào ", 150),
    ("caret-left-bs", "vni", "lo71n {LEFT}{BS}2", "lờ ", 150),
    ("caret-right", "vni", "lo71n x{LEFT}{LEFT}{LEFT}{RIGHT}2", "lờn x", 150),
    ("caret-home-end", "vni", "lo71n{HOME}{WAIT200}{END}{WAIT200}2", "lờn", 150),
    ("caret-cmd-arrows", "vni", "lo71n xin{CMDLEFT}{WAIT200}{CMDRIGHT}{WAIT200}{BS}{BS}{BS}{BS}2", "lờn", 120),
    ("caret-opt-left", "vni", "lo71n xin{OPTLEFT}{WAIT200}{LEFT}2", "lờn xin", 150),
]
# Như vậy, ở từ đầu của một dòng không phải dòng đầu (2026-12-23: tới 1.15.7 ra "lớ2" ở mọi ô nhiều dòng). Chỉ cho ô mà ⏎ là xuống dòng.
CARET_LINE_TESTS = [
    ("caret-line2-bs", "vni", "a{RET}lo71n {BS}{BS}2 ", "a\nlờ ", 150),
    ("caret-line2-left-bs", "vni", "a{RET}lo71n {LEFT}{BS}2", "a\nlờ ", 150),
    ("caret-line2-right", "vni", "a{RET}lo71n x{LEFT}{LEFT}{LEFT}{RIGHT}2", "a\nlờn x", 150),
]
CARET_CLICK_TESTS = [
    ("forms-caret-click", "vni", "{AT:b:0}lo71n xin{WAIT600}{AT:b:3}{WAIT500}2", "|lờn xin||", 110),
    ("forms-caret-click-now", "vni", "{AT:b:0}lo71n xin{WAIT600}{AT:b:3}2", "|lờn xin||", 110),
    ("forms-caret-click-late", "vni", "{AT:b:0}lo71n xin{WAIT600}{AT:b:3}{WAIT1500}2", "|lờn xin||", 110),
    ("forms-caret-click-telex", "telex", "{AT:b:0}lowns xin{WAIT600}{AT:b:3}{WAIT500}f", "|lờn xin||", 110),
    ("forms-caret-other-field", "vni", "{AT:a:0}ba{WAIT400}{AT:b:0}xin{WAIT400}{AT:a:2}{WAIT400}5", "bạ|xin||", 110),
    ("forms-last-tone", "vni", "{AT:b:0}cu5", "|cụ||", 110),
]
# Gõ sai, xoá cả từ (⌥⌫) hay cả dòng (⌘⌫) rồi gõ lại NGAY, không ngừng tay — người dùng báo: từ gõ lại ra số (VNI) thay vì ra
# dấu, trong Claude desktop / Zalo (Chromium). Ô Chromium trả lời vị trí con trỏ từ một bộ đệm; ngay sau phím xoá bộ gõ chưa chắc
# con trỏ ở đâu, bản cũ bỏ dấu của mọi từ gõ liền sau đó.
DELETE_RETYPE_TESTS = [
    ("vni-optbs-now", "vni", "tie61ng vie65t{OPTBS}d9a38ng ca61p ", "tiếng đẳng cấp ", 45),
    ("vni-optbs-fast", "vni", "tie61ng vie65t{OPTBS}d9a38ng ca61p ", "tiếng đẳng cấp ", 8),
    ("telex-optbs-now", "telex", "tieengs vieetj{OPTBS}ddawngr caaps ", "tiếng đẳng cấp ", 45),
    ("vni-cmdbs-now", "vni", "tuye65t vo72i{CMDBS}d9a38ng ca61p tuye65t ", "đẳng cấp tuyệt ", 45),
    ("telex-cmdbs-now", "telex", "tuyeetj vowis{CMDBS}ddawngr caaps tuyeetj ", "đẳng cấp tuyệt ", 45),
    ("vni-optbs-twice", "vni", "xin chao tuye65t {OPTBS}{OPTBS}d9a38ng ca61p ", "xin đẳng cấp ", 45),
    ("vni-retype-loop", "vni", "tuye65{OPTBS}tuye65{OPTBS}tuye65t d9o61i ", "tuyệt đối ", 30),
    ("vni-optbs-raw-word", "vni", "tuye65{OPTBS}d9a38ng{OPTBS}d9o61i ", "đối ", 20),
]
# Ô Java gõ trực tiếp (JetBrains Runtime, hay JDK gốc có trợ thủ GTV trong máy ảo): không có gì đang soạn, nên phím bấm
# ngay sau từ (mũi tên, ⌘A, ⌥⌫) tới Java như thường; ô một dòng phía trên (như ô đổi tên tab của Burp) gõ như ô chính, kể cả
# khi focus sang đó bằng chương trình (bộ gõ không được gắn lại).
JAVA_DIRECT_TESTS = APP_TESTS + [
    ("vni-arrow-now", "vni", "vie65t{LEFT}x ", "việx t", 45),
    ("vni-shortcut-now", "vni", "vie65t{CMDA}{BS}xyz ", "xyz ", 45),
    ("vni-optbs-now", "vni", "tie61ng vie65t{OPTBS}d9a38ng ca61p ", "tiếng đẳng cấp ", 45),
    ("vni-optbs-fast", "vni", "tie61ng vie65t{OPTBS}d9a38ng ca61p ", "tiếng đẳng cấp ", 5),
    ("telex-fast3", "telex", "ddawngr caaps tuyeetj ddoois ", "đẳng cấp tuyệt đối ", 3),
    ("java-focus", "vni", "tie61ng{FOCUS:title}d9a38ng ca61p", "tiếng|đẳng cấp", 45),
    ("java-focus-back", "vni", "{FOCUS:title}tuye65t{FOCUS:area}d9o61i ", "đối |tuyệt", 45),
    ("java-title-fast", "vni", "{FOCUS:title}d9a38ng ca61p tuye65t d9o61i", "|đẳng cấp tuyệt đối", 3),
    # Ô Java gõ trực tiếp chỉ nhận trọn một lần sửa mỗi phím (JetBrains Runtime: chữ của phím đè mất chữ bộ gõ vừa đưa — lab
    # 44247794337: "keeper " ra "ke "; AWT gốc + trợ thủ: phím không ra chữ sau lần sửa bị bỏ). Lần sửa cuối từ đi cùng chữ
    # của phím kết thúc từ; ⌫ làm dời dấu thì bộ gõ tự xoá; phím kết thúc từ không ra chữ (⏎) thì không sửa, chữ để nguyên.
    ("telex-wordend", "telex", "user thuwor huow, keeper ", "user thuở huơ, keeper ", 45),
    ("vni-wordend", "vni", "thu7o3 hu7o tie61 d9a38ng ", "thuở huơ tie61 đẳng ", 45),
    ("telex-bs-tone", "telex", "hoafn{BS} ", "hòa ", 45),
    ("vni-bs-tone", "vni", "toa1n{BS} ", "tóa ", 45),
    ("telex-wordend-enter", "telex", "thuwor{RET}x ", "thửo\nx ", 45),
]
JAVA_DIRECT_TESTS += LAST_TESTS + CARET_TESTS
# Có trợ thủ: focus ở một nút (ô không nhận chữ, như bảng / cây của Burp) thì phím đi thẳng — không có gì được soạn; quay
# lại ô văn bản thì gõ tiếp như thường.
JAVA_HELPER_TESTS = JAVA_DIRECT_TESTS + [
    ("java-focus-button", "vni", "tie61ng{FOCUS:button}d9a38ng{FOCUS:area} ca61p ", "tiếng cấp |", 45),
]
# Ô Java soạn từng từ (JDK gốc, không có trợ thủ): đổi ô bằng chương trình thì Java tự chốt từ đang soạn.
JAVA_COMPOSE_TESTS = APP_TESTS + [
    ("java-focus", "vni", "tie61ng{FOCUS:title}d9a38ng ca61p{WAIT1300}", "tiếng|đẳng cấp", 45),
    # ⌥⌫ bấm ngay sau từ đang soạn: AWT nuốt chính phím đó (như mũi tên) — chỉ ghi lại; nhưng các từ gõ SAU đó vẫn phải ra
    # đúng dấu (người dùng báo: "ấn ⌥⌫ xong không gõ dấu được nữa").
    ("vni-optbs-now", "vni", "tie61ng vie65t{OPTBS}d9a38ng ca61p ", None, 45),
    ("vni-optbs-twice", "vni", "tie61ng vie65t{OPTBS}{OPTBS}d9a38ng ca61p tuye65t ", None, 45),
    ("vni-after-optbs", "vni", "d9o61i ", "đối ", 45),
]
# Gõ ngay khi cửa sổ vừa được kích hoạt (như TinyCast: ⌘Space rồi gõ liền): phím đầu có thể tới trước lời gọi setValue mà
# InputMethodKit gửi sau mỗi lần gắn bộ gõ — lỗi cũ: "d9a38ng" ra "d9ẳng".
RACE = ("vni", "d9a38ng", "đẳng", 10)
# Bôi đen rồi gõ đè luôn, không ⌫: ⌘A gõ lại cả ô, ⇧← sửa một từ. (Nhật ký máy người dùng 29/12/2026: Dorion, "đẳng" ⌘A "đẳng" bốn lần, một lần ra "d9ẳng".)
OVER_TESTS = [
    ("over-all", "vni", "d9a38ng{WAIT260}{CMDA}{WAIT190}d9a38ng{WAIT300}{CMDA}{WAIT560}d9a38n{WAIT300}{CMDA}{WAIT170}d9a38ng{WAIT250}{CMDA}{WAIT380}d9a38ng ", "đẳng ", 100),
    ("over-all-fast", "vni", "d9a38ng{CMDA}d9a38ng{CMDA}d9a38ng{CMDA}d9a38ng{CMDA}d9a38ng ", "đẳng ", 55),
    ("over-all-tone", "vni", "a1{WAIT300}{CMDA}{WAIT200}a2{WAIT300}{CMDA}{WAIT250}o6ng u7 ", "ông ư ", 110),
    ("over-all-telex", "telex", "ddawngr{WAIT260}{CMDA}{WAIT190}ddawngr{WAIT300}{CMDA}{WAIT400}ddawngr ", "đẳng ", 100),
    ("over-left", "vni", "xin chao{SHIFTLEFT}{SHIFTLEFT}{SHIFTLEFT}{SHIFTLEFT}d9a38ng ca61p ", "xin đẳng cấp ", 110),
    ("over-left-telex", "telex", "xin chao{SHIFTLEFT}{SHIFTLEFT}{SHIFTLEFT}{SHIFTLEFT}ddawngr caaps ", "xin đẳng cấp ", 110),
    # Xoá cả ô bằng ⌘A, ⌫ rồi gõ lại (ô tìm kiếm): tới 1.21 ở Zen, Firefox, LibreWolf con số của từ đầu nằm trơ hơn một giây — không bài nào có từ có dấu ngay sau ⌘A ⌫ (30/12/2026).
    ("clear-word", "vni", "xin chao{WAIT300}{CMDA}{WAIT180}{BS}{WAIT350}u72 cu5 ", "ừ cụ ", 95),
    ("clear-one", "vni", "xin{WAIT300}{CMDA}{WAIT180}{BS}{WAIT500}cu{WAIT500}5", "cụ", 95),
    ("clear-fast", "vni", "xin chao{CMDA}{BS}d9a38ng ca61p ", "đẳng cấp ", 75),
    ("clear-telex", "telex", "xin chao{WAIT300}{CMDA}{WAIT180}{BS}{WAIT350}uwf ddi ", "ừ đi ", 95),
]
# Bật chữ đậm (⌘B) rồi gõ: trình soạn đặt vài ký tự vô hình ở chỗ con trỏ cho tới khi có chữ, rồi tự bỏ chúng đi (CKEditor 5: bảy U+2060; TinyMCE: U+FEFF).
BOLD_TESTS = [
    ("bold-word", "vni", "xin {CMDB}d9a38ng{CMDB} ca61p ", "xin đẳng cấp ", 110),
    ("bold-first", "vni", "{CMDB}d9a38ng ca61p{CMDB} a1 ", "đẳng cấp á ", 110),
    ("bold-pause", "vni", "xin {CMDB}d{WAIT420}9a{WAIT420}38ng{CMDB} ca61p ", "xin đẳng cấp ", 110),
    ("bold-telex", "telex", "xin {CMDB}ddawngr{CMDB} caaps ", "xin đẳng cấp ", 110),
    ("bold-tone", "vni", "xin {CMDB}a1{CMDB} o6ng ", "xin á ông ", 110),
]
# Gõ dở một từ (phím cuối là phím dấu — lần thay cùng độ dài), xoá bằng ⌥⌫ / ⌘⌫ rồi gõ lại: nhật ký máy người dùng 2026-11-19
# (VS Code 1.147, Zalo) — từ gõ lại ra số, các từ sau cũng vậy tới khi ⏎ / ⌘Tab. Ô EditContext (VS Code) chỉ báo lại cho bộ đệm
# của Chromium khi con trỏ đổi chỗ: sau phím dấu bộ đệm còn chữ cũ.
WEB_PARTIAL_TESTS = [
    ("vni-optbs-partial", "vni", "d9a38ng tie61{WAIT400}{OPTBS}{WAIT250}tie61ng vie65t ", "đẳng tiếng việt ", 100),
    ("vni-optbs-partial-fast", "vni", "d9a38ng tie61{OPTBS}tie61ng vie65t ", "đẳng tiếng việt ", 35),
    ("vni-cmdbs-partial", "vni", "xin d9a38ng tie61{WAIT400}{CMDBS}{WAIT250}tie61ng vie65t ", "tiếng việt ", 100),
    ("telex-optbs-partial", "telex", "ddawngr tiees{WAIT400}{OPTBS}{WAIT250}tieengs vieejt ", "đẳng tiếng việt ", 100),
    ("vni-optbs-partial-loop", "vni", "xin tie61{OPTBS}tie61{OPTBS}tie61ng vie65{OPTBS}vie65t ", "xin tiếng việt ", 60),
]
# Không chữ thô nào được ra trang rồi mới được sửa lại (người dùng báo 2026-11-19, VS Code + Claude desktop: gõ "đẳng cấp",
# ⌘⌫, gõ lại thì thấy "d9…" hiện ra rồi nhảy thành chữ có dấu). Nhật ký máy đó: ⌘⌫ bấm hai lần (lần sau không còn gì để xoá —
# con trỏ đứng yên, bộ đệm không cho biết trang đã xử lý nó chưa), nhiều phím tắt liền nhau, ⌫ rồi ⌘⌫. Gõ ở tốc độ người
# (110 ms / phím). Chấm cả chữ cuối cùng lẫn số lần bộ gõ phải cho chữ đi nguyên văn (`raw_flash`, đọc từ GTV-debug.log).
WEB_FLASH_TESTS = [
    ("flash-cmdbs", "vni", "d9a38ng ca61p{CMDBS}{WAIT300}d9a38ng ca61p ", "đẳng cấp ", 110),
    ("flash-cmdbs-twice", "vni", "d9a38ng ca61p{CMDBS}{WAIT120}{CMDBS}{WAIT280}d9a38ng ca61p ", "đẳng cấp ", 110),
    ("flash-cmdbs-many", "vni", "d9a38ng ca61p{CMDBS}{WAIT600}{CMDBS}{WAIT900}{CMDBS}{WAIT160}{CMDBS}{WAIT300}d9a38ng ca61p ",
     "đẳng cấp ", 110),
    ("flash-bs-cmdbs", "vni", "d9a38ng ca61p{WAIT500}{BS}{WAIT700}{CMDBS}{WAIT450}d9a38ng ca61p ", "đẳng cấp ", 110),
    ("flash-optbs-twice", "vni", "xin chao tuye65t{OPTBS}{WAIT150}{OPTBS}{WAIT300}d9a38ng ca61p ", "xin đẳng cấp ", 110),
    ("flash-telex-cmdbs-twice", "telex", "ddawngr caaps{CMDBS}{WAIT120}{CMDBS}{WAIT280}ddawngr caaps ", "đẳng cấp ", 110),
    # Bắt đầu gõ sau một lúc nghỉ, phím dấu là phím thứ hai của từ.
    ("flash-first-tone", "vni", "{WAIT1300}d9i a1 o6ng d9a38ng ", "đi á ông đẳng ", 120),
    # Dừng tay hơn một giây GIỮA một từ rồi gõ tiếp; xoá vài chữ, nghĩ một chút, gõ lại. (Người dùng báo 28/12/2026, Zalo: con số vừa bấm hiện ra rồi mới thành dấu —
    # 1.15.8 tới 1.20 ở mọi ô Chromium không cho biết chỗ con trỏ trên màn hình.)
    ("flash-pause-tone", "vni", "xin cu{WAIT1400}5 ba5n ", "xin cụ bạn ", 110),
    ("flash-pause-letters", "vni", "xin tuye{WAIT1400}65t vo71i ", "xin tuyệt với ", 110),
    ("flash-bs-pause", "vni", "xin nghia{BS}{BS}{BS}{WAIT1300}hia4 la2 ", "xin nghĩa là ", 120),
    ("flash-bs-word-pause", "vni", "chao ban{BS}{BS}{BS}{WAIT1300}ba5n nhe1 ", "chao bạn nhé ", 120),
    ("flash-pause-next-word", "vni", "xin chao{WAIT1300}, ba5n o7i ", "xin chao, bạn ơi ", 110),
    ("flash-pause-telex", "telex", "xin tuye{WAIT1400}etj nhes ", "xin tuyệt nhé ", 110),
    ("flash-pause-english", "telex", "xin as{WAIT1300}k ddi ", "xin ask đi ", 110),
]
FLASH_NAMES = {t[0] for t in WEB_FLASH_TESTS}
# Ô soạn thảo Slate thật (ô soạn tin của Discord: Dorion — WebKit, Discord desktop — Electron). Ô rỗng của Slate giữ một ký tự
# không hiện gì trong trang và báo con trỏ ở SAU nó; chữ đầu tiên gõ vào thay chỗ ký tự đó, con trỏ vẫn ở 1. Người dùng báo
# 2026-12-08 ở Dorion: từ đầu tiên ra "d9ẳng" (gõ thong thả) / "d9a38ng" (gõ nhanh, và sau "đẳng" ⌘⌫ gõ lại). Mỗi bài bắt đầu
# từ ô rỗng, nên từ đầu của mọi bài đều qua chỗ đó.
SLATE_TESTS = [
    ("slate-first-slow", "vni", "d9a38ng", "đẳng", 190),
    ("slate-first-fast", "vni", "d9a38ng", "đẳng", 45),
    ("slate-first-telex", "telex", "ddawngr", "đẳng", 120),
    ("slate-cmdbs-retype", "vni", "d9a38ng{CMDBS}{WAIT400}d9a38ng", "đẳng", 110),
    ("slate-cmdbs-retype-slow", "vni", "d9a38ng{CMDBS}{WAIT700}d9a38ng ca61p", "đẳng cấp", 190),
    ("slate-bs-all-retype", "vni", "d9a{BS}{BS}{BS}{WAIT300}d9a38ng ", "đẳng ", 120),
    ("slate-one-letter", "vni", "a1 o6ng ", "á ông ", 150),
]
# Terminal trong trang web kiểu wterm (fx.sh — người dùng báo 2026-12-11 ở Zen và Helium: gõ chat với chatbot ra "cha2o",
# "cha2ào", "chaàào nha"). Lớp nhận chữ của trang (đọc từ mã của fx.sh): một textarea ẩn 1×1 không bao giờ giữ chữ — phím
# thường bị chặn ở keydown (pha capture) và gửi thẳng cho ứng dụng trong terminal; chữ bộ gõ chèn (keydown mã 229 rồi sự
# kiện input) được lấy ra khỏi textarea, gửi cho ứng dụng, rồi textarea bị xoá trắng; soạn từ (compositionstart … end) thì
# chữ đã chốt được gửi một lần. Ứng dụng trong terminal xử lý DEL như phím xoá. Trang thử ghi lại dòng lệnh ứng dụng nhận.
# Terminal trong trang mà mỗi phím trang mất 60 ms (máy kẹt CPU): ở Firefox / Zen / LibreWolf, từng dòng sau ⏎ đầu tiên nằm nguyên phím (26/12/2026, tới 1.16.0).
WTERM_SLOW_TESTS = [
    ("slowterm-lines", "vni", "{COLD}d9a38ng ca61p{WAIT700}{RET}{WAIT300}xin cha2o ba5n{WAIT700}{RET}{WAIT300}d9i ho5c{WAIT900}", "đẳng cấp⏎xin chào bạn⏎đi học", 110),
    ("slowterm-lines-fast", "vni", "{COLD}d9a38ng ca61p{WAIT900}{RET}{WAIT300}xin cha2o ba5n{WAIT900}{RET}{WAIT300}d9i ho5c{WAIT900}", "đẳng cấp⏎xin chào bạn⏎đi học", 75),
    ("slowterm-lines-telex", "telex", "{COLD}xin chaof{WAIT700}{RET}{WAIT300}ddi hocj nhes{WAIT700}{RET}{WAIT300}tuyeetj ddoois{WAIT900}", "xin chào⏎đi học nhé⏎tuyệt đối", 110),
    ("slowterm-nopause", "vni", "{COLD}xin cha2o ba5n{RET}d9i ho5c nhe1{RET}tuye65t d9o61i {WAIT900}", "xin chào bạn⏎đi học nhé⏎tuyệt đối ", 130),
    ("slowterm-first-tone", "vni", "{COLD}D9a6y la2 d9a6u{WAIT700}{RET}{WAIT300}u7 a1{WAIT900}", "Đây là đâu⏎ư á", 120),
    ("slowterm-english", "vni", "{COLD}ls -la{WAIT600}{RET}{WAIT300}git status{WAIT600}{RET}{WAIT300}echo abc 123{WAIT900}", "ls -la⏎git status⏎echo abc 123", 110),
    ("slowterm-bs", "vni", "{COLD}xin choa{BS}{BS}a2o ba5n{WAIT700}{RET}{WAIT300}hoc{BS}{WAIT300}5{WAIT900}", "xin chào bạn⏎họ", 120),
    ("slowterm-pause", "vni", "{COLD}xin{WAIT600} cha2{WAIT600}o ba5n{WAIT700}{RET}{WAIT300}tuye{WAIT600}65t d9o61i{WAIT900}", "xin chào bạn⏎tuyệt đối", 110),
]
WTERM_TESTS = [
    ("wterm-user", "vni", "cha2o", "chào", 120),
    ("wterm-user-words", "vni", "xin cha2o nha ", "xin chào nha ", 100),
    ("wterm-dang", "vni", "xin d9a38ng ca61p ", "xin đẳng cấp ", 100),
    ("wterm-fast", "vni", "xin d9a38ng ca61p tuye65t d9o61i ", "xin đẳng cấp tuyệt đối ", 30),
    ("wterm-telex", "telex", "xin ddawngr caaps ", "xin đẳng cấp ", 100),
    ("wterm-first-tone", "vni", "xin a1 o6ng u7 ", "xin á ông ư ", 150),
    ("wterm-backspace", "vni", "tie61ng{BS}{BS}{BS}e65t ", "tiệt ", 100),
    ("wterm-plain", "vni", "xin chao the gioi ", "xin chao the gioi ", 60),
    # Dòng lệnh thứ hai trở đi (⏎ gửi tin cho chatbot): từ đầu dòng mà phím thứ hai đã là phím dấu.
    ("wterm-enter", "vni", "xin cha2o{RET}d9a38ng ca61p{RET}a1 ", "xin chào⏎đẳng cấp⏎á ", 100),
    # Dòng kết thúc bằng chính phím dấu (từ có dấu ở cuối): trang báo lại chuỗi bộ gõ vừa đưa, rồi ⏎, rồi "d9".
    ("wterm-enter-tone-last", "vni", "xin nhe1{RET}d9i d9a6u a5{RET}o73 d9a6y ", "xin nhé⏎đi đâu ạ⏎ở đây ", 100),
    ("wterm-sentence", "vni", "to6i d9ang go4 tie61ng Vie65t o73 d9a6y, ra61t muo71t ", "tôi đang gõ tiếng Việt ở đây, rất mướt ", 70),
    ("wterm-retype", "vni", "xin chao{BS}{BS}a2o ba5n ", "xin chào bạn ", 90),
    # Bài nghiệm thu của người dùng: từ ĐẦU TIÊN gõ vào ô ngay sau khi focus mà phím thứ hai đã là phím dấu.
    ("wterm-limit-first-word", "vni", "d9a38ng ca61p ", "đẳng cấp ", 100),
    # {BACK}: người dùng rời terminal rồi quay lại giữa chừng (trình duyệt Gecko rời / gắn lại bộ gõ; chỗ terminal được nhớ
    # như ở bản phát hành — không ép). Con trỏ của terminal vẫn ở chỗ cũ: từ đầu tiên sau khi quay lại phải đúng NGAY, không
    # có rác nào ra dòng lệnh rồi mới được sửa (`line_repairs` phải là 0). Bài "new-line": quay lại lúc dấu nhắc đã xuống
    # hàng mới (cùng cột).
    ("wterm-back-first-word", "vni", "xin cha2o {BACK}d9a38ng ca61p ", "xin chào đẳng cấp ", 110),
    ("wterm-back-telex", "telex", "xin chaof {BACK}ddawngr caaps ", "xin chào đẳng cấp ", 110),
    ("wterm-back-new-line", "vni", "xin cha2o{RET}{BACK}d9a38ng ca61p ", "xin chào\u23ceđẳng cấp ", 110),
    # {NOPLACE}: bộ gõ không nhớ chỗ nào là terminal, nhưng ô vừa có bằng chứng ở bài trước (không gắn lại bộ gõ).
    ("wterm-noplace-first-word", "vni", "{NOPLACE}d9a38ng ca61p ", "đẳng cấp ", 110),
    ("wterm-noplace-telex", "telex", "{NOPLACE}ddawngr caaps ", "đẳng cấp ", 110),
    # {COLD}: như người vừa mở trang, vừa bấm vào terminal LẦN ĐẦU — bộ gõ được gắn lại (không còn gì đã biết về ô) và không
    # nhớ chỗ nào là terminal. Lần sửa đầu của từ tới trước mọi kết luận: nó đi đường ô web, dòng lệnh có rác một hai nhịp
    # phím, rồi cả dòng được sửa lại khi có kết luận. {COLD}{RIGHT}: thêm một phím mũi tên trước khi gõ (đầu chuỗi của
    # đường ô web chưa đáng tin — phím dấu bị giữ rồi chèn lại, terminal in nó cả ở keydown).
    ("wterm-cold-arrow-first-word", "vni", "{COLD}{RIGHT}d9a38ng ca61p ", "đẳng cấp ", 110),
    ("wterm-cold-arrow-telex", "telex", "{COLD}{RIGHT}ddawngr caaps ", "đẳng cấp ", 110),
    ("wterm-cold-arrow-sentence", "vni", "{COLD}{RIGHT}xin cha2o to6i d9ang go4 ", "xin chào tôi đang gõ ", 100),
    ("wterm-cold-fast", "vni", "{COLD}d9a38ng ca61p tuye65t d9o61i ", "đẳng cấp tuyệt đối ", 45),
    ("wterm-cold-user", "vni", "{COLD}cha2o ", "chào ", 120),
    # (bài {COLD} cũ, giờ là "lần đầu" thật:)
    # {COLD}: trình duyệt Gecko CHƯA TỪNG có bằng chứng ô nuốt phím (người mới mở trang lần đầu — bộ gõ không đặt dấu mốc
    # sớm ở ô rỗng): lần sửa đầu của từ đi đường ô web (dòng lệnh có rác một nhịp), dấu mốc đặt sau nó, có bằng chứng thì cả
    # từ được sửa lại ở phím kế tiếp. Ở Chromium: bộ gõ được gắn lại, chưa biết gì về ô.
    ("wterm-cold-first-word", "vni", "{COLD}d9a38ng ca61p ", "đẳng cấp ", 110),
    ("wterm-cold-telex", "telex", "{COLD}ddawngr caaps ", "đẳng cấp ", 110),
    ("wterm-cold-sentence", "vni", "{COLD}xin cha2o to6i d9ang go4 ", "xin chào tôi đang gõ ", 100),
    ("wterm-cold-late-tone", "vni", "{COLD}tie61ng vie65t a1 ", "tiếng việt á ", 100),
    ("wterm-cold-plain", "vni", "{COLD}ls -la /tmp ", "ls -la /tmp ", 80),
    # ⏎ ngay sau một từ phải trả lại nguyên văn: từ được sửa trước, rồi ⏎ phải tới terminal như một phím (không phải một dấu xuống dòng).
    ("wterm-enter-restore", "telex", "xin user{RET}chaof ", "xin user\u23cechào ", 100),
    ("wterm-enter-restore-vni", "vni", "xin file2{RET}cha2o ", "xin file2\u23cechào ", 100),
    # Từ mà phím ĐẦU đã phải sửa (Telex "w" → "ư"): chưa ký tự nào của từ vào ô lúc sửa.
    ("wterm-telex-w-first", "telex", "xin w tuw uwowcs ", "xin ư tư ước ", 110),
    # Trình duyệt bận 1,2 giây ({BUSYFRONT}) rồi nhận phím dồn cục, cách nhau vài mili giây: phím dấu tới trước khi trang kịp trả lời
    # về ký tự ngay trước nó. IME Lab 50986529843 (Chrome, Helium; trước khi sửa): "đẳngcấp" — mất dấu cách —, "bán d9a38ng".
    ("wterm-burst-pair", "vni", "xin cha2o{RET}d9a38ng c{BUSYFRONT}a6{WAIT1700}1p nhe1 ", "xin chào\u23ceđẳng cấp nhé ", 110),
    ("wterm-burst-word", "vni", "xin cha2o ba1n {BUSYFRONT}tu7o7ng{WAIT1700}2 nhe1 ", "xin chào bán tường nhé ", 110),
    ("wterm-burst-first", "vni", "{BUSYFRONT}d9a38ng ca61p{WAIT1700} a1 ", "đẳng cấp á ", 110),
    ("wterm-burst-backspace", "vni", "xin cha2o ba1n {BUSYFRONT}ca61p{BS}n{WAIT1700} a1 ", "xin chào bán cấn á ", 110),
    ("wterm-burst-telex", "telex", "xin chaof {BUSYFRONT}ddawngr caaps w{WAIT1700} as ", "xin chào đẳng cấp ư á ", 110),
    # → ở cuối dòng: bằng chứng bị bỏ (phím ấy có thể đưa focus đi), nhưng dòng lệnh đã có chữ. Sửa lại từ đầu tiên sau đó mà đếm thừa
    # một ký tự là mất dấu cách của người dùng — bài bắt đầu ở dòng rỗng thì không thấy được.
    ("wterm-arrow-word", "vni", "xin cha2o {RIGHT}d9a38ng ca61p ", "xin chào đẳng cấp ", 110),
    ("wterm-arrow-word-early", "vni", "xin cha2o {RIGHT}{MS:5}d{MS:110}9a38ng ca61p ", "xin chào đẳng cấp ", 110),
    ("wterm-arrow-fast", "vni", "xin cha2o {RIGHT}d9u7o7ng2 tuye65t nhe1 ", "xin chào đường tuyệt nhé ", 25),
    ("wterm-arrow-telex-w", "telex", "xin chaof {RIGHT}w tuw ", "xin chào ư tư ", 110),
    ("wterm-cold-telex-w-first", "telex", "{COLD}w tuw uwowcs ", "ư tư ước ", 110),
    # Từ đầu tiên ở ô vừa mở: dấu ngay ở phím thứ hai, và chữ HOA (xterm.js để chữ hoa lại trong ô nhập ẩn — trông như ô thường).
    ("wterm-cold-two-keys", "vni", "{COLD}a1 o63 ", "á ổ ", 110),
    ("wterm-cold-two-keys-telex", "telex", "{COLD}as oor ", "á ổ ", 110),
    ("wterm-cold-capital", "vni", "{COLD}D9u1ng ro62i ", "Đúng rồi ", 110),
    ("wterm-cold-capital-telex", "telex", "{COLD}DDungs roofi ", "Đúng rồi ", 110),
    # ⌫ lùi qua dấu cách, qua cả từ sau, qua hai từ, rồi đổi dấu từ ở đó (người dùng 2026-12-23: "backspace rồi đổi dấu đều phải được hết").
    ("wterm-bs-tone", "vni", "cha2o {BS}1 ba5n ", "cháo bạn ", 110),
    ("wterm-bs-late-tone", "vni", "chao {BS}2 ", "chào ", 110),
    ("wterm-bs-word", "vni", "cha2o ba5n{BS}{BS}{BS}{BS}1 ", "cháo ", 110),
    ("wterm-bs-word-telex", "telex", "chafo bajn{BS}{BS}{BS}{BS}s ", "cháo ", 110),
    ("wterm-bs-two-words", "vni", "to6i d9i ho5c{BS}{BS}{BS}{BS}{BS}{BS}{BS}1 ", "tối ", 90),
    ("wterm-bs-plain-word", "vni", "cha2o ban{BS}{BS}{BS}{BS}1 ", "cháo ", 110),
    ("wterm-bs-english", "telex", "chafo hello{BS}{BS}{BS}{BS}{BS}{BS}s ", "cháo ", 100),
    ("wterm-bs-typo", "vni", "vie6 {BS}t5 nam ", "việt nam ", 110),
    ("wterm-bs-mixed", "vni", "d9i {BS}{BS}{BS}d9e6m2 ", "đềm ", 110),
    ("wterm-bs-pause", "vni", "cha2o {BS}{WAIT3000}1 ", "cháo ", 110),
    # Dòng dài hơn 48 ký tự: ô nhập ẩn của fx.sh thật không bao giờ dời ở Gecko, cả phiên được sửa mà không biết ô là gì — từ đứng sau ký tự thứ
    # 48 từng nằm nguyên văn ("trang na22", bộ mô phỏng 2026-12-23).
    ("wterm-long-line", "vni", "{COLD}xin cha2o ca1c ba5n to6i d9ang go4 tie61ng vie65t tre6n trang na2y ra61t mu7o75t ",
     "xin chào các bạn tôi đang gõ tiếng việt trên trang này rất mượt ", 90),
    ("wterm-long-line-telex", "telex", "{COLD}xin chafo casc bajn tooi ddang gox tieesng vieejt treen trang nafy raast muwowjt ",
     "xin chào các bạn tôi đang gõ tiếng việt trên trang này rất mượt ", 90),
    # Dòng đầu tiên ngắn, ⏎, rồi gõ tiếp ngay ("d9938ng": phím bị giữ rồi gửi lại, terminal in hai lần).
    ("wterm-cold-enter", "vni", "{COLD}ls{RET}cha2o ba5n ", "ls\u23cechào bạn ", 90),
    ("wterm-cold-enter-fast", "vni", "{COLD}cha2o{RET}d9a38ng ca61p ", "chào\u23ceđẳng cấp ", 60),
    # Từ kết thúc bằng phím dấu, không gõ gì thêm (LAST_TESTS); mũi tên lùi về một từ rồi đổi dấu nó (CARET_TESTS).
    ("wterm-last-tone", "vni", "xin cu5", "xin cụ", 110),
    ("wterm-last-cold", "vni", "{COLD}cu5", "cụ", 110),
    ("wterm-last-cold-d9", "vni", "{COLD}d9", "đ", 110),
    ("wterm-last-cold-telex", "telex", "{COLD}cuj", "cụ", 110),
    ("wterm-last-burst", "vni", "xin {BUSYFRONT}cu5{WAIT1700}", "xin cụ", 110),
    ("wterm-left-tone", "vni", "lo71n {LEFT}2", "lờn ", 150),
    ("wterm-left-cold", "vni", "{COLD}lon {LEFT}2", "lòn ", 150),
    ("wterm-left-many", "vni", "cha2o ba5n {LEFT}{LEFT}{LEFT}{LEFT}{LEFT}1", "cháo bạn ", 110),
    ("wterm-left-telex", "telex", "lowns {LEFT}f", "lờn ", 150),
    ("wterm-left-word", "vni", "lo71n {LEFT}cha2o", "lớnchào ", 150),
    ("wterm-left-right", "vni", "lo71n x{LEFT}{LEFT}{LEFT}{RIGHT}2", "lờn x", 150),
    ("wterm-left-bs", "vni", "lo71n {LEFT}{BS}2", "lờ ", 150),
]
# Ô một ký tự tự chuyển focus sang ô kế tiếp (ô nhập mã xác nhận, ô chữ): mỗi phím vào đúng một ô, nguyên văn — bộ gõ được
# gắn lại ở mỗi ô nên không từ nào thành hình. Không ký tự nào người dùng không gõ được nằm trong ô (bản 1.15.6 soạn một ký
# tự không bề rộng làm dấu mốc ở Gecko: IME Lab 50069135202 bắt được nó nằm lại — "h|e|<U+200B>|l|l|o"). Kết quả mong đợi là
# thứ 27 / 28 lượt Gecko trước đó ghi được (mọi lượt đối chứng SWALLOW=off).
ADV_TESTS = [
    ("adv-telex", "telex", "aaddoo abc", "a|a|d|d|o|o| |a|b|c", 120),
    ("adv-vni", "vni", "d9a1o6 abc", "d|9|a|1|o|6| |a|b|c", 120),
    ("adv-vni-slow", "vni", "a1e2o3u4", "a|1|e|2|o|3|u|4", 300),
    ("adv-plain", "vni", "hello abc", "h|e|l|l|o| |a|b|c", 90),
    ("adv-code", "vni", "482913", "4|8|2|9|1|3", 90),
    ("adv-code-letters", "vni", "kx7q2m", "k|x|7|q|2|m", 90),
    ("adv-fast", "vni", "hello abc", "h|e|l|l|o| |a|b|c", 30),
    ("adv-roll", "vni", "{MS:8}hello abc", "h|e|l|l|o| |a|b|c", 8),
    ("adv-cold-plain", "vni", "{COLD}hello abc", "h|e|l|l|o| |a|b|c", 90),
    ("adv-cold-fast", "vni", "{COLD}kx7q2m", "k|x|7|q|2|m", 30),
]
# Ô tự viết lại `value` ở mỗi lần nhập (tự viết hoa): trang kết thúc mọi lần soạn giữa chừng, và chữ trên trang không bao giờ là chữ vừa gõ.
UPPER_TESTS = [
    ("upper-plain", "vni", "hello abc ", "HELLO ABC ", 90),
    ("upper-name", "vni", "nguyen van a ", "NGUYEN VAN A ", 90),
    ("upper-fast", "vni", "hello abc ", "HELLO ABC ", 30),
    ("upper-roll", "vni", "{MS:8}hello abc ", "HELLO ABC ", 8),
    ("upper-code", "vni", "ab12 cd34 ", "AB12 CD34 ", 90),
    ("upper-cold-plain", "vni", "{COLD}hello abc ", "HELLO ABC ", 90),
    ("upper-vni", "vni", "xin cha2o ", "XIN CHÀO ", 110),
    ("upper-telex", "telex", "xin chaof ", "XIN CHÀO ", 110),
    ("upper-vni-name", "vni", "Nguye64n Thi5 Hoa2 ", "NGUYỄN THỊ HÒA ", 90),
    ("upper-telex-name", "telex", "traanf thij hoaf ", "TRẦN THỊ HÒA ", 90),
    ("upper-vni-street", "vni", "so61 12 d9u7o7ng2 le6 lo7i5 ", "SỐ 12 ĐƯỜNG LÊ LỢI ", 60),
    ("upper-vni-bs", "vni", "tie61ng{BS}{BS}{BS}e65t ", "TIỆT ", 110),
    ("upper-vni-d9", "vni", "d9a38ng ca61p ", "ĐẲNG CẤP ", 90),
    # Các ô còn lại của trang, vào bằng ⇥: ô họ tên tự viết hoa chữ đầu mỗi từ, ô chỉ viết hoa chữ đầu. (Tới 1.18.0 ở Chromium: "Le6 Thi5 Hoa2".)
    ("upper-tab-title", "vni", "xin cha2o {TAB}le6 thi5 hoa2 ", "XIN CHÀO |Lê Thị Hòa |", 90),
    ("upper-tab-title-telex", "telex", "tooi {TAB}nguyeenx vawn anhs ", "TÔI |Nguyễn Văn Ánh |", 90),
    ("upper-tab-sentence", "vni", "xin {TAB}abc {TAB}o73 d9a6y ", "XIN |Abc |Ở đây ", 90),
    ("upper-tab-letters", "vni", "d9i {TAB}y1 a1i {TAB}a1 a5 ", "ĐI |Ý Ái |Á ạ ", 90),
    ("upper-tab-fast", "vni", "d9i {TAB}ha2 no65i {TAB}xin cha2o ", "ĐI |Hà Nội |Xin chào ", 45),
    # Ô mã giảm giá cũng tự viết hoa: con số dính liền từ đầu của ô là con số, không phải dấu. (Tới 1.19 ở nhân Gecko: "GIAM ", "HỀ".) Từ sau trở đi là tên, địa chỉ: đổi dấu như thường.
    ("upper-code-20", "vni", "giam20 ", "GIAM20 ", 90),
    ("upper-code-year", "vni", "he2026", "HE2026", 60),
    ("upper-code-1111", "vni", "le1111 ", "LE1111 ", 110),
    ("upper-name-retone", "vni", "le6 hoa21 ", "LÊ HÓA ", 110),
]
# Lượt đo (LAB_PROBE=own): mỗi phím SỐ được bộ gõ soạn (marked text) đúng ký tự của nó rồi chốt lại sau một lúc
# (`runOwnCharProbe` trong InputController) — không ký tự lạ nào vào trang. Số lẻ / chẵn: lúc trang đòi chốt giữa chừng thì
# bộ gõ tự chốt / để trình duyệt tự chốt. 1–2: soạn đúng 20 ms; 5–6: đúng 40 ms; 3–4: giữ 150 ms, cứ 3 ms hỏi ô của ký tự
# sau phần soạn (trang báo phần soạn về thì ô đó có dời không, sau bao lâu); 7–8: chốt ngay khi ô đó dời (hay sau 60 ms);
# 9–0: giữ 400 ms — phím kế tiếp tới lúc còn đang soạn. Chỉ ghi.
OWN_TESTS = [
    ("own-20-first", "vni", "1ab ", None, 300),
    ("own-20-second", "vni", "a1b ", None, 300),
    ("own-20-third", "vni", "ab1 ", None, 300),
    ("own-40-first", "vni", "5ab ", None, 300),
    ("own-40-third", "vni", "ab5 ", None, 300),
    ("own-hold-first", "vni", "3ab ", None, 300),
    ("own-hold-third", "vni", "ab3 ", None, 300),
    ("own-hold-even", "vni", "4ab ", None, 300),
    ("own-gate-first", "vni", "7ab ", None, 300),
    ("own-gate-second", "vni", "a7b ", None, 300),
    ("own-gate-third", "vni", "ab7 ", None, 300),
    ("own-gate-even", "vni", "8ab ", None, 300),
    # Nhịp gõ thật (100 ms một phím): bốn lần đo liền trong một dòng.
    ("own-20-pace", "vni", "1ab 1cd 1ef 1gh ", None, 100),
    ("own-40-pace", "vni", "5ab 5cd 5ef 5gh ", None, 100),
    ("own-gate-pace", "vni", "7ab 7cd 7ef 7gh ", None, 100),
    ("own-gate-pace-fast", "vni", "7ab 7cd 7ef 7gh ", None, 60),
    ("own-hold-pace", "vni", "3ab 3cd ", None, 200),
    # Phím kế tiếp tới lúc ký tự còn đang soạn (giữ 400 ms, phím sau 120 ms): bộ gõ chốt trong phím rồi để phím đi.
    ("own-coll-letter", "vni", "ab9cd ", None, 120),
    ("own-coll-space", "vni", "ab9 cd ", None, 120),
    ("own-coll-bs", "vni", "ab9{BS}cd ", None, 120),
    ("own-coll-bs-first", "vni", "9{BS}cd ", None, 120),
    ("own-coll-left", "vni", "ab9{LEFT}x ", None, 120),
    ("own-coll-enter", "vni", "ab9{RET}cd ", None, 120),
    ("own-coll-enter-first", "vni", "9{RET}cd ", None, 120),
    ("own-coll-esc", "vni", "ab9{ESC}cd ", None, 120),
]
OWN_ADV_TESTS = [
    ("own-adv-20", "vni", "1357", None, 200),
    ("own-adv-even", "vni", "2468", None, 200),
    ("own-adv-gate", "vni", "7a7b", None, 200),
    ("own-adv-hold", "vni", "3a3b", None, 300),
    ("own-adv-pace", "vni", "135791", None, 90),
]
# Lượt đo (LAB_PROBE=digits): bản Debug chạy một thí nghiệm ở mỗi phím số (`runLabProbe` trong InputController) — bộ đệm
# của trình duyệt ở các mốc sau đó nằm trong nhật ký Debug, sự kiện trang nhận nằm trong `page_events`. Chỉ ghi, không chấm.
PROBE_TESTS = [(f"probe-{d}", "vni", f"ab{d} ", None, 350) for d in "9012345678"] + [
    ("probe-raw", "vni", "abc de ", None, 120),
    ("probe-fresh-8", "vni", "a8 ", None, 350),
    # Dấu mốc ngay sau một ký tự vừa gõ (trang chậm chưa kịp báo nó), và ở ô chưa gõ gì.
    ("probe-fast-9", "vni", "a9{WAIT700} ", None, 40),
    ("probe-fast-0", "vni", "a0{WAIT700} ", None, 40),
    ("probe-empty-9", "vni", "9{WAIT700} ", None, 350),
]
# WebKit gắn bộ gõ MUỘN vào ô được trang tự focus (Dorion: chọn kênh xong gõ ngay — nhật ký máy người dùng 2026-12-16): ký
# tự đầu người dùng gõ đi thẳng vào trang, bộ gõ thấy phím thứ hai là phím đầu tiên ("d9a38ng" ra "d9ẳng").
# {LATE}: trang bỏ focus, một phím mũi tên cho AppKit thấy không còn ô soạn thảo (bộ gõ bị gỡ khỏi ô), rồi trang TỰ focus lại
# ô; mọi phím sau đó là phím thật — đúng chuỗi việc ở Dorion.
# {RAW:x}: như trên nhưng trang còn tự chèn x bằng JavaScript (ký tự đã lọt ra ngoài), rồi các phím sau gõ thật — không dùng
# cho ô Slate (chèn bằng JavaScript vào Slate không đặt con trỏ như một phím gõ thật). Bài cuối: phím đầu là dấu cách thì chữ
# có sẵn không được đụng tới.
LATE_FOCUS_TESTS = [
    ("late-focus-vni", "vni", "{LATE}d9a38ng ca61p ", "đẳng cấp ", 110),
    ("late-focus-telex", "telex", "{LATE}ddawngr caaps ", "đẳng cấp ", 110),
    ("late-focus-slow", "vni", "{LATE}d9a38ng ", "đẳng ", 250),
    ("late-focus-plain", "vni", "{LATE}xin cha2o to6i ", "xin chào tôi ", 110),
]
LATE_ATTACH_TESTS = [
    ("late-attach-vni", "vni", "{RAW:d}9a38ng ca61p ", "đẳng cấp ", 110),
    ("late-attach-telex", "telex", "{RAW:d}dawngr caaps ", "đẳng cấp ", 110),
    ("late-attach-slow", "vni", "{RAW:d}{WAIT450}9a38ng ", "đẳng ", 160),
    ("late-attach-two", "vni", "{RAW:to}6i d9i ", "tôi đi ", 110),
    # (Từ 1.15.8 từ đứng ngay trước con trỏ luôn được gõ tiếp, dù chữ ấy có sẵn: phím dấu đầu tiên sửa nó.)
    ("late-attach-existing", "vni", "{RAW:xin chao}2 d9i ", "xin chào đi ", 110),
    ("late-attach-space", "vni", "{RAW:ban} a1 ", "ban á ", 110),
]
# Trang fx.sh thật (`_FxSite`): cùng các bài của trang kiểu wterm, không bài nào có ⏎ (không gửi gì cho mô hình của trang).
# (Dòng ở đó chỉ đọc được tới con trỏ, và được dọn bằng ⌫: bài nào dời con trỏ thì đưa nó về cuối dòng.)
FX_TESTS = [(t[0], t[1], t[2] + "{RIGHT}" * max(0, t[2].count("{LEFT}") - t[2].count("{RIGHT}")) if "{LEFT}" in t[2] else t[2], t[3], t[4])
            for t in WTERM_TESTS if "{RET}" not in t[2]]
# Ô chat kiểu Telegram (field --chat): ứng dụng tự xử lý ⏎ trước bộ gõ rồi xoá trắng ô — bộ gõ còn giữ từ cuối của tin vừa gửi
# mà con trỏ đã về 0. Nhật ký máy người dùng 2026-11-26: từ đầu của tin kế tiếp đi nguyên văn ("d9a38ng"), rồi xoá gõ lại ở đầu ô
# thì bị soạn có gạch chân. Kết quả: các tin đã gửi cách nhau bằng "⏎", rồi chữ còn trong ô.
CHAT_TESTS = [
    ("chat-send", "vni", "tie61ng vie65t{RET}d9a38ng ca61p ", "tiếng việt⏎đẳng cấp ", 45),
    ("chat-send-fast", "vni", "tie61ng vie65t{RET}d9a38ng ca61p ", "tiếng việt⏎đẳng cấp ", 8),
    ("chat-send-telex", "telex", "tieengs vieetj{RET}ddawngr caaps ", "tiếng việt⏎đẳng cấp ", 45),
    ("chat-send-many", "vni", "xin chao{RET}tie61ng{RET}vie65t{RET}d9a38ng ca61p{RET}tuye65t ",
     "xin chao⏎tiếng⏎việt⏎đẳng cấp⏎tuyệt ", 45),
    # Từ đầu của tin kế tiếp gõ dở, xoá bằng ⌥⌫ rồi gõ lại ở đầu ô: không được gạch chân, phải ra dấu.
    ("chat-send-retype", "vni", "tie61ng{RET}d9a3{OPTBS}d9a38ng ca61p ", "tiếng⏎đẳng cấp ", 60),
    ("chat-send-retype2", "vni", "tie61ng{RET}d9{OPTBS}{WAIT300}d9{OPTBS}d9a38ng ", "tiếng⏎đẳng ", 60),
    ("chat-words", "vni", "Vie65t Nam, to6i ye6u tie61ng Vie65t d9a5i ho5c.", "Việt Nam, tôi yêu tiếng Việt đại học.", 45),
]
# Ô có gợi ý tự điền bôi đen sau con trỏ (?ac=1: như thanh địa chỉ của Firefox / Zen, ô tìm kiếm có gợi ý): phím dấu phải thay
# cả phần gợi ý đang bôi đen, không để nó dính lại thành chữ thật ("áxyz").
WEB_AC_TESTS = [
    ("ac-tone", "vni", "a1 ", "á ", 80),
    ("ac-tone-word", "vni", "tie61ng ", "tiếng ", 80),
    ("ac-words", "vni", "a1 tie61ng to6i a2 ", "á tiếng tôi à ", 80),
    ("ac-telex", "telex", "as tieengs tooi af ", "á tiếng tôi à ", 80),
    ("ac-fast", "vni", "a1 tie61ng to6i a2 ", "á tiếng tôi à ", 15),
]
# Ô EditContext / contenteditable: không có ⏎ / mũi tên / ⌘A của các bài chung (trang thử tự xử lý phím theo cách riêng).
WEB_EDIT_TESTS = [t for t in APP_TESTS if t[0] in ("vni-words", "vni-fast", "telex-words", "vni-backspace", "vni-punct",
                                                    "vni-bs-burst", "vni-fast3", "vni-abbrev", "telex-abbrev",
                                                    "vni-typo", "telex-typo", "vni-bs-words", "telex-bs-words",
                                                    "vni-burst", "telex-burst")] \
    + DELETE_RETYPE_TESTS + WEB_PARTIAL_TESTS + WEB_FLASH_TESTS + LAST_TESTS + CARET_TESTS + OVER_TESTS
# Gõ chậm, ngừng cả giây rồi mới ⌫ hay gõ dấu: ở ứng dụng Claude GTV từng coi khung chat là terminal từ phím ⌫ ấy (nhật ký của người dùng, 01/01/2027).
BACK_PAUSE_TESTS = [
    ("back-pause-word", "vni", "go{WAIT900}{BS}{BS}tie61ng ", "tiếng ", 120),
    ("back-pause-mark", "vni", "ban{WAIT900}{BS}n5 nhe1 ", "bạn nhé ", 120),
    ("back-pause-last", "vni", "xin chao{WAIT1000}{BS}o2 ", "xin chào ", 120),
    ("back-pause-slash", "vni", "/go{WAIT900}{BS}{BS}{BS}tie61p tu5c ", "tiếp tục ", 150),
    ("back-pause-slash2", "vni", "/{WAIT600}g{WAIT1700}o{WAIT900}{BS}{BS}{BS}{WAIT1400}tie61p tu5c ", "tiếp tục ", 150),
    ("back-slow", "vni", "{MS:700}tiep{BS}p{MS:100}61 tu5c ", "tiếp tục ", 100),
    ("mark-slow", "vni", "{MS:900}cu5 {MS:100}nhe1 ", "cụ nhé ", 100),
    ("mark-pause", "vni", "ba{WAIT3300}n{WAIT1500}5 nhe1 ", "bạn nhé ", 120),
    ("back-pause-telex", "telex", "ban{WAIT900}{BS}nj nhes ", "bạn nhé ", 120),
]
# Trình soạn Monaco thật trong trình duyệt (`PAGE_KINDS`): gõ như ô web thường, thêm từ đầu tiên sau khi gắn lại bộ gõ
# ({COLD}: chỗ này chưa từng được nhớ là terminal; không có {COLD}: nhớ theo `GECKO_PROOF` của lượt) và nhiều dòng.
# Trình soạn thật khác Slate (`EDITORS`): từ đầu tiên ở ô vừa được focus lại, gõ nhanh hơn trang kịp báo — ở Gecko lần sửa ấy gồm một chuỗi mồi rồi phần dọn nó.
ED_TESTS = [
    ("ed-first-vni", "vni", "{COLD}d9a38ng ca61p ", "đẳng cấp ", 45),
    ("ed-first-telex", "telex", "{COLD}ddawngr caaps ", "đẳng cấp ", 45),
    ("ed-first-slow", "vni", "{COLD}d9a38ng ca61p ", "đẳng cấp ", 110),
    ("ed-first-tone", "vni", "{COLD}a1 o6ng u7 ", "á ông ư ", 60),
    ("ed-first-last", "vni", "{COLD}a5", "ạ", 60),
    ("ed-first-cap", "vni", "{COLD}D9u1ng ro62i ", "Đúng rồi ", 60),
    ("ed-first-bs", "vni", "{COLD}d9a3k{BS}8ng ", "đẳng ", 60),
    ("ed-first-burst", "vni", "{COLD}d9a38ng ca61p ", "đẳng cấp ", 12),
    ("ed-first-again", "telex", "{COLD}tieengs vieetj ", "tiếng việt ", 45),
] + BACK_PAUSE_TESTS + BOLD_TESTS + SLATE_TESTS + OVER_TESTS + [t for t in WEB_EDIT_TESTS if t[0] in ("vni-words", "telex-words", "vni-backspace", "vni-bs-words", "telex-typo", "vni-fast")]
MONACO_TESTS = WEB_EDIT_TESTS + CARET_LINE_TESTS + [
    ("monaco-first-word", "vni", "{COLD}d9a38ng ca61p ", "đẳng cấp ", 110),
    ("monaco-first-telex", "telex", "{COLD}ddawngr caaps ", "đẳng cấp ", 110),
    ("monaco-first-tone", "vni", "{COLD}a1 o6ng u7 ", "á ông ư ", 120),
    ("monaco-lines", "vni", "xin cha2o{RET}d9a38ng ca61p{RET}a1 ", "xin chào\nđẳng cấp\ná ", 100),
    ("monaco-sentence", "vni", "to6i d9ang go4 tie61ng vie65t trong tri2nh soa5n ", "tôi đang gõ tiếng việt trong trình soạn ", 90),
    ("monaco-fast", "vni", "xin cha2o d9a38ng ca61p tuye65t d9o61i ", "xin chào đẳng cấp tuyệt đối ", 30),
]
# Chrome (Chromium: cũng là Electron, VS Code, Claude desktop…): gõ rất nhanh (bộ đệm văn bản phía trình duyệt cập nhật
# chậm sau lần thay của bộ gõ: có thể mất dấu) và ⌫ làm dời dấu thanh (kiểu cũ: "hoàn" ⌫ → "hòa"; Chromium có thể vừa
# nhận lần thay của bộ gõ vừa tự xoá).
CHROME_TESTS = APP_TESTS + DELETE_RETYPE_TESTS + WEB_PARTIAL_TESTS + WEB_FLASH_TESTS + LAST_TESTS + CARET_TESTS + CARET_LINE_TESTS + OVER_TESTS + [
    ("telex-fast8", "telex", "Vieetj Nam ddaij hocj tieengs Vieetj nguwowif ", "Việt Nam đại học tiếng Việt người ", 8),
    ("vni-fast6", "vni", "Vie65t Nam d9a5i ho5c tie61ng Vie65t ngu7o72i ", "Việt Nam đại học tiếng Việt người ", 6),
    ("telex-bs-tone", "telex", "hoafn{BS} ", "hòa ", 45),
    ("vni-bs-tone", "vni", "toa1n{BS} ", "tóa ", 45),
]
# Google Docs / Slides (`gdocs.html`, viết lại theo mã nhập liệu công khai của trang): ô nhận chữ không cho thấy gì của tài liệu, chỉ thay được ký tự ngay trước
# con trỏ. Từ ĐẦU TIÊN phải đúng, không gạch chân, ở mọi trình duyệt.
# Ô bảng tính của Google Sheets (`sheet.html`): ô nhập khuất phía trên trang, mở ra ở chữ đầu tiên; ký tự vô hình trong đó bị trang bỏ đi 250 ms sau khi tay ngừng.
SHEET_TESTS = [
    ("sheet-word", "vni", "d9a38ng ca61p{RET}", "đẳng cấp\u23ce", 110),
    ("sheet-telex", "telex", "ddawngr caaps{RET}", "đẳng cấp\u23ce", 110),
    ("sheet-fast", "vni", "d9a38ng{RET}ca61p{RET}tuye65t{RET}", "đẳng\u23cecấp\u23cetuyệt\u23ce", 40),
    ("sheet-pause-mark", "vni", "d9a{WAIT420}3{WAIT420}8ng{RET}", "đẳng\u23ce", 110),
    ("sheet-pause-first", "vni", "d{WAIT420}9i{RET}cu{WAIT420}5{RET}", "đi\u23cecụ\u23ce", 110),
    ("sheet-pause-last", "vni", "xin cu{WAIT900}5{RET}", "xin cụ\u23ce", 110),
    ("sheet-pause-telex", "telex", "tieng{WAIT420}es{RET}uw{WAIT420}s{RET}", "tiếng\u23ceứ\u23ce", 110),
    ("sheet-one-letter", "vni", "a{WAIT420}1{RET}o6{WAIT420}1{RET}", "á\u23ceố\u23ce", 110),
    ("sheet-capital", "vni", "D9u1ng{RET}A{WAIT420}1{RET}", "Đúng\u23ceÁ\u23ce", 110),
    ("sheet-w", "telex", "w tw{RET}w{WAIT420}s{RET}", "ư tư\u23ceứ\u23ce", 110),
    ("sheet-typo", "vni", "tie61nk{BS}g{RET}d9a3k{WAIT420}{BS}{WAIT420}8ng{RET}", "tiếng\u23ceđẳng\u23ce", 110),
    ("sheet-numbers", "vni", "2024{RET}15{RET}a1{RET}", "2024\u23ce15\u23ceá\u23ce", 110),
    ("sheet-words-pause", "vni", "xin{WAIT420} cha{WAIT420}2o ba{WAIT420}5n{RET}", "xin chào bạn\u23ce", 110),
]
# Trang luyện gõ (`typetest.html`): ô nhập được đặt lại ngay trong phím cách, và từ cuối dòng thì trang chặn mọi lần thay chữ làm tràn dòng. Câu phải gõ là câu của trang ấy (`WORDS`).
TYPETEST_TESTS = [
    ("typetest-late", "vni", "hay d9o7i5 a8n thi thay62 em d9uoc75 duoi71 nam nuoc71 nhe1 am61 nguoi72 u72 o73 lon71 ", "hay đợi ăn thi thầy em được dưới nam nước nhé ấm người ừ ở lớn ", 95),
    ("typetest-inside", "vni", "hay d9o75i a8n thi tha62y em d9u7o75c du7o71i nam nu7o71c nhe1 a61m ngu7o72i u72 o73 lo71n ", "hay đợi ăn thi thầy em được dưới nam nước nhé ấm người ừ ở lớn ", 95),
    ("typetest-fast", "vni", "hay d9o7i5 a8n thi thay62 em d9uoc75 duoi71 nam nuoc71 nhe1 am61 nguoi72 u72 o73 lon71 ", "hay đợi ăn thi thầy em được dưới nam nước nhé ấm người ừ ở lớn ", 60),
    ("typetest-telex", "telex", "hay ddowij awn thi thaayf em dduwowcj duwowis nam nuwowcs nhes aams nguwowif uwf owr lowns ", "hay đợi ăn thi thầy em được dưới nam nước nhé ấm người ừ ở lớn ", 95),
    ("typetest-typo", "vni", "hay d9oi{BS}7i5 a8nh{BS} thi thay62 emk{BS} d9uoc75 ", "hay đợi ăn thi thầy em được ", 95),
    ("typetest-pause", "vni", "hay{WAIT700} d9o7i{WAIT700}5 a{WAIT700}8n thi{WAIT700} thay62 em ", "hay đợi ăn thi thầy em ", 95),
]
DOCS_TESTS = [
    ("docs-first-word", "vni", "{COLD}d9a38ng ca61p ", "đẳng cấp ", 110),
    ("docs-first-telex", "telex", "{COLD}ddawngr caaps ", "đẳng cấp ", 110),
    ("docs-first-tone", "vni", "{COLD}a1 o6ng u7 ", "á ông ư ", 120),
    ("docs-words", "vni", "xin cha2o ba5n d9a38ng ca61p ", "xin chào bạn đẳng cấp ", 100),
    ("docs-late-tones", "vni", "xin chao2 tieng61 viet65 duong972 ", "xin chào tiếng việt đường ", 100),
    ("docs-sentence", "vni", "to6i d9ang go4 tie61ng Vie65t o73 d9a6y, ra61t muo71t ", "tôi đang gõ tiếng Việt ở đây, rất mướt ", 80),
    ("docs-fast", "vni", "d9a38ng ca61p tuye65t d9o61i nhe1 ", "đẳng cấp tuyệt đối nhé ", 40),
    ("docs-last-tone", "vni", "xin cu5", "xin cụ", 110),
    ("docs-capital", "vni", "D9", "Đ", 110),
    ("docs-telex", "telex", "ddawngr caaps tuyeetj ddoois ", "đẳng cấp tuyệt đối ", 90),
    ("docs-telex-w", "telex", "xin w tuw uwowcs ", "xin ư tư ước ", 110),
    ("docs-telex-english", "telex", "xin user class ok ", "xin user class ok ", 100),
    ("docs-typo", "vni", "tie61nj{BS}g d9a38nv{BS}g ", "tiếng đẳng ", 100),
    ("docs-backspace", "vni", "xin tie61ng{BS}{BS}{BS}e65t ", "xin tiệt ", 100),
    ("docs-backspace-tone", "vni", "xin cha2o{BS}{BS}a1 ", "xin chá ", 110),
    ("docs-left", "vni", "lo71n {LEFT}2", "lờn ", 130),
    ("docs-left-two", "vni", "ban oi{LEFT}{LEFT}{LEFT}5", "bạn oi", 130),
    ("docs-enter", "vni", "xin cha2o{RET}d9a38ng ca61p{RET}a1 ", "xin chào\u23ceđẳng cấp\u23ceá ", 110),
    ("docs-plain", "vni", "hello the world v1 ", "hello the world v1 ", 80),
    # Trang vừa tải còn bận: phím dấu tới trước khi trang làm xong chữ đầu tiên. Và gõ đè lên chữ đang bôi đen: ô ẩn lúc ấy lại khác.
    ("docs-first-fast", "vni", "{COLD}d9a38ng ca61p ", "đẳng cấp ", 30),
    ("docs-first-fast-tone", "vni", "{COLD}a1 cu5 ", "á cụ ", 30),
    ("docs-first-fast-telex", "telex", "{COLD}w tuw ddawngr ", "ư tư đẳng ", 30),
    ("docs-first-last", "vni", "{COLD}cu5", "cụ", 110),
    ("docs-over", "vni", "xin chao{SHIFTLEFT}{SHIFTLEFT}{SHIFTLEFT}{SHIFTLEFT}d9a38ng ca61p ", "xin đẳng cấp ", 110),
    ("docs-over-fast", "vni", "xin chao{SHIFTLEFT}{SHIFTLEFT}{SHIFTLEFT}{SHIFTLEFT}{MS:30}d9a38ng ca61p ", "xin đẳng cấp ", 110),
    ("docs-over-telex", "telex", "xin chao{SHIFTLEFT}{SHIFTLEFT}{SHIFTLEFT}{SHIFTLEFT}w tuw ", "xin ư tư ", 110),
    ("docs-over-all", "vni", "xin chao{CMDA}d9a38ng ", "đẳng ", 130),
    ("docs-over-delete", "vni", "xin chao{CMDA}{BS}d9a38ng ", "đẳng ", 130),
]
# Ô mật khẩu (2026-12-22: macOS 27 không còn chuyển sang ABC ở đó, GTV vẫn nhận phím và sửa chữ — người dùng không thấy gì ngoài các
# dấu chấm): mọi phím đi nguyên văn; ⇥ sang ô thường cạnh nó thì lại gõ tiếng Việt. Kết quả là "<mật khẩu>|<ô thường>".
PASSWORD_TESTS = [
    ("pass-vni", "vni", "hoa123", "hoa123|", 90),
    ("pass-vni-word", "vni", "d9a38ng6", "d9a38ng6|", 60),
    ("pass-vni-fast", "vni", "minh2024", "minh2024|", 20),
    ("pass-telex", "telex", "password", "password|", 90),
    ("pass-telex-brackets", "telex", "wow[x]ww", "wow[x]ww|", 60),
    ("pass-then-text", "vni", "hoa1{TAB}d9a38ng ca61p ", "hoa1|đẳng cấp ", 90),
    ("pass-telex-then-text", "telex", "wss{TAB}ddawngr caaps ", "wss|đẳng cấp ", 90),
]
# Trang biểu mẫu (`?forms=1`): những ô thường mà cách bộ gõ dò terminal trong trang từng (hay suýt) làm hỏng — ô đã đầy làm phím biến mất
# như terminal, ô số lọc phím, click sang ô khác giữa một từ — và ô chat trang tự xoá sau ⏎. {AT:<ô>:<n>}: click thật vào trước ký tự thứ n.
# Mọi bài: không ký tự xoá nào (U+007F) được nằm lại trong ô (`run_apps`).
FORMS_TESTS = [
    ("forms-full-retype", "vni", "{AT:a:0}ba5n tie61ng{BS}{BS}a1 ", "bạn á |||", 110),
    ("forms-full-next", "vni", "{AT:a:0}ho5c sinh gio3i{WAIT300}{AT:b:0}d9i to6i ", "học si|đi tôi ||", 110),
    ("forms-full-next-telex", "telex", "{AT:a:0}hocj sinh gioir{WAIT300}{AT:b:0}ddi tooi ", "học si|đi tôi ||", 110),
    ("forms-digits-next", "vni", "{AT:c:0}so61 0912{WAIT300}{AT:b:0}d9i to6i ", None, 110),
    ("forms-digits-only", "vni", "{AT:c:0}0912 345{WAIT300}{AT:b:0}d9i ", "|đi |0912345|", 110),
    # Click sang chỗ khác giữa một từ chưa có dấu cách: từ gõ ở chỗ mới là từ mới.
    ("forms-click-midword", "vni", "{AT:b:0}mot hai ba ho5c{WAIT1200}{AT:b:4}{WAIT900}d9i ", "|mot đi hai ba học||", 110),
    ("forms-click-midword-telex", "telex", "{AT:b:0}mot hai ba hocj{WAIT1200}{AT:b:4}{WAIT900}ddi ", "|mot đi hai ba học||", 110),
    ("forms-click-other-field", "vni", "{AT:b:0}xin tie61ng{WAIT1200}{AT:d:0}{WAIT900}d9a38ng ca61p ", "|xin tiếng||đẳng cấp ", 110),
    # Bấm sang ô khác, hay bấm nút gửi, lúc từ đang gõ còn dở rồi gõ ngay (tự tìm ra 2026-12-28): mấy phím đầu từng bị tính vào từ cũ — nằm nguyên phím, mất chữ, hay thừa chữ.
    ("forms-away", "vni", "{AT:b:0}xe{WAIT400}{AT:d:0}cu5 ", "|xe||cụ ", 90),
    ("forms-away-name", "vni", "{AT:b:0}d9a38ng{WAIT400}{AT:d:0}Nguye64n Va8n A ", "|đẳng||Nguyễn Văn A ", 80),
    ("forms-away-telex", "telex", "{AT:b:0}ys{WAIT400}{AT:d:0}ddi ddaau ", "|ý||đi đâu ", 90),
    ("forms-away-digits", "vni", "{AT:b:0}xe{WAIT400}{AT:d:0}123 d9o62ng ", "|xe||123 đồng ", 80),
    ("forms-away-text", "vni", "{AT:d:0}abc xyz {WAIT400}{AT:b:0}xe{WAIT400}{AT:d:8}cu5 ", "|xe||abc xyz cụ ", 90),
    ("forms-send-next", "vni", "{AT:d:0}nghie6ng{WAIT500}{AT:s:0}qua3 ta1o ", "|||nghiêng\u23cequả táo ", 90),
    ("forms-send-next-telex", "telex", "{AT:d:0}hocj sinh gioir{WAIT500}{AT:s:0}soos 7 ", "|||học sinh giỏi\u23cesố 7 ", 90),
    ("forms-away-now", "vni", "{AT:b:0}xe{WAIT300}{GO:d:0}{WAIT150}cu5 ", "|xe||cụ ", 80),
    ("forms-away-now-text", "vni", "{AT:d:0}abc xyz {WAIT400}{AT:b:0}xe{WAIT300}{GO:d:8}{WAIT150}cu5 ba5n ", "|xe||abc xyz cụ bạn ", 80),
    ("forms-away-now-name", "vni", "{AT:b:0}d9a38ng{WAIT300}{GO:d:0}{WAIT150}D9u1ng ro62i ", "|đẳng||Đúng rồi ", 70),
    ("forms-away-now-telex", "telex", "{AT:b:0}ys{WAIT300}{GO:d:0}{WAIT150}dd ddi ", "|ý||đ đi ", 80),
    ("forms-away-now-digits", "vni", "{AT:b:0}xe{WAIT300}{GO:d:0}{WAIT150}123 d9o62ng ", "|xe||123 đồng ", 80),
    ("forms-send-now", "vni", "{AT:d:0}nghie6ng{WAIT300}{GO:s:0}{WAIT150}qua3 ta1o ", "|||nghiêng\u23cequả táo ", 80),
    ("forms-send-now-telex", "telex", "{AT:d:0}hocj sinh gioir{WAIT300}{GO:s:0}{WAIT150}soos 7 ", "|||học sinh giỏi\u23cesố 7 ", 80),
    ("forms-send-twice", "vni", "{AT:d:0}d9i{WAIT400}{AT:s:0}cu5{WAIT400}{AT:s:0}ba5n ", "|||đi\u23cecụ\u23cebạn ", 90),
    # Ô chat trang tự xoá trắng một nhịp sau ⏎; từ đầu của tin sau bắt đầu bằng một phím sửa.
    ("forms-chat", "vni", "{AT:d:0}xin cha2o{RET}d9a38ng ca61p{RET}a1 ", "|||xin chào\u23ceđẳng cấp\u23ceá ", 110),
    ("forms-chat-telex-w", "telex", "{AT:d:0}xin chao{RET}{WAIT250}wf ban{RET}{WAIT250}w tuw ", "|||xin chao\u23ceừ ban\u23ceư tư ", 110),
    # Trình duyệt bận 1,2 giây rồi nhận phím dồn cục.
    ("forms-burst", "vni", "{AT:b:0}xin cha2o {BUSYFRONT}d9a38ng ca61p tu{WAIT1700}ye65t ", "|xin chào đẳng cấp tuyệt ||", 110),
    ("forms-burst-first", "vni", "{AT:b:0}{WAIT300}{BUSYFRONT}d9a38ng ca61p{WAIT1700} a1 ", "|đẳng cấp á ||", 110),
    ("forms-burst-telex", "telex", "{AT:b:0}xin {BUSYFRONT}ddawngr caaps w{WAIT1700} as ", "|xin đẳng cấp ư á ||", 110),
]
FORMS_TESTS += CARET_CLICK_TESTS
# Trang quá tải: mỗi phím bận 220 ms, phím tới nhanh hơn trang xử lý — trang tụt lại cả chục phím.
FORMS_SLOW_TESTS = [
    ("forms-overload", "vni", "{AT:b:0}{WAIT600}Vie65t Nam d9a5i ho5c d9a38ng tie61ng ngu7o72i ", "|Việt Nam đại học đẳng tiếng người ||", 60),
    ("forms-overload-telex", "telex", "{AT:b:0}{WAIT600}Vieetj Nam ddaij hocj tieengs nguwowif ", "|Việt Nam đại học tiếng người ||", 60),
    ("forms-overload-two", "vni", "{AT:b:0}{WAIT600}xin cha2o ca1c ba5n{WAIT3000} to6i la2 ai d9a6y ", "|xin chào các bạn tôi là ai đây ||", 60),
]
# View tự vẽ "mù con trỏ" (field.swift --blind: như view terminal GPUI / Herdr / Zed khi GTV chưa biết ứng dụng): mọi từ phải ra
# đúng (gõ bằng marked text), không từ nào đi nguyên văn. Không có ⌘A (view không có menu Edit).
BLIND_TESTS = [t for t in APP_TESTS if t[0] not in ("vni-shortcut", "vni-optbs")] + [
    ("telex-first-word", "telex", "ddawngf ", "đằng ", 45),
    ("vni-first-word-fast", "vni", "d9a82ng tie61ng ", "đằng tiếng ", 10),
]
# Ứng dụng SDL 2 / SDL 3 (sdl_field.c) và Tk (tk_field.py): view tự vẽ bỏ qua vùng cần thay, không cho đọc chữ — GTV phải nhận ra bộ
# công cụ và soạn từ NGAY từ từ đầu tiên (tới 1.15.6: từ đầu sau mỗi click đi nguyên văn). ⏎ giữa một từ đang soạn là việc của bộ gõ ở
# các ứng dụng ấy: không có bài nào như vậy.
SELFDRAWN_TESTS = [
    ("selfdrawn-first-word", "vni", "d9a38ng ca61p ", "đẳng cấp ", 110),
    ("selfdrawn-first-telex", "telex", "ddawngr caaps ", "đẳng cấp ", 110),
    ("selfdrawn-first-tone", "vni", "a1 o6ng u7 ", "á ông ư ", 110),
] + [t for t in APP_TESTS if t[0] in ("vni-words", "vni-fast", "telex-words", "vni-backspace", "vni-punct", "vni-fast3", "vni-abbrev",
                                      "telex-abbrev", "vni-burst", "telex-burst")]
# Trang chậm (mỗi phím bận 100 ms): người dùng gõ "d9a38ng" ra "đa38ng" / "đả8ng" ở Electron.
CHROME_SLOW_TESTS = [
    ("slow-dang-60", "vni", "d9a38ng ", "đẳng ", 60),
    ("slow-dang-120", "vni", "d9a38ng ", "đẳng ", 120),
    ("slow-vni-words", "vni", "Vie65t Nam, d9a5i ho5c d9a38ng tie61ng ", "Việt Nam, đại học đẳng tiếng ", 70),
    ("slow-telex-words", "telex", "Vieetj Nam ddaij hocj tieengs nguwowif ", "Việt Nam đại học tiếng người ", 70),
    ("slow-bs-tone", "telex", "hoafn{BS} ", "hòa ", 70),
    ("slow-bs-retype", "vni", "tie61ng{BS}{BS}{BS}e65t ", "tiệt ", 70),
    # Trang chậm: từ gõ lại có thể đi nguyên văn (bộ gõ không sửa ở chỗ chưa chắc) — chỉ ghi lại, không chấm.
    ("slow-optbs", "vni", "tie61ng vie65t{OPTBS}d9a38ng ca61p ", None, 70),
    ("slow-cmdbs", "vni", "tuye65t vo72i{CMDBS}d9a38ng ca61p tuye65t ", None, 70),
]
CHROME = "/Applications/Google Chrome.app"
CHROME_ID = "com.google.Chrome"
# Trình duyệt cho các bài ô web: <trình duyệt><kiểu trang> — "chrome", "chromeslow", "firefoxce"…
BROWSERS = {
    "chrome": (CHROME, CHROME_ID),
    # Helium (Chromium; trình duyệt người dùng gõ ở fx.sh — đúng bản họ dùng, cài bằng cask helium-browser).
    "helium": ("/Applications/Helium.app", "net.imput.helium"),
    # Brave: một bản Chromium của hãng khác, để chắc cách nhận ra ô nuốt phím không dựa vào riêng Chrome / Helium.
    "brave": ("/Applications/Brave Browser.app", "com.brave.Browser"),
    # Một ứng dụng Electron tối giản (dựng ở bước "Install Electron" của ime-lab.yml) mở đúng các trang này ở KHUNG CHÍNH, có kèm xterm.js như ứng dụng Claude, ZCode, T3 Code: GTV không coi nó là trình duyệt, mà phải tự biết ô nào là terminal.
    "electron": ("/tmp/l/ElectronChat.app", "com.gtv.lab.electron"),
    # Gecko (Firefox, Zen): trả lời bộ gõ từ một bộ đệm chỉ cập nhật khi trang báo về, không hỏi đồng bộ sang trang được.
    "firefox": ("/Applications/Firefox.app", "org.mozilla.firefox"),
    "zen": ("/Applications/Zen.app", "app.zen-browser.zen"),
    # LibreWolf (Gecko, bật sẵn chống lấy dấu vân tay — privacy.resistFingerprinting): trình duyệt người dùng báo lỗi fx.sh.
    "librewolf": ("/Applications/LibreWolf.app", "net.librewolf.librewolf"),
    # WebKit (Safari; cùng lõi với WKWebView của các ứng dụng Tauri như Dorion).
    "safari": ("/Applications/Safari.app", "com.apple.Safari"),
}
CHROMIUMS = ("chrome", "helium", "brave", "electron")
# "slate": ô soạn thảo Slate thật (thư viện của ô soạn tin Discord — Dorion, Serein web…), nạp từ unpkg.
# "wterm": terminal trong trang kiểu wterm (trang fx.sh), xem `WTERM_TESTS`.
# "xterm": terminal xterm.js thật; "xtermfar": máy chủ ở xa, chữ in lại chậm; "xtermtui", "xtermstream": chương trình chiếm cả màn hình.
# "fx": trang fx.sh thật (chỉ trình duyệt Chromium — đọc kết quả qua Chrome DevTools Protocol), xem `_FxSite`.
# "rich": như "ce" nhưng trình duyệt giữ dấu cách cuối dòng là U+00A0 (ô soạn thư của Gmail và mọi ô không đặt white-space: pre-wrap).
# "ev" / "wtermev": ô thường / trang kiểu wterm có ghi lại mọi sự kiện trang nhận (lượt đo, xem `PROBE_TESTS`).
# "adv": dãy ô một ký tự tự chuyển focus sang ô kế tiếp (ô nhập mã xác nhận, ô chữ) — ô mới nào cũng rỗng, ký tự vừa gõ
# nằm ở ô trước; bộ gõ không được coi đó là ô nuốt phím (`ADV_TESTS`).
# "monaco": trình soạn Monaco thật (VS Code web, GitHub.dev, LeetCode…), nạp từ unpkg: ô nhận chữ là một textarea ẩn mà
# trang tự viết lại sau mỗi lần nhập (trên macOS nó giữ TỪ đứng trước con trỏ) — một kiểu ô "trang tự quản" khác hẳn
# terminal vẽ trong trang; phần theo dõi ô nuốt phím không được làm nó đổi (`MONACO_TESTS`).
PAGE_KINDS = {"": "", "slow": "?slow=100", "ec": "?ec=1", "chat": "?ec=2", "chatslow": "?ec=2&slow=20", "chatstill": "?ec=2&slow=20&still=5000", "chatnext": "?ec=2&slow=20&next=1", "ce": "?ce=1", "rich": "?ce=2", "ac": "?ac=1", "slate": "?slate=1",
              "wterm": "?wterm=1", "fx": None, "ev": "?ev=1", "wtermev": "?wterm=1&ev=1", "adv": "?adv=1",
              "advslow": "?adv=1&slow=60", "upper": "?upper=1", "upperslow": "?upper=1&slow=60",
              "monaco": "?monaco=1", "pass": "?pass=1", "docs": "gdocs.html", "docsev": "gdocs.html?ev=1", "docsslow": "gdocs.html?slow=60", "docsdefer": "gdocs.html?defer=1", "docsfresh": "gdocs.html?fresh=1&ev=1", "docsfreshhang": "gdocs.html?fresh=1&ev=1&hang=260", "docsfreshjam": "gdocs.html?fresh=1&ev=1&jam=330", "docsfreshslow": "gdocs.html?fresh=1&ev=1&slow=60", "docsfreshdefer": "gdocs.html?fresh=1&ev=1&defer=1", "docsfreshlate": "gdocs.html?fresh=1&ev=1&late=1", "docsfreshmid": "gdocs.html?fresh=1&ev=1&giua=1", "docsfreshhoa": "gdocs.html?fresh=1&ev=1&hoa=1", "docsfreshhoaslow": "gdocs.html?fresh=1&ev=1&hoa=1&slow=60", "docshoa": "gdocs.html?ev=1&hoa=1", "docsfreshsan": "gdocs.html?fresh=1&ev=1&san=Nam%20nay%20tr%E1%BB%9Di%20%C4%91%E1%BA%B9p&tai=4", "docsfreshsanslow": "gdocs.html?fresh=1&ev=1&slow=60&san=Nam%20nay%20tr%E1%BB%9Di%20%C4%91%E1%BA%B9p&tai=4",
              "docsreal": None, "sheet": "sheet.html?ev=1", "sheetafter": "sheet.html?after=1&ev=1", "sheetslow": "sheet.html?slow=60&ev=1", "typetest": "typetest.html?ev=1",
              "xterm": "?xterm=1", "xtermev": "?xterm=1&ev=1", "wtermslow": "?wterm=1&slow=60", "xtermslow": "?xterm=1&slow=60",
              "xtermfar": "?xterm=1&echo=90", "xtermtui": "?xterm=1&tui=1&echo=30", "xtermstream": "?xterm=1&tui=2&echo=30", "forms": "?forms=1", "formsslow": "?forms=1&slow=220"}
# Trình soạn thật khác Slate (`?ed=`), lúc thường và lúc trang bận 60 ms ở mỗi phím (từ đầu tiên được sửa trước khi trang kịp báo chữ nào về).
# "cke5" (CKEditor 5: Teams, nhiều trang quản trị), "cke4" (CKEditor 4: diễn đàn, trang quản trị cũ), "tiny" (TinyMCE: WordPress, Joomla), "ace" (Ace: bảng điều khiển AWS, trang chấm bài), "cm5" (CodeMirror 5:
# W3Schools, Jupyter, HedgeDoc), "trix" (Basecamp, HEY), "editorjs" (trình soạn theo khối), "rooster" (Outlook trên web): nạp từ jsDelivr.
EDITORS = ("lexical", "pm", "tiptap", "quill", "cm", "draft", "cke5", "cke4", "tiny", "ace", "cm5", "trix", "editorjs", "rooster")
PAGE_KINDS.update({k: f"?ed={k}" for k in EDITORS})
PAGE_KINDS.update({k + "slow": f"?ed={k}&slow=60" for k in EDITORS})
PAGE_KINDS["slateslow"] = "?slate=1&slow=60"
# Ô chat nằm trong một khung nhúng của trang KHÁC nguồn (localhost trong 127.0.0.1): trình duyệt chạy nó ở tiến trình riêng và không cho bộ gõ biết con trỏ đứng đâu trên màn
# hình — như khung chat trong VS Code, ô soạn tin của Zalo.
PAGE_KINDS["frame"], PAGE_KINDS["frameslow"], PAGE_KINDS["frameforms"] = "?frame=1", "?frame=1&slow=60", "?frame=1&forms=1"
FRAME_PAGE = """<!doctype html><meta charset=utf-8><title>GTV Lab frame</title><style>html,body{margin:0;height:100%;overflow:hidden}iframe{border:0;width:100%;height:100%;display:block}</style>
<iframe id=f></iframe><script>
const f = document.getElementById('f'), go = () => { f.focus(); f.contentWindow.focus(); }, q = new URLSearchParams(location.search);
q.delete('frame'); q.set('inner', '1'); if (!q.get('forms')) q.set('ce', '1');
f.src = 'http://localhost:' + location.port + '/?' + q;
f.onload = () => { go(); setTimeout(go, 300); setTimeout(go, 1000); };
</script>"""
FIREFOX_PREFS = {
    "browser.shell.checkDefaultBrowser": False, "browser.aboutwelcome.enabled": False,
    "browser.startup.homepage_override.mstone": "ignore", "startup.homepage_welcome_url": "",
    "startup.homepage_welcome_url.additional": "", "browser.startup.firstrunSkipsHomepage": True,
    "datareporting.policy.dataSubmissionPolicyBypassNotification": True, "datareporting.policy.firstRunURL": "",
    "datareporting.healthreport.uploadEnabled": False, "toolkit.telemetry.reportingpolicy.firstRun": False,
    "browser.tabs.warnOnClose": False, "browser.warnOnQuit": False, "browser.sessionstore.resume_from_crash": False,
    "app.update.enabled": False, "app.update.auto": False, "browser.translations.automaticallyPopup": False,
    "browser.startup.page": 0, "signon.rememberSignons": False, "browser.search.suggest.enabled": False,
    "layout.spellcheckDefault": 0, "browser.preonboarding.enabled": False, "termsofuse.bypassNotification": True,
    "browser.uitour.enabled": False, "trailhead.firstrun.didSeeAboutWelcome": True, "browser.tabs.firefox-view": False,
    "zen.welcome-screen.seen": True, "zen.welcome-screen.enabled": False, "zen.updates.show-update-notification": False,
    # Hộp "Update available" của Zen chiếm focus (lab 45776448337: chữ không tới trang).
    "app.update.disabledForTesting": True, "app.update.doorhanger": False, "app.update.silent": True,
    "app.update.badge": False, "app.update.checkInstallTime": False,
    "browser.newtabpage.activity-stream.showSponsoredTopSites": False, "extensions.pocket.enabled": False,
}


def web_tests(kind):
    """Các bài của một kiểu trang (`PAGE_KINDS`) — cả `tools/local/thu.py` cũng dùng."""
    if kind in ("cm5", "ace"):
        return ED_TESTS + [t for t in WEB_EDIT_TESTS if t[0] not in {e[0] for e in ED_TESTS}]
    if kind.removesuffix("slow") in EDITORS or kind == "slateslow":
        return ED_TESTS
    if kind.startswith("docs"):
        return DOCS_TESTS
    if kind.startswith("sheet"):
        return SHEET_TESTS
    if kind == "typetest":
        return TYPETEST_TESTS
    if kind in ("chat", "chatslow", "chatstill", "chatnext"):
        return BACK_PAUSE_TESTS + WEB_EDIT_TESTS
    if kind in ("wtermslow", "xtermslow"):
        return WTERM_SLOW_TESTS + WTERM_TESTS
    return {"": CHROME_TESTS, "slow": CHROME_SLOW_TESTS, "ac": WEB_AC_TESTS, "fx": FX_TESTS, "slate": SLATE_TESTS + WEB_EDIT_TESTS, "wterm": WTERM_TESTS, "wtermev": WTERM_TESTS,
            "ev": CHROME_TESTS, "adv": ADV_TESTS, "advslow": ADV_TESTS, "upper": UPPER_TESTS, "upperslow": UPPER_TESTS, "monaco": MONACO_TESTS, "pass": PASSWORD_TESTS,
            "forms": FORMS_TESTS, "frameforms": FORMS_TESTS, "formsslow": FORMS_SLOW_TESTS, **{k: WTERM_TESTS for k in ("xterm", "xtermev", "xtermfar", "xtermtui", "xtermstream")}}.get(kind, WEB_EDIT_TESTS)


def browser_of(app):
    """(trình duyệt, kiểu trang) của một tên ứng dụng lab, hay None."""
    for name in BROWSERS:
        if app.startswith(name) and app[len(name):] in PAGE_KINDS:
            return name, app[len(name):]
    return None


def open_browser(name, url):
    path, _ = BROWSERS[name]
    if name == "safari":
        sh(["open", "-a", path, url])
        return
    # Cài bằng Homebrew cask có cờ quarantine: hộp thoại Gatekeeper "downloaded from the Internet" chặn lab.
    if sh(["xattr", "-dr", "com.apple.quarantine", path]).returncode:
        sh(["sudo", "-n", "xattr", "-dr", "com.apple.quarantine", path])
    if name in CHROMIUMS:
        # (Brave báo sai chỗ của cửa sổ cho trang — chống lấy dấu vân tay: cú click của bài lab trúng menu Apple, IME Lab 51062668266.)
        if name == "electron":
            sh(["open", "-na", path, "--args", "--user-data-dir=/tmp/l/electron-profile", url])
            return
        args = [f"--user-data-dir=/tmp/l/{name}-profile", "--no-first-run", "--no-default-browser-check",
                "--disable-features=Translate" + (",BraveBlockScreenFingerprinting" if name == "brave" else "")]
        if url == _FxSite.URL:
            args += [f"--remote-debugging-port={_FxSite.PORT}", "--remote-allow-origins=*"]
        sh(["open", "-na", path, "--args", *args, "--new-window", url])
        return
    profile = L / f"{name}-profile"
    profile.mkdir(parents=True, exist_ok=True)
    # (LibreWolf cũng báo sai chỗ của cửa sổ cho trang: 0 / 19 hàng `librewolfforms` của lượt 51420285231 click trúng menu Apple.)
    prefs = FIREFOX_PREFS | ({"privacy.resistFingerprinting": False} if name == "librewolf" else {})
    (profile / "user.js").write_text("".join(
        f"user_pref({json.dumps(k)}, {json.dumps(v)});\n" for k, v in prefs.items()))
    extra = ["--remote-debugging-port", str(_FxSite.BIDI_PORT)] if url == _FxSite.URL else []
    sh(["open", "-na", path, "--args", "-profile", str(profile), "-no-remote", "-new-instance", *extra, url])


def close_browser(name):
    if name == "safari":
        sh(["pkill", "-x", "Safari"])
        return
    sh(["pkill", "-f", f"{name}-profile"])
    for _ in range(50):                 # lượt kế tiếp mở lại cùng hồ sơ / cùng cổng điều khiển: chờ tiến trình cũ thoát hẳn
        if sh(["pgrep", "-f", f"{name}-profile"]).returncode:
            break
        time.sleep(0.1)
# Tài liệu mẫu công khai của chính Google (chỉ xem được: không phím nào gõ gì vào tài liệu của ai).
REAL_DOC = "https://docs.google.com/document/d/195j9eDD3ccgjQRttHhJPymLJUCOUjs-jmwTrekvdjFE/edit"


def measure_real_docs(app, name):
    """Lượt đo: trang Google Docs THẬT vừa tải — ô nhận chữ ẩn trả lời bộ gõ những gì (vùng chọn, chữ, chỗ con trỏ trên màn hình) trước và sau lần đầu con trỏ của tài liệu dời đi."""
    d, bid = "com.gtv.inputmethod.GTV", BROWSERS[name][1]
    configure("vni", "auto", proof="none")
    sh(["defaults", "write", d, "labRectProbe", "-bool", "true"])
    mark = log_mark()
    open_browser(name, REAL_DOC)
    time.sleep(25)
    dismiss_dialogs()
    if front() != bid:
        sh(["open", "-a", BROWSERS[name][0]])
        time.sleep(2)
    ensure_mode(bid, "vi")
    shot(f"{app}-loaded")
    for keys in ("d", "9", "a", "{RIGHT}", "d", "9", "{LEFT}", "a", "1"):
        drv(bid, keys, 60)
        time.sleep(0.7)
    shot(f"{app}-typed")
    lines = [x for x in log_since(mark).splitlines() if re.search(r"đo ô|đo vùng|phím |activateServer|deactivateServer|ô web|Docs", x)]
    sh(["defaults", "delete", d, "labRectProbe"])
    close_browser(name)
    print("\n".join(f"{app}: {x}" for x in lines[-120:]), flush=True)
    return [{"terminal": app, "style": "-", "test": "docsreal", "expect": None, "final": None, "log": lines}]


KILLS = []                              # các lần chính bài thử tắt tiến trình bộ gõ
FIELD_APP = L / "GTVField.app"
FIELD_ID = "com.gtv.lab.field"


def sh(cmd, timeout=60, check=False):
    r = subprocess.run(cmd, shell=isinstance(cmd, str), capture_output=True, text=True, timeout=timeout)
    if check and r.returncode:
        raise RuntimeError(f"{cmd}: {r.stderr.strip()}")
    return r


# LOAD=n: trong lúc gõ thử có n tiến trình ăn trọn CPU (người dùng 2026-12-23: "khi cpu cao hay máy lag thì gõ dấu lại không được").
BURNERS = []


def load_on():
    while len(BURNERS) < int(os.environ.get("LOAD", "0") or 0):
        BURNERS.append(subprocess.Popen(["/usr/bin/yes"], stdout=subprocess.DEVNULL))


def load_off():
    while BURNERS:
        BURNERS.pop().kill()


def front():
    asn = sh(["lsappinfo", "front"]).stdout.strip()
    out = sh(["lsappinfo", "info", "-only", "bundleid", asn]).stdout
    # (macOS 15, 26: "CFBundleIdentifier"="…"; macOS 27: bundleID="…", một bản chép vừa mở có khi kèm mấy dòng "bundle path=[ NULL ]" nữa.)
    m = re.search(r'(?:bundleID|CFBundleIdentifier)"?\s*=\s*"([^"]+)"', out, re.I)
    return m.group(1) if m else ""


def drv(bid, keys, ms=45, timeout=120):
    r = sh([DRV, bid, str(ms), keys], timeout=timeout)
    if r.returncode:
        raise RuntimeError(f"driver lỗi {r.returncode}: {r.stderr.strip() or r.stdout.strip()}")


def shot(name):
    p = OUT / "shots" / f"{name}.png"
    p.parent.mkdir(parents=True, exist_ok=True)
    sh(["screencapture", "-x", str(p)])
    return str(p.relative_to(OUT))


def current_source():
    return sh([str(L / "is"), "get"]).stdout.strip()


def ensure_mode(bid, target):
    """Đưa GTV về chế độ `target` ("vi"/"en"). LAB_SWITCH=hotkey: bấm ⌘⇧ như người dùng (mặc định);
    =tis: chọn input source bằng TISSelectInputSource từ tiến trình khác."""
    if os.environ.get("LAB_SWITCH", "hotkey") == "tis":
        drv(bid, "{IS:" + target + "}", 20)
        return
    for _ in range(3):
        if current_source().endswith("." + target):
            return
        drv(bid, "{TOGGLE}", 20)
        time.sleep(0.3)


def configure(method, style, delay=None, proof=None):
    """Đổi kiểu gõ / cách gõ trong terminal mà không tắt bộ gõ (bản Debug nghe com.gtv.lab.reload).
    `delay`: thời gian chờ (ms) trước khi gửi lần sửa của kiểu deferred (Ghostty); None = mặc định của GTV.
    `proof`: ép mức "trình duyệt Gecko này vừa có bằng chứng ô nuốt phím" (`GeckoSwallowProof`) cho bài này — "none" (bài
    {COLD}) / "recent"; None: theo GECKO_PROOF của lượt (recent / none), không đặt thì để bộ gõ tự nhớ như bản phát hành."""
    d = "com.gtv.inputmethod.GTV"
    sh(["defaults", "write", d, "method", "-int", "1" if method == "vni" else "0"])
    sh(["defaults", "write", d, "terminalStyle", "-string", style])
    proof = proof or os.environ.get("GECKO_PROOF")
    if proof in ("recent", "none"):
        sh(["defaults", "write", d, "labGeckoProof", "-string", proof])
    else:
        sh(["defaults", "delete", d, "labGeckoProof"])
    # MARKED_APPS: mã các ứng dụng bật thêm "Soạn từng từ" (cách người dùng tự bật trong menu bộ gõ) cho lượt này.
    sh(["defaults", "write", d, "markedApps", "-array", *TERMINAL_IDS, *os.environ.get("MARKED_APPS", "").split()])
    if delay is None:
        sh(["defaults", "delete", d, "deferDelayMs"])
    else:
        sh(["defaults", "write", d, "deferDelayMs", "-float", str(delay)])
    # (Chờ bộ gõ nói nó đã đổi: máy ảo bận thì lời báo từng tới sau phím đầu của bài — cả từ ấy gõ bằng kiểu của bài trước, IME Lab 51943074202.)
    mark = log_mark()
    sh(["notifyutil", "-p", "com.gtv.lab.reload"])
    end = time.time() + (5 if sh(["pgrep", "-x", "GTVInput"]).stdout.strip() else 0.4)
    while f"lab: nạp lại cài đặt, method={method}" not in log_since(mark) and time.time() < end:
        time.sleep(0.05)
    time.sleep(0.2)


KEY_LOG = L / "keys.log"
os.environ["DRIVER_KEYLOG"] = str(KEY_LOG)


def key_mark():
    return KEY_LOG.stat().st_size if KEY_LOG.exists() else 0


def timeline(web, mark):
    """Từ lúc bấm từng phím tới lúc chữ hiện: `keys` [ms, mã phím], `text` [ms, chữ của ô] — tính từ phím đầu của bài. Đối chiếu với chữ phải
    có sau từng phím bằng `muot.py` (máy phát triển): chữ chậm bao lâu, có lúc nào hiện chữ khác không."""
    if not KEY_LOG.exists():
        return None
    with open(KEY_LOG, encoding="utf-8") as f:
        f.seek(mark)
        keys = [(float(a), int(b)) for a, b in (l.split() for l in f if l.strip())]
    if not keys:
        return None
    start = keys[0][0]
    return {"keys": [[round((t - start) * 1000, 1), c] for t, c in keys][:200],
            "text": [[round(t - start * 1000, 1), v] for t, v in web.timeline if t >= start * 1000 - 5][:400]}


DIALOG_APPS = ("com.apple.UserNotificationCenter", "com.apple.UserNotificationCenterAgent")


def dismiss_dialogs():
    """Hộp thoại hệ thống (vd. iTerm2 xin quyền mạng nội bộ) chiếm phía trước: bấm Esc (= Không cho phép)."""
    for _ in range(5):
        if front() not in DIALOG_APPS:
            return
        sh([DRV, "-", "10", "{ESC}"])
        time.sleep(0.8)


def floating_dialog():
    """Hộp thoại xin quyền nổi trên cửa sổ đang gõ mà ứng dụng vẫn ở phía trước (macOS 26: "Python" xin quyền mạng nội bộ) — trang mất
    focus một nhịp. Tiến trình vẽ nó chỉ chạy khi có hộp thoại: tắt nó đi là hộp thoại mất. Trả về: vừa có một cái không."""
    return subprocess.run(["pkill", "-x", "UserNotificationCenter"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0


def open_terminal(key):
    bid, path = TERMINALS[key]
    dismiss_dialogs()
    if key == "vscodeterm":
        # Hồ sơ riêng, không tiện ích, không trang chào; terminal tích hợp mở bằng ⌃` sau khi cửa sổ lên.
        profile = L / "vscodeterm-profile"
        (profile / "User").mkdir(parents=True, exist_ok=True)
        (profile / "User" / "settings.json").write_text(json.dumps({
            "workbench.startupEditor": "none", "security.workspace.trust.enabled": False,
            "telemetry.telemetryLevel": "off", "update.mode": "none", "window.restoreWindows": "none",
            "workbench.tips.enabled": False, "extensions.ignoreRecommendations": True, "chat.commandCenter.enabled": False,
            "window.commandCenter": False, "workbench.secondarySideBar.defaultVisibility": "hidden",
            "terminal.integrated.enablePersistentSessions": False, "terminal.integrated.shellIntegration.enabled": False,
            "terminal.integrated.suggest.enabled": False, "terminal.integrated.stickyScroll.enabled": False,
            "terminal.integrated.initialHint": False,
        }))
        sh(["xattr", "-dr", "com.apple.quarantine", path])
        sh(["open", "-na", path, "--args", f"--user-data-dir={profile}", "--disable-extensions", "--skip-welcome",
            "--skip-release-notes", "--disable-workspace-trust", "--new-window", str(L / "fd")])
    else:
        sh(["open", "-a", path])
    for _ in range(150):
        if front() == bid:
            break
        time.sleep(0.1)
    else:
        raise RuntimeError(f"{key} không lên phía trước (front={front()})")
    time.sleep(3)          # đợi shell sẵn sàng
    if key == "rex":       # màn hình chào lần đầu: bấm Continue rồi mở cửa sổ terminal mới
        for _ in range(6):
            sh([DRV, bid, "10", "{RET}"]); time.sleep(0.6)
        sh([DRV, bid, "10", "{CMDN}"]); time.sleep(2.5)
        shot("rex-after-onboarding")
    if key == "orca":      # hồ sơ đã xong phần chào (ime-lab.yml đặt sẵn orca-data.json), chưa có dự án nào: mở terminal nổi
        time.sleep(12)     # (⌘⌥A — shell ở thư mục nhà, không cần dự án hay tài khoản)
        shot("orca-opened")
        dismiss_dialogs()
        sh([DRV, bid, "10", "{CMDOPTA}"]); time.sleep(5)
        shot("orca-floating-panel")
        sh([DRV, bid, "10", "{CMDT}"]); time.sleep(8)       # bảng nổi còn trống: "New Terminal ⌘T"
        shot("orca-floating-terminal")
    if key == "vscodeterm":
        time.sleep(12)
        shot("vscodeterm-opened")
        sh([DRV, bid, "10", "{CTRLBT}"]); time.sleep(6)
        shot("vscodeterm-terminal")
    if key == "muxy":      # cửa sổ dự án "No tabs": mở tab terminal
        sh([DRV, bid, "10", "{CMDT}"]); time.sleep(3)
        shot("muxy-after-new-tab")
    if key == "tern":
        tern_ready(120)
        shot("tern-ready")
    if key == "herdr":     # herdr-core đã cài sẵn (ime-lab.yml): cửa sổ chính + màn chào "Welcome to Herdr" (4 trang, nút
        time.sleep(2)      # mặc định Next / "Open a space") — lab 42066487046: phím của 5 bài đầu đi vào màn chào
        shot("herdr-opened")
        for _ in range(5):
            sh([DRV, bid, "10", "{RET}"]); time.sleep(0.8)
        shot("herdr-after-welcome")
        sh([DRV, bid, "10", "{CMDT}"]); time.sleep(3)
        shot("herdr-after-new-tab")
    dismiss_dialogs()
    if front() != bid and key != "vscodeterm":
        sh(["open", "-a", path])
        time.sleep(1)
    return bid


def tern_ready(limit=60):
    """Chờ Tern nhận phím thật: lần mở đầu trên máy ảo mất tới một phút mới vẽ xong, có hộp "Sign in with Stencil" (⎋ đóng; ⏎ là mở Safari) và hộp
    xin quyền mạng nội bộ của macOS; nó cũng có thể vừa thoát và được mở lại. Trả về số giây đã chờ; -1: không được."""
    bid, path = TERMINALS["tern"]
    start = time.time()
    n = 0
    while time.time() - start < limit:
        sh(["pkill", "-x", "Safari"])
        dismiss_dialogs()
        if front() != bid:
            sh(["open", "-a", path])
            time.sleep(3)
        n += 1
        ready = L / f"tern-ready-{int(start)}-{n}"
        try:
            sh([DRV, bid, "10", "{ESC}"])
            time.sleep(0.8)
            if n > 2:
                sh([DRV, bid, "15", "{CU}"])
            sh([DRV, bid, "20", f"echo ok >{ready}{{RET}}"])
        except Exception:  # noqa: BLE001
            time.sleep(2)
            continue
        for _ in range(12):
            time.sleep(0.25)
            if ready.exists():
                return round(time.time() - start, 1)
        time.sleep(2)
    return -1


def close_terminal(key):
    _, path = TERMINALS[key]
    sh(["pkill", "-f", f"{path}/Contents/MacOS/"])
    time.sleep(1.5)


GTV_LOG = pathlib.Path.home() / "Library/Logs/GTV-debug.log"


def log_mark():
    return GTV_LOG.stat().st_size if GTV_LOG.exists() else 0


def log_since(mark):
    if not GTV_LOG.exists():
        return ""
    with open(GTV_LOG, "rb") as f:
        f.seek(mark)
        return f.read().decode("utf-8", "replace")


def web_flash(mark):
    """Ô web kể từ `mark` (GTV-debug.log): số lần bộ gõ phải cho chữ đi nguyên văn rồi sửa lại sau (`raw_flash` — người dùng
    thấy "d9" nhảy thành "đ"), và các lần hỏi trang đồng bộ (số lần được / không, lần lâu nhất)."""
    lines = log_since(mark).splitlines()
    # Phím đưa ra để hỏi (`webCheckProbe`) rồi phải rút lại cũng là một con số hiện ra. Ô đã trống thật (`webCheckLost`) thì phím ấy, và các phím đi thẳng từ lúc sửa, là chữ của một tin mới: hiện đúng.
    flashes, checking, behind = 0, False, 0
    for l in lines:
        if "kiểm lại sau" in l: flashes, checking, behind = flashes + behind, True, 0
        elif "rút phím hỏi ra" in l: flashes, checking, behind = flashes + 1 + behind, False, 0
        elif "các phím vừa rồi là của một từ mới" in l: checking, behind = False, 0
        elif "tạm đi nguyên văn" in l:
            if checking: behind += 1
            else: flashes += 1
    out = {"raw_flash": flashes + behind}
    asked = [l for l in lines if "hỏi trang (đồng bộ)" in l]
    if asked:
        ms = [int(m.group(1)) for l in asked for m in [re.search(r"sau (\d+) ms", l)] if m]
        out["settle"] = {"ok": sum(") được sau" in l for l in asked), "fail": sum("không được" in l for l in asked),
                         "max_ms": max(ms) if ms else None}
        # Hai câu hỏi của một lần hỏi đồng bộ, đo riêng: chỗ con trỏ trên màn hình, rồi "ký tự ở điểm này" (câu Chromium phải
        # hỏi sang trang). Câu nào mất cỡ thời gian trang đang bận thì chính câu đó chờ trang.
        probes = [l.split(" hỏi đồng bộ: ", 1)[1][:160] for l in lines if " hỏi đồng bộ: " in l]
        both = [m for l in probes for m in [re.search(r"\) (\d+) µs; ký tự ở điểm=(-?\d+) (\d+) µs", l)] if m]
        if both:
            line_us = sorted(int(m.group(1)) for m in both)
            index_us = sorted(int(m.group(3)) for m in both)
            out["settle"]["line_us"] = [line_us[0], line_us[len(line_us) // 2], line_us[-1]]
            out["settle"]["index_us"] = [index_us[0], index_us[len(index_us) // 2], index_us[-1]]
            out["settle"]["index_values"] = sorted({int(m.group(2)) for m in both})[:8]
        out["settle"]["sample"] = probes[:3]
    out["anchored"] = sum("trang đã trả lời — vị trí chắc chắn" in l for l in lines)
    return out


def set_settle(on, probe=None):
    """Lượt đối chứng: bản Debug bỏ câu hỏi đồng bộ (`labNoSettle`) — bộ gõ gõ như trước khi có nó. `probe`: thứ tự hai câu hỏi
    ("index-first": hỏi "ký tự ở điểm này" trước, để đo riêng câu đó có chờ trang không)."""
    d = "com.gtv.inputmethod.GTV"
    if on:
        sh(["defaults", "delete", d, "labNoSettle"])
    else:
        sh(["defaults", "write", d, "labNoSettle", "-bool", "true"])
    if probe:
        sh(["defaults", "write", d, "labSettleProbe", "-string", probe])
    else:
        sh(["defaults", "delete", d, "labSettleProbe"])
    sh(["notifyutil", "-p", "com.gtv.lab.reload"])
    time.sleep(0.6)


def set_gecko_direct(on):
    """Lượt đối chứng: bản Debug cho ô web của Gecko đi đường gõ trực tiếp như trước (`labGeckoDirect`)."""
    d = "com.gtv.inputmethod.GTV"
    if on:
        sh(["defaults", "write", d, "labGeckoDirect", "-bool", "true"])
    else:
        sh(["defaults", "delete", d, "labGeckoDirect"])
    sh(["notifyutil", "-p", "com.gtv.lab.reload"])
    time.sleep(0.6)


def set_java_auto(on):
    """Bộ gõ tự nạp trợ thủ Java vào máy ảo đang chạy (`javaAutoHelper`, mặc định bật). Tắt cho app "swing": đường soạn từng
    từ khi máy ảo không có trợ thủ — cũng là lượt đối chứng của "swingattach"."""
    d = "com.gtv.inputmethod.GTV"
    if on:
        sh(["defaults", "delete", d, "javaAutoHelper"])
    else:
        sh(["defaults", "write", d, "javaAutoHelper", "-bool", "false"])
    sh(["notifyutil", "-p", "com.gtv.lab.reload"])
    time.sleep(0.6)


ORCA_NOTE_TESTS = [
    # Lỗi người dùng báo ở 1.14.2: ô web thường của Orca đang RỖNG (ô chat, TipTap), từ đầu tiên mà phím thứ hai đã là phím
    # dấu — bộ gõ coi ô rỗng là terminal, gửi ký tự xoá vào ô ("d9 đa3 ả8 ẳn").
    ("note-first-word", "d9a83ng ca61p tuye65t d9o61i", "đẳng cấp tuyệt đối"),
    ("note-vowel-first", "a1 d9i o6ng a61y", "á đi ông ấy"),
    ("note-plain-start", "xin chao d9a5i ho5c tie61ng Vie65t", "xin chao đại học tiếng Việt"),
]


def orca_plain_field():
    """Ô web thường của Orca: ghi chú Markdown mới trong bảng nổi (⌘⇧M — trình soạn TipTap, cùng loại với ô chat). Mỗi bài:
    mở một terminal mới (⌘T), gõ vài ký tự thường ở đó — bộ gõ có bằng chứng "ô không giữ chữ" — rồi mở ghi chú mới, rỗng,
    và gõ ngay: đúng tình huống người dùng báo (đang ở terminal, sang ô chat rỗng mà bộ gõ không được gắn lại). Đọc lại bằng
    ⌘A ⌘C (⌘S ở ghi chú chưa lưu mở hộp "Save as": lab 46404865242). Ô thường trong ứng dụng có terminal xterm.js không bao
    giờ được nhận ký tự xoá của kiểu gõ terminal."""
    bid = TERMINALS["orca"][0]
    utf8 = {**os.environ, "LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8"}
    rows = []
    for name, keys, expect in ORCA_NOTE_TESTS:
        r = {"terminal": "orcanote", "style": "-", "test": name, "expect": expect}
        try:
            dismiss_dialogs()
            configure("vni", "auto")
            ensure_mode(bid, "vi")
            drv(bid, "{CMDT}", 30)
            time.sleep(4)
            drv(bid, "echo ab", 80)
            time.sleep(0.8)
            drv(bid, "{CMDSHIFTM}", 30)
            time.sleep(5)
            mark = log_mark()
            drv(bid, keys, 60)
            time.sleep(1.2)
            r["shot"] = shot(f"orca-{name}")
            typed = log_since(mark)
            subprocess.run(["pbcopy"], input=b"", check=False)
            drv(bid, "{CMDA}{WAIT300}{CMDC}", 30)
            time.sleep(0.8)
            got = subprocess.run(["pbpaste"], capture_output=True, env=utf8, check=False).stdout.decode("utf-8", "replace")
            subprocess.run(["pbcopy"], input=PASTE, text=True, check=False)
            got = got.strip("\n")
            lines = [l for l in typed.splitlines() if " phím " in l]
            r.update({"final": got, "pass": got == expect, "ime_keys": len(lines),
                      "terminal_keys": sum("terminal trong ô web" in l for l in lines),
                      # Từ tạm đi nguyên văn vì ô chưa nói được nó là gì (rồi được sửa): chữ thô thoáng hiện trên trang.
                      "raw_first": typed.count("phím đi nguyên văn"),
                      "page_says_text": typed.count("có chữ sau con trỏ"),
                      "stale_proof": "không giữ: true" in typed})
            if "\x7f" in got:
                r["info"] = "có ký tự xoá trong ô"
            (OUT / "logs" / f"orca-{name}.log").write_text(typed)
        except Exception as e:  # noqa: BLE001
            r["error"] = str(e)
            shot(f"orca-{name}-error")
        rows.append(r)
        print(f"orcanote/{name}", json.dumps(r, ensure_ascii=False), flush=True)
    return rows


ORCA_NEWTERM_TESTS = [
    # Lỗi người dùng báo ở 1.14.3 (2026-12-01): gõ ở ô chat của Orca, ⌘A ⌫, rồi ⌘T mở tab terminal mới và gõ ngay — từ đầu
    # ra "dđaảng": bộ gõ còn coi ô là ô thường (Orca không gắn lại bộ gõ khi mở tab mới). (tên, ô trước, phím, mong)
    ("newterm-after-field-cleared", "clear", "d9a83ng ca61p tuye65t d9o61i", "đẳng cấp tuyệt đối"),
    ("newterm-after-field-content", "keep", "d9a83ng ca61p tuye65t d9o61i", "đẳng cấp tuyệt đối"),
    ("newterm-vowel-first", "clear", "a1 d9i o6ng a61y", "á đi ông ấy"),
    ("newterm-after-terminal", "terminal", "d9a5i ho5c d9i", "đại học đi"),
]


def orca_new_terminal():
    """Terminal mới của Orca (⌘T) ngay sau khi gõ ở một ô thường (ghi chú TipTap, cùng loại ô chat) hay ở một terminal khác:
    từ ĐẦU TIÊN gõ ở terminal mới phải ra đúng. Đọc lại dòng lệnh bằng cách thêm "echo " vào đầu dòng (⌃A), " > tệp" vào
    cuối (⌃E) ở chế độ tiếng Anh rồi ⏎."""
    bid = TERMINALS["orca"][0]
    rows = []
    for name, before, keys, expect in ORCA_NEWTERM_TESTS:
        r = {"terminal": "orcanewterm", "style": "-", "test": name, "expect": expect}
        out = L / f"orca-{name}.txt"
        try:
            out.unlink(missing_ok=True)
            dismiss_dialogs()
            configure("vni", "auto")
            ensure_mode(bid, "vi")
            if before == "terminal":
                drv(bid, "{CMDT}", 30)
                time.sleep(4)
                drv(bid, "echo ab{RET}", 80)
                time.sleep(1)
            else:
                drv(bid, "{CMDSHIFTM}", 30)
                time.sleep(5)
                drv(bid, "xin chao d9a5i ho5c", 60)
                time.sleep(0.6)
                if before == "clear":
                    drv(bid, "{CMDA}{WAIT300}{BS}", 30)
                    time.sleep(0.5)
            mark = log_mark()
            drv(bid, "{CMDT}", 30)
            time.sleep(4)
            drv(bid, keys, 60)
            time.sleep(0.8)
            r["shot"] = shot(f"orca-{name}")
            typed = log_since(mark)
            ensure_mode(bid, "en")
            drv(bid, "{CA}{WAIT300}echo {CE}{WAIT300} > " + str(out) + "{RET}", 40)
            time.sleep(1.5)
            got = out.read_text(encoding="utf-8", errors="replace").rstrip("\n") if out.exists() else None
            lines = [l for l in typed.splitlines() if " phím " in l]
            r.update({"final": got, "pass": got == expect, "ime_keys": len(lines),
                      "terminal_keys": sum("terminal trong ô web" in l for l in lines),
                      "attached": typed.count("activateServer")})
            (OUT / "logs" / f"orca-{name}.log").write_text(typed)
        except Exception as e:  # noqa: BLE001
            r["error"] = str(e)
            shot(f"orca-{name}-error")
        rows.append(r)
        print(f"orcanewterm/{name}", json.dumps(r, ensure_ascii=False), flush=True)
    ensure_mode(bid, "vi")
    return rows


RUSTCORD = "/Applications/RustCord.app"
RUSTCORD_ID = "dev.RustCord.RustCord"
# RustCord (winit 0.30 + egui 0.29, cửa sổ tự vẽ): người dùng báo 2026-12-07 — gõ "đẳng cấp" ở ô soạn tin ra "938 c" (chữ cái
# mất, phím dấu ra số). (tên, kiểu gõ, phím, mong đợi, ms giữa 2 phím)
RUSTCORD_TESTS = [
    ("vni-user", "vni", "d9a38ng ca61p", "đẳng cấp", 60),
    ("vni-words", "vni", "Vie65t Nam, d9a5i ho5c d9a38ng ", "Việt Nam, đại học đẳng ", 45),
    ("vni-fast", "vni", "Vie65t Nam, d9a5i ho5c d9a38ng ", "Việt Nam, đại học đẳng ", 12),
    ("vni-fast3", "vni", "d9a38ng ca61p tuye65t d9o61i ", "đẳng cấp tuyệt đối ", 3),
    ("telex-words", "telex", "Vieetj Nam, ddaij hocj ", "Việt Nam, đại học ", 45),
    ("telex-user", "telex", "ddawngr caaps tuyeetj ddoois", "đẳng cấp tuyệt đối", 45),
    ("vni-plain", "vni", "xin chao the gioi", "xin chao the gioi", 45),
    ("vni-punct", "vni", "d9a38ng, vie65t.", "đẳng, việt.", 45),
    ("vni-backspace", "vni", "tie61ng{BS}{BS}{BS}e65t ", "tiệt ", 45),
    ("vni-abbrev", "vni", "HD9 d9c ND9-CP Ba81c Ka5n i18n ", "HĐ đc NĐ-CP Bắc Kạn i18n ", 45),
    ("telex-abbrev", "telex", "HDD ddc keeper Kanj ", "HĐ đc keeper Kạn ", 45),
    ("vni-typo", "vni", "tie61nj{BS}g d9a38nv{BS}g hoi3{BS}c5 nhieu762 ", "tiếng đẳng học nhiều ", 45),
    ("telex-typo", "telex", "vieejtg{BS} nam hoafn{BS} tieesnk{BS}g ", "việt nam hòa tiếng ", 45),
    # Xoá hết từ đang soạn bằng ⌫ rồi gõ lại (chữ cuối của từ cũ không được nằm lại).
    ("vni-bs-retype", "vni", "xin ca{BS}{BS}vie65t ", "xin việt ", 45),
    ("vni-bs-space", "vni", "xin ca{BS}{BS} vie65t ", "xin  việt ", 45),
    # Phím tắt ngay sau từ đang soạn: từ được chốt lúc ⌘ / ⌥ được nhấn. Phím bổ trợ nhấn trước phím 400 ms — máy lab vẽ
    # RustCord rất chậm (không có GPU), và egui 0.29 bỏ ⌫ / mũi tên tới cùng khung hình với lần chốt (lab 47785162034: ⌘⌫ sau
    # 120 ms có lượt còn bị bỏ). (⌥⌫ sau một từ không dấu: egui chỉ coi chữ ASCII là chữ của từ — "việt" ⌥⌫ còn "vi".)
    ("vni-shortcut", "vni", "{MODLEAD:400}vie65t{CMDA}{BS}xyz ", "xyz ", 45),
    ("vni-optbs", "vni", "{MODLEAD:400}tie61ng viet{OPTBS}d9a38ng ca61p ", "tiếng đẳng cấp ", 45),
    ("vni-cmdbs", "vni", "{MODLEAD:400}tuye65t vo72i{CMDBS}d9a38ng ca61p ", "đẳng cấp ", 45),
    # Mũi tên / ⌫ sau khi ngừng gõ (từ được chốt sau 1 s; chờ thêm 1 s cho máy lab vẽ xong), và mũi tên khi không có từ nào
    # đang soạn.
    ("vni-arrow", "vni", "vie65t{WAIT2000}{LEFT}x ", "việx t", 45),
    ("vni-arrow-plain", "vni", "ab {WAIT600}{LEFT}x ", "abx  ", 45),
    ("vni-bs-idle", "vni", "xin vie65t{WAIT2000}{BS}{BS}a ", "xin via ", 45),
    # ⏎ gửi tin: từ đang soạn phải nằm trong tin đã gửi (xem ảnh chụp), ô soạn chỉ còn phần gõ sau đó. (Chờ 300 ms sau ⏎:
    # RustCord gửi cả những gì tới cùng khung hình với ⏎ — kể cả khi gõ không qua bộ gõ.)
    ("vni-enter-send", "vni", "d9a38ng ca61p{RET}{WAIT300}tuye65t d9o61i", "tuyệt đối", 45),
    # Click vào đầu ô soạn (x=449, y=668 trên màn hình 1024×768 của máy lab) rồi gõ tiếp ở đó: sau khi ngừng gõ hơn 1 s, và
    # ngay lúc từ còn đang soạn (click ở RustCord không tới bộ gõ; bản chưa sửa dựng lại từ cũ ở chỗ mới: "chaod9i xin chao").
    # (Phím đầu sau click cách phím kế tiếp 80 ms như tay người: trình gõ của lab gõ từng cặp phím cách nhau 2 ms, và trên
    # macOS 27 phím tới trong vòng 5 ms sau một phím có click xen trước thì không biết được nó bấm trước hay sau click.)
    ("click-idle", "vni", "xin chao{WAIT2000}{CLICK:449,668}{WAIT1000}d{WAIT80}9i ", "đi xin chao", 45),
    # (300 ms giữa chữ cuối và click: máy lab vẽ chậm tới mức click tới cùng khung hình với chữ cuối, egui xử lý click trước
    # chữ đó — lab 47788043247: "chaođi xin cha". Tay người không click được trong vòng một khung hình sau phím.)
    # (Chờ 1 s sau click: máy lab vẽ RustCord chậm tới mức hai phím đầu sau click được ứng dụng lấy ra cùng lúc dù gõ cách
    # nhau 80 ms — lab 47993096808 — và khi đó macOS 27 không cho biết phím thứ hai bấm trước hay sau click.)
    ("click-now", "vni", "xin chao{WAIT300}{CLICK:449,668}{WAIT1000}d{WAIT80}9i ", "đi xin chao", 45),
    # ⌥⌫ sau một từ CÓ DẤU (người dùng báo 2026-12-09: gõ "đẳng" rồi ⌥⌫ còn "đẳ"). egui 0.29 chỉ coi chữ ASCII là chữ của
    # từ; trên đường phím bộ gõ tự xoá cả từ bằng phím ⌫ thường (`KeyField.wordDelete`). ⌥ nhấn trước ⌫ 120 ms và còn giữ
    # 150 ms sau đó, như tay người: các phím ⌫ bộ gõ gửi tới ứng dụng lúc ⌥ còn đang giữ. Chữ gõ tiếp sau đó cho thấy ô
    # không còn gì của từ cũ (và phân biệt ô rỗng với lần đọc hỏng).
    ("optbs-user", "vni", "{MODLEAD:120}{MODTAIL:150}d9a38ng{WAIT300}{OPTBS}{WAIT300}ok", "ok", 60),
    ("optbs-sentence", "vni", "{MODLEAD:120}{MODTAIL:150}xin chao2 ca1c ba5n{WAIT200}{OPTBS}{WAIT200}{OPTBS}{WAIT200}to6i ",
     "xin chào tôi ", 45),
    ("optbs-telex", "telex", "{MODLEAD:120}{MODTAIL:150}tieesng Vieejt{WAIT200}{OPTBS}{WAIT200}Nam ", "tiếng Nam ", 45),
    # Dấu cách sau từ: xoá cả từ lẫn dấu cách, như ⌥⌫ sau "hello " ở chính ứng dụng này.
    ("optbs-space", "vni", "{MODLEAD:120}{MODTAIL:150}xin tie61ng {WAIT200}{OPTBS}{WAIT200}ok", "xin ok", 45),
    # ⌥ nhả ngay sau ⌫ (không giữ thêm), và hai lần ⌥⌫ liền nhau qua cả từ có dấu lẫn không dấu.
    ("optbs-quick", "vni", "{MODLEAD:60}xin d9a38ng ca61p{WAIT200}{OPTBS}{WAIT150}{OPTBS}{WAIT200}ok", "xin ok", 45),
    ("optbs-mixed", "vni", "{MODLEAD:120}{MODTAIL:150}hello d9a38ng world{WAIT200}{OPTBS}{WAIT200}{OPTBS}{WAIT200}{OPTBS}{WAIT200}ok",
     "ok", 45),
    # Gõ xong, ngừng 7 s (đọc lại câu) rồi mới ⌥⌫: trên macOS 27 bộ gõ thường thôi đọc nút chuột sau 5 s không gõ và phải
    # bỏ phần chữ đang theo dõi; ở RustCord nó đọc tiếp 30 s khi ô còn chữ đang soạn.
    ("optbs-pause", "vni", "{MODLEAD:120}{MODTAIL:150}xin d9a38ng{WAIT7000}{OPTBS}{WAIT300}ok", "xin ok", 45),
    # Hệ thống làm tiến trình bộ gõ khựng 100 ms giữa hai phím của một từ (máy người dùng, Serein 2026-12-09: "cần" ra
    # "ca62n"): việc đọc nút chuột có khoảng hở, trên macOS 27 bản cũ coi như có thể có click và bỏ từ đang gõ.
    # (Dừng 70 ms: quá ngưỡng 50 ms của việc đọc, mà hai phím hai bên vẫn cách nhau dưới 0,35 s trên máy lab — ở đó ứng
    # dụng lấy phím ra theo từng khung hình cách nhau cỡ 200 ms.)
    ("stall-mark", "vni", "xin ca{IMESTALL:70}62n ro{IMESTALL:70}62i ", "xin cần rồi ", 45),
    # Người dùng báo ở Serein 2026-12-09: "đẳng cấp23" — phím thanh huyền / hỏi sau "cấp" ra số. Đúng luật chính tả (âm tiết
    # kết thúc bằng c / ch / p / t chỉ nhận sắc và nặng; "đẳng" thì đổi được mọi thanh): bài này ghi lại luật đó.
    ("tone-stop-rule", "vni", "d9a38ng2 d9a38ng ca61p23 ", "đằng đẳng cấp23 ", 45),
    # Xoá con số gõ nhầm rồi gõ thanh hợp lệ: dấu vào đúng từ đứng trước con trỏ (bản 1.15.3: "đẳng cấp5 " — phiên gõ đã
    # thôi theo dõi từ ở con số bị từ chối, ô winit lại không đọc được). Cũng vậy sau khi xoá dấu cách.
    ("tone-retry", "vni", "d9a38ng ca61p23{BS}{BS}5 ", "đẳng cập ", 45),
    ("tone-retry-first", "vni", "ca61p2{WAIT300}{BS}{WAIT300}5 ok", "cập ok", 45),
    ("space-bs-tone", "vni", "xin tie61ng {BS}2 ", "xin tiềng ", 45),
    ("telex-space-bs-tone", "telex", "xin caaps {BS}j ", "xin cập ", 45),
    # Click dời con trỏ về đầu ô trong lúc ngừng tay: bộ gõ không còn biết chữ trước con trỏ — KHÔNG được tự xoá gì (⌥⌫ ở
    # đầu ô không xoá gì; "ok" nằm ở đầu ô).
    ("optbs-click", "vni", "{MODLEAD:120}{MODTAIL:150}xin d9a38ng{WAIT6000}{CLICK:449,668}{WAIT1500}{OPTBS}{WAIT300}ok",
     "okxin đẳng", 45),
]
# Bài chỉ đúng trên đường phím (bộ gõ có quyền gửi phím): không có quyền thì bộ gõ không xoá được gì ở ô winit — chỉ ghi lại.
RUSTCORD_KEYROUTE = {"optbs-user", "optbs-sentence", "optbs-telex", "optbs-space", "optbs-quick", "optbs-mixed",
                     "optbs-pause", "stall-mark", "tone-stop-rule", "tone-retry", "tone-retry-first", "space-bs-tone",
                     "telex-space-bs-tone"}
# Bài mà bộ gõ không được tự xoá cả từ lần nào (không biết chữ trước con trỏ).
RUSTCORD_NO_WORD_DELETE = {"optbs-click", "vni-optbs", "optbs-pasted", "optbs-pasted-sentence"}
# Chữ đặt vào bảng nhớ tạm trước bài (bài dán chữ bằng ⌘V).
RUSTCORD_CLIP = {"optbs-pasted": "đẳng", "optbs-pasted-sentence": "xin chào"}
# Chỉ ghi lại, không chấm: mũi tên bấm NGAY sau từ đang soạn — egui 0.29 bỏ phím đó một lần (từ vẫn được chốt đúng); ⌫ xoá
# hết từ đang soạn rồi mũi tên — chữ cuối của từ còn lại.
RUSTCORD_RECORD = {
    # Hai phím đầu sau click cách nhau 2 ms (nhịp của trình gõ, không phải tay người): chỉ ghi lại.
    "click-burst": ("vni", "xin chao{WAIT2000}{CLICK:449,668}{WAIT400}d9i ", "đi xin chao", 45),
    # ⏎ ngay sau một từ Telex phải trả lại phím đã gõ: xem ảnh chụp — tin gửi đi phải là "xin user".
    "telex-enter-restore": ("telex", "xin user{RET}{WAIT600}ok", "ok", 45),
    "vni-arrow-now": ("vni", "vie65t{LEFT}x ", "việx t", 45),
    # Đối chứng không qua bộ gõ: DÁN "đẳng" / "xin chào" rồi ⌥⌫ — luật của chính ứng dụng (egui 0.29: còn "đẳ" / "xin ch").
    # Bộ gõ không biết chữ dán vào nên để ứng dụng tự xử lý.
    "optbs-pasted": ("vni", "{MODLEAD:120}{MODTAIL:150}{CMDV}{WAIT600}{OPTBS}{WAIT300}", "đẳ", 45),
    "optbs-pasted-sentence": ("vni", "{MODLEAD:120}{MODTAIL:150}{CMDV}{WAIT600}{OPTBS}{WAIT300}", "xin ch", 45),
    # ⌥⌫ bấm sát ngay sau phím dấu (12 ms, ⌥ nhấn trước 4 ms): lần sửa của phím dấu có thể còn trên đường, hoặc máy lab
    # chậm tới mức bộ gõ để phím đi thẳng.
    "optbs-fast": ("vni", "{MODLEAD:4}xin d9a3{OPTBS}{WAIT300}ok ", "xin ok ", 12),
    # Click ngay trước ⌥⌫ (300 ms): nhịp của máy lab, chỉ ghi lại.
    "optbs-click-now": ("vni", "{MODLEAD:120}{MODTAIL:150}xin d9a38ng{WAIT400}{CLICK:449,668}{WAIT300}{OPTBS}{WAIT300}ok",
                        "okxin đẳng", 45),
    "vni-bs-all-now": ("vni", "xin ab{BS}{BS}{LEFT}{RIGHT}cd ", "xin cd ", 45),
}


def rustcord_read(bid):
    """Chữ đang có trong ô đang giữ focus của RustCord: ⌘A ⌘C rồi đọc bảng nhớ tạm."""
    utf8 = {**os.environ, "LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8"}
    subprocess.run(["pbcopy"], input=b"", check=False)
    drv(bid, "{CMDA}{WAIT300}{CMDC}", 30)
    time.sleep(0.7)
    got = subprocess.run(["pbpaste"], capture_output=True, env=utf8, check=False).stdout.decode("utf-8", "replace")
    subprocess.run(["pbcopy"], input=PASTE, text=True, check=False)
    return got


def run_rustcord(only=None, tag=None):
    """RustCord chạy --demo (Discord giả lập, không cần tài khoản): mở thẳng kênh #general, ô soạn tin tự nhận focus. Gõ từng
    bài rồi đọc lại ô bằng ⌘A ⌘C. Thêm một bài ở ô tìm của bảng chuyển nhanh (⌘K — ô một dòng). Không đổi chế độ Anh/Việt
    trong các bài này (việc đổi chế độ trên ảnh máy lab hiện tại vốn không ổn định, xem các bài `modes`)."""
    if not pathlib.Path(RUSTCORD).exists():
        raise RuntimeError("RustCord chưa cài")
    bid = RUSTCORD_ID
    label = "rustcord" + (f"-{tag}" if tag else "")
    sh(["pkill", "-x", "rustcord"])
    time.sleep(1)
    dismiss_dialogs()
    if not current_source().endswith(".vi"):       # (lượt trước để lại chế độ tiếng Anh: chọn lại trước khi mở ứng dụng)
        sh([str(L / "is"), "select", "com.gtv.inputmethod.GTV.vi"])
        time.sleep(1)
    sh(["open", "-na", RUSTCORD, "--args", "--demo"])
    for _ in range(300):
        if front() == bid:
            break
        time.sleep(0.1)
    else:
        raise RuntimeError(f"RustCord không lên phía trước (front={front()})")
    time.sleep(10)
    shot(f"{label}-opened")
    dismiss_dialogs()
    rows = []
    try:
        configure("vni", "auto")
        if not current_source().endswith(".vi"):
            raise RuntimeError(f"RustCord: bộ gõ không ở chế độ tiếng Việt lúc mở ({current_source()})")
        tests = RUSTCORD_TESTS + [(n, *t) for n, t in RUSTCORD_RECORD.items()]
        for name, method, keys, expect, ms in tests:
            if only and name not in only:
                continue
            r = {"terminal": label, "style": "-", "test": name, "expect": expect}
            try:
                dismiss_dialogs()
                configure(method, "auto")
                drv(bid, "{CMDA}{WAIT200}{BS}", 30)
                time.sleep(0.5)
                if name in RUSTCORD_CLIP:
                    subprocess.run(["pbcopy"], input=RUSTCORD_CLIP[name].encode("utf-8"), check=False,
                                   env={**os.environ, "LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8"})
                    time.sleep(0.3)
                mark = log_mark()
                drv(bid, keys, ms)
                time.sleep(1.2)
                r["shot"] = shot(f"{label}-{name}")
                typed = log_since(mark)
                got = rustcord_read(bid)
                lines = [l for l in typed.splitlines() if " phím " in l and "đo marked" not in l and "đường phím: " not in l]
                on_key_route = any("đường phím" in l for l in lines)
                record = name in RUSTCORD_RECORD or (name in RUSTCORD_KEYROUTE and not on_key_route)
                if record:
                    r.update({"control": True, "expect": None, "expect_final": expect})
                r.update({"final": got, "pass": got == expect, "ime_keys": len(lines),
                          # Số lần bộ gõ tự xoá cả từ ở ⌥⌫ (đường phím).
                          "word_deletes": typed.count("giữ ⌥⌫"),
                          "ime_handled": sum("bộ gõ xử lý" in l for l in lines),
                          "route": sorted({m.group(1) for l in lines for m in [re.search(r"\[([^\]]*)\]", l)] if m}),
                          # Bộ gõ bỏ từ đang soạn vì tưởng ô đã mất marked text (lỗi của 1.12 – 1.14.4 ở ô winit).
                          "marked_lost": typed.count("marked text đã mất"),
                          "idle_commits": typed.count("không gõ"), "modifier_commits": typed.count("phím bổ trợ được nhấn"),
                          "clicks_seen": typed.count("click: "), "click_commits": typed.count("có click / phím"),
                          # Đường phím (bộ gõ có quyền gửi phím): số lần gửi ⌫ + chữ, số lần hoãn vì ứng dụng chậm, phím của
                          # bộ gõ quay lại, độ trễ giao phím lớn nhất (ms), và số lần bộ gõ soạn từ (phải là 0 trên đường phím).
                          "key_posts": typed.count("đường phím: gửi"), "key_deferred": typed.count("hoãn (ứng dụng chậm)"),
                          "own_bs": typed.count("⌫ của bộ gõ tới"), "own_commits": typed.count("⌫ mang chữ tới"),
                          "lag_max": max([float(m) for m in re.findall(r"trễ ([0-9.]+) ms", typed)] or [0]),
                          "composed": sum("[soạn (marked)" in l for l in lines),
                          # Mỗi lần sửa: phím đầu của nó quay lại bộ gõ sau bao lâu kể từ lúc bộ gõ trả lời ứng dụng (ms),
                          # khoảng hở lớn nhất giữa hai phím liền nhau của nó (ms), số lần sửa có loạt phím tới rời rạc (ứng
                          # dụng kịp vẽ một khung hình giữa chừng), số phím của người dùng bộ gõ giữ lại.
                          "edit_waits": [float(m) for m in re.findall(r"lần sửa tới sau ([0-9.]+) ms", typed)],
                          "edit_gaps": [float(m) for m in re.findall(r"lần sửa tới sau [0-9.]+ ms, hở ([0-9.]+) ms", typed)],
                          "edits_split": typed.count("RỜI"), "keys_held": typed.count("giữ phím, sửa"),
                          "key_tap": sorted(set(re.findall(r"nấc (\w+)$", typed, re.M))),
                          "tap_demoted": typed.count("chuyển sang nấc"),
                          # Phím đi thẳng vì đã đủ số lần sửa cùng trên đường, lần gửi dài nhất (số phím ⌫), lần bộ gõ bị khựng
                          # mà không bỏ từ, lần bỏ phần chữ đang theo dõi.
                          "key_waits": typed.count("chờ phím đã gửi tới hết"),
                          "bs_max": max([int(m) for m in re.findall(r"gửi ⌫×(\d+)", typed)] or [0]),
                          "stalls_tolerated": typed.count("không coi là ngắt"),
                          "forgets": typed.count("bỏ phần chữ đang theo dõi")})
                if name in RUSTCORD_NO_WORD_DELETE and r["word_deletes"]:
                    r["pass"] = False
                    r["wrong_word_delete"] = r["word_deletes"]
                elif record:
                    r.pop("pass", None)
                (OUT / "logs" / f"{label}-{name}.log").write_text(typed)
            except Exception as e:  # noqa: BLE001
                r["error"] = str(e)
                shot(f"{label}-{name}-error")
            rows.append(r)
            print(f"{label}/{name}", json.dumps(r, ensure_ascii=False), flush=True)
        # Ô tìm của bảng chuyển nhanh (TextEdit một dòng của egui).
        if not only or "switcher" in only:
            r = {"terminal": label, "style": "-", "test": "switcher", "expect": "đẳng cấp"}
            try:
                configure("vni", "auto")
                drv(bid, "{CMDA}{WAIT200}{BS}{WAIT200}{CMDK}", 30)
                time.sleep(1.5)
                mark = log_mark()
                drv(bid, "d9a38ng ca61p", 60)
                time.sleep(1.0)
                r["shot"] = shot(f"{label}-switcher-typed")
                typed = log_since(mark)
                got = rustcord_read(bid)
                r.update({"final": got, "pass": got == "đẳng cấp"})
                (OUT / "logs" / f"{label}-switcher.log").write_text(typed)
                drv(bid, "{ESC}", 30)
                time.sleep(0.8)
            except Exception as e:  # noqa: BLE001
                r["error"] = str(e)
                shot(f"{label}-switcher-error")
            rows.append(r)
            print(f"{label}/switcher", json.dumps(r, ensure_ascii=False), flush=True)
    finally:
        sh(["pkill", "-x", "rustcord"])
        time.sleep(1)
    return rows


def ime_seen(mark, bid):
    """Số phím GTV thấy (và tự xử lý) ở ứng dụng `bid` kể từ `mark`: bài nào GTV không thấy phím nào là lỗi hạ
    tầng (phím đi vòng bộ gõ, sai chế độ…), không phải PASS/FAIL của GTV."""
    if not GTV_LOG.exists():
        return {"ime_keys": 0, "ime_handled": 0}
    with open(GTV_LOG, "rb") as f:
        f.seek(mark)
        new = f.read().decode("utf-8", "replace").splitlines()
    every = [l for l in new if " phím " in l and (bid is None or bid in l)]
    keys = [l for l in every if "chế độ E" not in l]
    r = {"ime_keys": len(keys), "ime_handled": sum("bộ gõ xử lý" in l for l in keys)}
    # (Bài thử không đổi được về Tiếng Việt: GTV nhận đủ phím, chỉ là đang ở E. Không phải ứng dụng "điếc".)
    if len(every) > len(keys): r["ime_keys_in_english"] = len(every) - len(keys)
    return r


def app_pid(key):
    _, path = TERMINALS[key]
    out = sh(["pgrep", "-f", f"{path}/Contents/MacOS/"]).stdout.split()
    return int(out[0]) if out else None


def type_keys(key, bid, keys, ms):
    """Gõ `keys`; {STOP} / {CONT}: tạm dừng / chạy tiếp tiến trình terminal (giả lập ứng dụng treo)."""
    for part in re.split(r"(\{STOP\}|\{CONT\})", keys):
        if part == "{STOP}":
            pid = app_pid(key)
            if pid:
                os.kill(pid, signal.SIGSTOP)
        elif part == "{CONT}":
            pid = app_pid(key)
            if pid:
                os.kill(pid, signal.SIGCONT)
        elif part:
            drv(bid, part, ms)


def delivery_stall(mark, ms):
    """Phím tới bộ gõ DỒN CỤC sau một quãng đứng: sau ít nhất 0,5 s không phím nào tới, ba trong bốn phím kế tiếp tới cách
    nhau dưới 60 % nhịp gõ của bài — trình gõ phím của lab vẫn bấm đều, còn trình duyệt (hay cả máy lab) đứng hình rồi nhận
    bù một lúc (IME Lab 50069126568 / 50069135202: Firefox đứng 1,4 s, 8–11 phím tới trong 60–150 ms). Bài như vậy không
    còn là bài "gõ ở nhịp thường". Trả về (quãng đứng tính bằng giây, số phím dồn) hay None."""
    times = [float(m.group(1)) for m in (re.match(r"(\d+\.\d+) sổ phím: ", l) for l in log_since(mark).splitlines()) if m]
    floor = max(0.012, 0.6 * (ms + 6) / 1000)
    for i in range(1, len(times) - 3):
        if times[i] - times[i - 1] < 0.5:
            continue
        gaps = [times[j + 1] - times[j] for j in range(i, min(i + 4, len(times) - 1))]
        if sum(g < floor for g in gaps) >= 3:
            burst = 1
            while i + burst < len(times) and times[i + burst] - times[i + burst - 1] < floor:
                burst += 1
            return round(times[i] - times[i - 1], 2), burst
    return None


def deliveries(mark):
    """"tới sau … ms" của các phím GTV nhận kể từ `mark` (GTV-debug.log, dòng sổ phím)."""
    if not GTV_LOG.exists():
        return []
    with open(GTV_LOG, "rb") as f:
        f.seek(mark)
        new = f.read().decode("utf-8", "replace").splitlines()
    out = []
    for l in new:
        m = re.search(r"sổ phím: (\S+?)[, ].*tới sau (-?[\d.]+) ms", l)
        if m:
            out.append(f"{m.group(1)}@{m.group(2)}")
    return out


def run_capture(key, bid, name, method, keys, expect, ms):
    dismiss_dialogs()
    log = L / f"{key}-{name}.jsonl"
    log.unlink(missing_ok=True)
    ensure_mode(bid, "en")
    drv(bid, f"python3 /tmp/l/c.py {log} legacy{{RET}}", 15)
    for _ in range(100):
        if log.exists() and "ready" in log.read_text():
            break
        time.sleep(0.1)
    else:
        raise RuntimeError("capture.py không chạy")
    ensure_mode(bid, "vi")
    if "-cap-" in name and key == "vscodeterm":
        drv(bid, "{CTRLBT}", 60)            # ⌃`: ẩn rồi hiện lại khung terminal, focus sang ô khác rồi về
        time.sleep(1.2)
        drv(bid, "{CTRLBT}", 60)
        time.sleep(1.5)
    mark = log_mark()
    type_keys(key, bid, keys, ms)
    time.sleep(0.6)
    seen = ime_seen(mark, bid)
    if "{STOP}" in keys:
        seen["deliveries"] = deliveries(mark)
    img = shot(f"{key}-{name}")
    source = current_source()
    ensure_mode(bid, "en")
    drv(bid, "{CQ}", 30)
    time.sleep(0.4)
    shutil.copy(log, OUT / "logs" / log.name)
    a = analyze(log)
    r = {"final": a["final"], "pass": a["final"] == expect, "chunks": a["chunks"], "edits": a["edits"],
         "edits_split": a["edits_split"], "escapes": a["escapes"], "raw": a["raw"], "shot": img, "source": source,
         **seen}
    if seen["ime_keys"] == 0:
        r["error"] = "GTV nhận đủ phím nhưng đang ở E: bài thử không đổi được chế độ (lỗi hạ tầng)" if seen.get("ime_keys_in_english") else "GTV không thấy phím nào (lỗi hạ tầng)"
    return r


def run_fish(key, bid, name, method, keys, expect, ms):
    dismiss_dialogs()
    out = L / f"{key}-{name}.txt"
    out.unlink(missing_ok=True)
    ensure_mode(bid, "en")
    drv(bid, f"cd /tmp/l/fd && fish -N -C \"bind ctrl-x 'commandline > {out}'\"{{RET}}", 15)
    time.sleep(3)
    ensure_mode(bid, "vi")
    mark = log_mark()
    drv(bid, keys, ms)
    time.sleep(0.8)
    seen = ime_seen(mark, bid)
    img = shot(f"{key}-{name}")
    source = current_source()
    drv(bid, "{CX}", 40)
    time.sleep(0.8)
    final = out.read_text().rstrip("\n") if out.exists() else None
    drv(bid, "{CU}", 30)
    ensure_mode(bid, "en")
    drv(bid, "exit{RET}", 30)
    time.sleep(0.8)
    r = {"final": final, "pass": final == expect, "shot": img, "source": source, **seen}
    if seen["ime_keys"] == 0:
        r["error"] = "GTV nhận đủ phím nhưng đang ở E: bài thử không đổi được chế độ (lỗi hạ tầng)" if seen.get("ime_keys_in_english") else "GTV không thấy phím nào (lỗi hạ tầng)"
    return r


def tern_probe(bid, rows):
    """Tern nhận chữ của bộ gõ kiểu gì, ở từng loại ô: mỗi phím số là một câu lệnh IMK (`InputController.labProbe`), mỗi lệnh một lượt riêng — lệnh nào
    làm nó treo thì biết ngay. Đọc thứ tới chương trình (capture.py: giao thức thường và kitty), dòng lệnh ở dấu nhắc zsh, tệp mở trong trình soạn."""
    d = "com.gtv.inputmethod.GTV"

    def probing(on):
        sh(["defaults", "write", d, "labProbe", "-bool", "true"] if on else ["defaults", "delete", d, "labProbe"])
        sh(["notifyutil", "-p", "com.gtv.lab.reload"])
        time.sleep(0.4)

    def row(name, act):
        r = {"terminal": "ternprobe", "style": "-", "test": name, "expect": None}
        probing(False)
        r["wait"] = tern_ready(60)
        if r["wait"] < 0:
            sh(["pkill", "-9", "-f", "Tern.app/Contents/MacOS/"])
            time.sleep(2)
            r["wait"] = tern_ready(90)
        mark = log_mark()
        try:
            r["final"] = act()
        except Exception as e:  # noqa: BLE001
            r["error"] = str(e)
        r["shot"] = shot(f"tern-probe-{name}")
        r["trace"] = [l[l.index("LAB"):][:260] for l in log_since(mark).splitlines() if "LAB" in l][:40]
        rows.append(r)
        print(f"ternprobe/{name}", json.dumps(r, ensure_ascii=False)[:2500], flush=True)

    configure("vni", "auto")
    ensure_mode(bid, "en")

    def raw(mode, keys):
        def act():
            log = L / f"tern-raw-{mode}.jsonl"
            log.unlink(missing_ok=True)
            drv(bid, f"python3 /tmp/l/c.py {log} {mode}{{RET}}", 20)
            for _ in range(80):
                if log.exists() and "ready" in log.read_text():
                    break
                time.sleep(0.1)
            probing(True)
            drv(bid, keys, 90, timeout=40)
            time.sleep(0.8)
            probing(False)
            drv(bid, "{CQ}", 30, timeout=20)
            time.sleep(0.6)
            return b"".join(bytes.fromhex(json.loads(l).get("hex", "")) for l in log.read_text().splitlines()).decode("utf-8", "replace")
        return act

    def shell(keys):
        def act():
            out = L / "tern-shell.txt"
            out.unlink(missing_ok=True)
            drv(bid, "echo ", 50)
            probing(True)
            drv(bid, keys, 90, timeout=40)
            time.sleep(0.6)
            probing(False)
            drv(bid, f" >{out}{{RET}}", 40, timeout=30)
            time.sleep(1.2)
            return out.read_text() if out.exists() else None
        return act

    def editor(keys):
        def act():
            f = L / f"tern-file-{int(time.time())}.txt"
            f.write_text("")
            drv(bid, f"/Applications/Tern.app/Contents/MacOS/tern open {f}{{RET}}", 30)
            time.sleep(4)
            shot("tern-probe-editor-open")
            probing(True)
            drv(bid, keys, 90, timeout=40)
            time.sleep(0.6)
            probing(False)
            drv(bid, "{CMDS}", 40)
            time.sleep(1.5)
            got = f.read_text()
            drv(bid, "{CMDT}", 40)           # bài sau cần một terminal
            time.sleep(2.5)
            return got
        return act

    if os.environ["TERNPROBE"] == "2":
        # Ký tự hai đơn vị UTF-16 mà shell coi là một chữ: chèn n chữ như thế rồi thay trọn lần chèn thì Tern cho xoá 2n ký tự — sửa được chữ gõ từ trước ⌫? (`labProbeSet` 2.)
        sh(["defaults", "write", d, "labProbeSet", "-int", "2"])
        for name, keys in (("letter", "ho12"), ("three", "tieu34"), ("plane14", "mu56"), ("emoji", "ho72"), ("after-bs", "hoc{BS}12"), ("after-left", "ho x{LEFT}{LEFT}12")):
            row(f"set2-raw-{name}", raw("legacy", keys))
            row(f"set2-kitty-{name}", raw("kitty", keys))
            row(f"set2-shell-{name}", shell(keys))
        sh(["defaults", "delete", d, "labProbeSet"])
        probing(False)
        return
    if os.environ["TERNPROBE"] == "3":
        # Dấu tổ hợp (U+0323) bám vào chữ đứng trước: thay lần chèn dấu ấy thì shell xoá cả cụm, tức cả chữ gõ từ trước ⌫?
        sh(["defaults", "write", d, "labProbeSet", "-int", "3"])
        for name, keys in (("one-key", "hoc{BS}6"), ("two-key", "hock{BS}7"), ("chain-key", "hock{BS}8"), ("one", "hoc{BS}12"), ("two", "hock{BS}45"), ("chain", "hock{BS}139"),
                           ("left", "hoc x{LEFT}{LEFT}7"), ("word", "d{BS}hoc{BS}6c x")):
            row(f"set3-raw-{name}", raw("legacy", keys))
            row(f"set3-shell-{name}", shell(keys))
        for name, keys in (("one-key", "hoc{BS}6"), ("two-key", "hock{BS}7")): row(f"set3-kitty-{name}", raw("kitty", keys))
        sh(["defaults", "delete", d, "labProbeSet"])
        probing(False)
        return
    # Lần chèn gần nhất còn nhớ gì sau ⌫, ←, và sau hai lần thay liền nhau (đọc `sel` ở phím kế tiếp trong trace).
    for name, keys in (("chunk-bs", "abc4{BS}d "), ("chunk-left", "abc4{LEFT}d "), ("last-twice", "abc33 d "), ("chunk-tail-twice", "abc455 d ")):
        row(f"raw-{name}", raw("legacy", keys))
    probing(False)
    tern_ready(60)
    shot("tern-probe-after")


TERN_VIM = [        # tệp có sẵn, phím gõ ở chế độ V, tệp phải thành
    ("vim-ciw", "mot hai ba", "wciwxin{ESC}", "mot xin ba"),
    ("vim-diw", "mot hai ba", "wdiw", "mot  ba"),
    ("vim-dap", "mot hai ba", "dap", ""),
    ("vim-yiw", "mot hai", "yiwA {ESC}p", "mot hai mot"),
    ("vim-append", "mot hai", "A cha2o ba5n nhe1{ESC}", "mot hai chào bạn nhé"),
    ("vim-append-late", "mot hai", "A chao2 viet65 nam{ESC}", "mot hai chào việt nam"),
    ("vim-open", "mot", "o xin cha2o{ESC}", "mot\n xin chào"),
]
TERN_EDITOR = [     # mỗi hàng một dòng của cùng một tệp mở trong khung soạn của Tern
    ("editor-words", "d9a38ng ca61p tuye65t", "đẳng cấp tuyệt"),
    ("editor-late", "chao2 viet65 toan2 doi9", "chào việt toàn đoi"),
    ("editor-bs", "cha2o {BS}1 ba5n{BS}n1 xin", "cháo bán xin"),
    ("editor-caps", "D9u1ng ro62i Vie65t Nam", "Đúng rồi Việt Nam"),
    ("editor-fast", "to6i d9i ho5c tie61ng vie65t", "tôi đi học tiếng việt"),
    ("editor-last", "xin cu5", "xin cụ"),
    ("editor-english", "install config user test", "install config user test"),
]


def tern_extra(bid, style):
    """Tern: lệnh vim gõ ở chế độ V không được bị đụng tới, chữ gõ trong vim đúng dấu; khung soạn tệp của chính Tern."""
    out = []
    configure("vni", style)
    for name, before, keys, want in TERN_VIM:
        r = {"terminal": "tern", "style": style, "test": name, "expect": want}
        try:
            r["wait"] = tern_ready(60)
            ensure_mode(bid, "en")
            f = L / f"tern-{name}.txt"
            f.write_text(before + "\n")
            drv(bid, f"/usr/bin/vim -u NONE -N -n {f}{{RET}}", 20)
            time.sleep(1.5)
            ensure_mode(bid, "vi")
            drv(bid, keys, 110)
            time.sleep(0.5)
            ensure_mode(bid, "en")
            shot(f"tern-{style}-{name}")
            drv(bid, ":wq{RET}", 40)
            time.sleep(0.8)
            r["final"] = f.read_text().rstrip("\n")
            r["pass"] = r["final"] == want
        except Exception as e:  # noqa: BLE001
            r["error"] = str(e)
        out.append(r)
        print(f"tern/{name}", json.dumps(r, ensure_ascii=False), flush=True)
    rows = [{"terminal": "tern", "style": style, "test": n, "expect": w} for n, _, w in TERN_EDITOR]
    try:
        tern_ready(60)
        ensure_mode(bid, "en")
        f = L / "tern-editor.txt"
        f.write_text("")
        drv(bid, f"/Applications/Tern.app/Contents/MacOS/tern open {f}{{RET}}", 30)
        time.sleep(5)
        shot("tern-editor-open")
        ensure_mode(bid, "vi")
        mark = log_mark()
        for name, keys, _ in TERN_EDITOR:
            drv(bid, keys, 25 if name.endswith("fast") else 110)
            time.sleep(0.5)
            drv(bid, "{RET}", 60)
        ensure_mode(bid, "en")
        shot("tern-editor-typed")
        drv(bid, "{CMDS}", 40)
        time.sleep(2)
        lines = f.read_text().split("\n")
        for r, line in zip(rows, lines + [""] * len(rows)):
            r["final"] = line
            r["pass"] = line == r["expect"]
        rows[0]["trace"] = [l[:200] for l in log_since(mark).splitlines() if "stencil" in l][:60]
    except Exception as e:  # noqa: BLE001
        for r in rows:
            r["error"] = str(e)
    for r in rows:
        print(f"tern/{r['test']}", json.dumps(r, ensure_ascii=False)[:900], flush=True)
    return out + rows


def probe_fields(key, bid):
    """Ô văn bản thường bên trong app terminal (thanh Find ⌘F, command palette): GTV-debug.log ghi thuộc tính
    marked text của từng ô (activateServer … attrs=[…]) để phân biệt với view terminal; chụp chữ gõ vào."""
    out = []
    for name, keys in [("find", "{CMDF}"), ("palette", "{CMDSP}")]:
        if key != "ghostty" and name == "palette":
            continue
        try:
            dismiss_dialogs()
            drv(bid, keys, 30)
            time.sleep(1.0)
            ensure_mode(bid, "vi")
            drv(bid, "Vie65t Nam ", 60)
            time.sleep(0.6)
            img = shot(f"{key}-field-{name}")
            ensure_mode(bid, "en")
            drv(bid, "{ESC}", 30)
            time.sleep(0.5)
            out.append({"terminal": key, "style": "-", "test": f"field-{name}", "expect": None, "final": "", "shot": img})
        except Exception as e:  # noqa: BLE001
            out.append({"terminal": key, "test": f"field-{name}", "error": str(e)})
    return out


def front_pid():
    asn = sh(["lsappinfo", "front"]).stdout.strip()
    out = sh(["lsappinfo", "info", "-only", "pid", asn]).stdout
    m = re.search(r"=\s*(\d+)", out)
    return int(m.group(1)) if m else None


def build_field_app():
    """Gói tools/lab/field.swift thành GTVField.app (cần bundle ID để `open -a` kích hoạt và driver kiểm tra phía trước)."""
    exe = FIELD_APP / "Contents/MacOS/field"
    exe.parent.mkdir(parents=True, exist_ok=True)
    sh(["swiftc", "-O", "-o", str(exe), str(HERE / "field.swift")], timeout=300, check=True)
    (FIELD_APP / "Contents/Info.plist").write_text(f"""<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>{FIELD_ID}</string>
<key>CFBundleExecutable</key><string>field</string>
<key>CFBundleName</key><string>GTVField</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
""")


# Ô tự vẽ của các bộ công cụ mà GTV sửa chữ thẳng được (`AppToolkit.Profile.direct`): không phím nào được soạn từng từ (gạch chân).
DIRECT_APPS = ("gtk", "gtkentry", "sdl3", "emacs", "tk")
SELF_DRAWN_APPS = ("sdl2", "sdl3", "tk", "gtk", "gtkentry", "emacs")


def self_drawn_app(app):
    """Lệnh chạy ứng dụng thử SDL 2 / SDL 3 / Tk / GTK 3 / Emacs (cài bằng Homebrew ở bước "Install SDL / Tk"); None nếu không có."""
    brew = pathlib.Path("/opt/homebrew/opt" if pathlib.Path("/opt/homebrew/opt").exists() else "/usr/local/opt")
    if app == "emacs":
        exe = pathlib.Path("/Applications/Emacs.app/Contents/MacOS/Emacs")
        return [str(exe), "-Q", "-l", str(HERE / "emacs_field.el")] if exe.exists() else None
    if app in ("gtk", "gtkentry"):
        for exe in sorted(pathlib.Path(brew.parent / "bin").glob("python3.1?"), reverse=True):
            if sh([str(exe), "-c", "import gi; gi.require_version('Gtk', '3.0'); from gi.repository import Gtk"]).returncode == 0:
                return [str(exe), str(HERE / "gtk_field.py")]
        return None
    if app == "tk":
        for exe in sorted(pathlib.Path(brew.parent / "bin").glob("python3.1?"), reverse=True):
            if sh([str(exe), "-c", "import tkinter"]).returncode == 0:
                return [str(exe), str(HERE / "tk_field.py")]
        return None
    exe = pathlib.Path(os.environ.get("LAB_BIN", "/tmp/l")) / f"{app}_field"
    keg = brew / app
    flags = ["-DUSE_SDL3", f"-I{keg}/include", "-lSDL3"] if app == "sdl3" else [f"-I{keg}/include/SDL2", "-lSDL2"]
    r = sh(["cc", "-O1", "-o", str(exe), str(HERE / "sdl_field.c"), f"-L{keg}/lib", *flags])
    print(app, r.stderr.strip()[-300:], sh(["otool", "-L", str(exe)]).stdout.strip().split("\n")[1:3], flush=True)
    return [str(exe)] if r.returncode == 0 else None


def find_java():
    """JDK 11+ (chạy thẳng file .java): các JDK có sẵn trên máy GitHub (JAVA_HOME_<bản>_<kiến trúc>), rồi java_home."""
    homes = sorted(((int(m.group(1)), v) for k, v in os.environ.items()
                    if (m := re.match(r"JAVA_HOME_(\d+)_", k)) and int(m.group(1)) >= 11), reverse=True)
    for _, home in homes:
        if pathlib.Path(home, "bin/java").exists():
            return str(pathlib.Path(home, "bin/java"))
    r = sh(["/usr/libexec/java_home", "-v", "11+"])
    if r.returncode == 0 and r.stdout.strip():
        return r.stdout.strip() + "/bin/java"
    return shutil.which("java")


def find_jbr():
    """JetBrains Runtime (bản SDK mới nhất, chạy thẳng file .java): AWT của nó nhận vùng thay chữ của bộ gõ — IntelliJ, Android
    Studio, ứng dụng Compose Desktop. Tải một lần vào /tmp/l/jbr."""
    home = L / "jbr"
    found = sorted(home.glob("*/Contents/Home/bin/java"))
    if found:
        return str(found[0])
    # API của GitHub giới hạn số lần gọi không kèm token theo địa chỉ IP (máy CI dùng chung IP: hay bị từ chối).
    auth = ["-H", f"Authorization: Bearer {os.environ['GH_TOKEN']}"] if os.environ.get("GH_TOKEN") else []
    r = sh(["curl", "-sfL", "--retry", "3", *auth,
            "https://api.github.com/repos/JetBrains/JetBrainsRuntime/releases/latest"], timeout=90)
    arch = "aarch64" if os.uname().machine == "arm64" else "x64"
    m = re.search(rf"https://cache-redirector\.jetbrains\.com/intellij-jbr/jbrsdk-[0-9.]+-osx-{arch}-b[0-9.]+\.tar\.gz", r.stdout)
    if not m:
        return None
    home.mkdir(parents=True, exist_ok=True)
    tar = home / "jbr.tar.gz"
    if sh(["curl", "-sfL", "--retry", "5", "--retry-all-errors", m.group(0), "-o", str(tar)], timeout=600).returncode:
        return None
    sh(["tar", "-xzf", str(tar), "-C", str(home)], timeout=300)
    tar.unlink(missing_ok=True)
    found = sorted(home.glob("*/Contents/Home/bin/java"))
    return str(found[0]) if found else None


def wait_file(p, timeout=20):
    for _ in range(int(timeout * 20)):
        if p.exists():
            return True
        time.sleep(0.05)
    return False


def read_text(p):
    for last in [False] * 40 + [True]:
        try:
            return p.read_text(encoding="utf-8")
        except FileNotFoundError:
            return None
        except UnicodeDecodeError:           # (hai lượt ghi của trang chồng lên nhau: đọc lại)
            if last: raise
            time.sleep(0.005)


def drive(bid, keys, ms, out_file):
    """Gõ `keys`. {FOCUS:<ô>} (app Swing): chuyển focus sang ô "title" / "area" bằng chương trình, không click."""
    parts = re.split(r"\{FOCUS:(\w+)\}", keys)
    for i, part in enumerate(parts):
        if i % 2:
            flag = pathlib.Path(str(out_file) + ".focus")
            flag.write_text(part)
            for _ in range(100):
                if not flag.exists():
                    break
                time.sleep(0.02)
            time.sleep(0.25)
        elif part:
            drv(bid, part, ms)


def ime_trace(mark):
    """Các dòng vòng đời bộ gõ (activate/deactivate/setValue/commitComposition) và phím kể từ `mark`, rút gọn."""
    if not GTV_LOG.exists():
        return []
    with open(GTV_LOG, "rb") as f:
        f.seek(mark)
        new = f.read().decode("utf-8", "replace").splitlines()
    keep = []
    for l in new:
        m = re.search(r"(activateServer|deactivateServer|setValue|commitComposition|phím \d+ '[^']*')[^:]*(: [^s]*)?", l)
        if m:
            keep.append(m.group(0)[:80])
    return keep[:40]


def used_underline(app, out_file, name):
    """Ô có vẽ gạch chân cho chữ đang gõ trong bài không — người dùng muốn không bao giờ có. Bộ gõ soạn từ bằng marked text của
    InputMethodKit kèm thuộc tính "không gạch chân"; ô vẽ gạch chân hay không là do nó nhận được gì:
    - Swing: InputMethodEvent có phần chữ chưa chốt mang INPUT_METHOD_HIGHLIGHT (hl=1) sau dòng "=== <bài>" — AWT của JDK gốc
      luôn gắn; JetBrains Runtime thì bộ gõ thay chữ trực tiếp, không có phần đang soạn.
    - Ô --blind: file <file>.marked (phần đang soạn tới ô là chuỗi thường hay có kiểu gạch chân nhìn thấy được)."""
    if app in ("blind", "chat", "field"):
        return "gạch chân" if pathlib.Path(str(out_file) + ".marked").exists() else ""
    if not app.startswith("swing"):
        return ""
    ev = pathlib.Path(str(out_file) + ".events")
    if not ev.exists():
        return ""
    lines = ev.read_text(encoding="utf-8", errors="replace").splitlines()
    try:
        start = max(i for i, l in enumerate(lines) if l == f"=== {name}")
    except ValueError:
        return ""
    for l in lines[start + 1:]:
        m = re.search(r"IM committed=(\d+) hl=(\d) text=(.*)$", l)
        if m and len(m.group(3)) > int(m.group(1)) and m.group(2) == "1":
            return l
    return ""


def append_events(out_file, line):
    with open(str(out_file) + ".events", "a", encoding="utf-8") as f:
        f.write(line + "\n")


def clear_field(out_file, web=None):
    """Xoá chữ trong ô thử qua file tín hiệu <file>.clear (trang web: lệnh "clear" của máy chủ thử)."""
    flag = pathlib.Path(str(out_file) + ".clear")
    if web:
        web.cmd = "clear"
    else:
        flag.write_text("1")
    for _ in range(600):            # máy ảo Intel: trình duyệt vừa mở có lúc đứng hơn 5 giây (lab 51106905086 bỏ cả loạt bài vì thế)
        if not flag.exists() and not (web and web.cmd) and read_text(out_file) == "" and (not isinstance(web, _Web) or web.done()):
            time.sleep(0.2)
            return
        time.sleep(0.05)
    raise RuntimeError(f"không xoá được ô (còn {read_text(out_file)!r})")


def late_attach(bid, web, raw):
    """Dựng lại cảnh WebKit gắn bộ gõ muộn (xem `LATE_FOCUS_TESTS`): ô mất focus, bộ gõ bị gỡ khỏi ô, rồi trang tự focus
    lại ô — và, nếu có `raw`, tự chèn nó mà không qua bộ gõ."""
    def sent(cmd):
        web.cmd = cmd
        for _ in range(60):
            if not web.cmd:
                break
            time.sleep(0.05)
        else:
            raise RuntimeError(f"trang không nhận lệnh {cmd!r}")
    sent("blur")
    time.sleep(0.3)
    drv(bid, "{RIGHT}", 30)             # một phím lúc không có ô soạn thảo nào: AppKit bỏ ngữ cảnh nhập của ô cũ
    time.sleep(0.3)
    sent("refocus" if raw is None else "raw:" + raw)
    time.sleep(0.15)


def reattach(web):
    """Bỏ focus khỏi ô rồi focus lại: trình duyệt rời / gắn lại bộ gõ — bộ gõ bắt đầu lại như ở một ô nó chưa từng gõ
    (người vừa mở trang, vừa bấm vào ô lần đầu). Dùng cho bài {COLD}, {BACK} ở trình duyệt Gecko và Chromium. (Tới 2026-12-23 nhân Chromium
    không gắn lại: từ đầu tiên của bài vẫn dựa vào dấu vết trong ô từ bài trước — bài đỗ mà chưa thử đúng cảnh của nó.)"""
    def sent(cmd):
        web.cmd = cmd
        for _ in range(80):
            if not web.cmd:
                return
            time.sleep(0.05)
        raise RuntimeError(f"trang không nhận lệnh {cmd!r}")
    if isinstance(web, _FxSite):
        sent("reattach")
        time.sleep(0.7)                     # vòng đọc của `_FxSite` thấy ô mất focus thì tự focus lại
    else:
        sent("blur")
        time.sleep(0.3)
        sent("refocus")
        time.sleep(0.3)


class _Web:
    """Máy chủ nhỏ cho trang thử trong Chrome: trang gửi nội dung ô (POST /t), lấy lệnh xoá (GET /cmd)."""
    PAGE = """<!doctype html><meta charset=utf-8><title>GTV Lab web</title>
<textarea id=t autofocus spellcheck=false autocomplete=off autocorrect=off
 style="width:640px;height:160px;font-size:18px"></textarea>
<script>
const q = new URLSearchParams(location.search);
const t = document.getElementById('t');
let value = () => t.value, clear = () => { t.value = ''; }, focus = () => t.focus();
// Chèn chữ như một phím đi thẳng vào trang, không qua bộ gõ (lệnh 'raw:' — xem `LATE_ATTACH_TESTS`).
let insertRaw = s => document.execCommand('insertText', false, s);
const TAB = Math.random().toString(36).slice(2), net = window.fetch.bind(window);
window.fetch = (to, o) => net(typeof to === 'string' && to[0] === '/' ? to + (to.includes('?') ? '&' : '?') + 'tab=' + TAB + '&v=' + (document.hidden ? 0 : 1) : to, o);
const send = () => { mark(); return fetch('/t', {method: 'POST', body: value()}); };
// Dòng thời gian của bài đang gõ: [lúc (ms từ 1970), chữ của ô] mỗi lần chữ đổi — `run.py` đối chiếu với lúc bấm từng phím.
let TL = [];
const mark = () => { const v = value(); if (!TL.length || TL[TL.length - 1][1] !== v) TL.push([Date.now(), v]); };
// ?slow=N: trang bận N ms ở mỗi phím (như VS Code / Zalo lúc nặng) — bộ đệm của Chromium chậm vài phím.
const slow = +(q.get('slow') || 0);
const box = 'width:640px;height:160px;font:18px monospace;border:1px solid #888;white-space:pre-wrap;outline:none';
let deferReady = false;
if (q.get('ec') === '2') {
  // ?ec=2: ô soạn EditContext kiểu khung chat của ứng dụng Claude (đọc mã của nó 02/01/2027): chữ gõ thẳng tới `beforeinput`, trang chặn lại, sửa mô hình của nó rồi TỰ ghi lại EditContext. Phím được xử lý muộn hơn 16 ms kể
  // từ lúc bấm (&slow=20) thì việc ghi ấy dời sang requestAnimationFrame. Không có khung hình nào (&still=5000: cửa sổ bị che, màn hình tắt mà vẫn điều khiển từ xa, trang vẽ quá nặng) thì trình duyệt không hề biết ô đã nhận
  // chữ: nhìn từ bộ gõ nó y hệt một terminal nuốt phím, mà trang vẫn trả lời mọi câu hỏi đồng bộ.
  const wrap = document.createElement('div'), e = document.createElement('div'), p = document.createElement('p'), bar = document.createElement('div');
  wrap.style.position = 'relative'; p.style.margin = 0; e.style = box + ';caret-color:transparent;caret-animation:manual'; e.tabIndex = 0; e.contentEditable = 'true'; e.spellcheck = false;
  bar.style = 'position:absolute;left:0;top:0;width:1px;height:21px;background:currentColor;pointer-events:none;will-change:transform';
  e.append(p); wrap.append(e, bar); t.replaceWith(wrap);
  const ec = new EditContext();
  e.editContext = ec;
  let text = '', a = 0, b = 0, raf = 0;
  const paint = () => {
    still ? clearTimeout(raf) : cancelAnimationFrame(raf); raf = 0;
    if (!text) p.innerHTML = '<br>'; else if (p.textContent !== text) p.textContent = text;
    const node = text ? p.firstChild : p, at = document.createRange();
    at.setStart(node, text ? b : 0); at.collapse(true);
    if (document.activeElement === e) getSelection().setBaseAndExtent(node, text ? a : 0, node, text ? b : 0);
    const r = at.getClientRects()[0] || p.getBoundingClientRect(), o = wrap.getBoundingClientRect();
    bar.style.transform = `translate(${r.left - o.left}px, ${r.top - o.top}px)`;
    if (ec.text !== text) ec.updateText(0, ec.text.length, text);
    if (ec.selectionStart !== a || ec.selectionEnd !== b) ec.updateSelection(a, b);
    ec.updateControlBounds(e.getBoundingClientRect()); ec.updateSelectionBounds(new DOMRect(r.left, r.top, 0, r.height || 21));
    send();
  };
  let pressed = 0;              // lúc phím đang xử lý được bấm
  // &next=1: khung hình chỉ tới cùng phím kế tiếp, trình duyệt luôn được báo chậm đúng một phím (nhật ký của người dùng, 01/01/2027).
  const next = q.get('next'), still = next ? 5000 : +(q.get('still') || 0), frame = still ? f => setTimeout(f, still) : f => requestAnimationFrame(f);
  const soon = () => performance.now() - pressed < 16 ? paint() : raf || (raf = frame(paint));
  const put = s => { const i = Math.min(a, b); text = text.slice(0, i) + s + text.slice(Math.max(a, b)); a = b = i + s.length; };
  const back = n => { if (a === b) a = Math.max(0, n); const i = Math.min(a, b); text = text.slice(0, i) + text.slice(Math.max(a, b)); a = b = i; };
  const word = (i, d) => { while (i > 0 && i <= text.length && text[d < 0 ? i - 1 : i] === ' ') i += d; while (i > 0 && i < text.length + (d < 0) && text[d < 0 ? i - 1 : i] !== ' ' && (d < 0 || i < text.length)) i += d; return i; };
  e.addEventListener('beforeinput', ev => {
    if (ev.inputType.includes('Composition')) return;
    ev.preventDefault();
    if (ev.inputType === 'insertText' && ev.data) put(ev.data); else if (ev.inputType === 'deleteContentBackward') back(a - 1); else return;
    soon();
  });
  ec.addEventListener('textupdate', ev => {
    text = text.slice(0, ev.updateRangeStart) + ev.text + text.slice(ev.updateRangeEnd);
    [a, b] = [ev.selectionStart, ev.selectionEnd];
    soon();
  });
  e.addEventListener('keydown', ev => {
    if (next && raf) paint();
    pressed = ev.timeStamp;
    if (slow) { const end = performance.now() + slow; while (performance.now() < end) {} }
    if (ev.keyCode === 229) { if (raf) paint(); return; }           // (phím của bộ gõ: ghi cho xong phần còn nợ trước đã)
    if (ev.key === 'Backspace') back(ev.metaKey ? 0 : ev.altKey ? word(a, -1) : a - 1);
    else if (ev.key === 'Enter') put('\\n');
    else if (ev.key === 'ArrowLeft' || ev.key === 'ArrowRight') {
      const d = ev.key === 'ArrowLeft' ? -1 : 1, to = ev.metaKey ? (d < 0 ? 0 : text.length) : ev.altKey ? word(b, d) : a !== b && !ev.shiftKey ? (d < 0 ? Math.min(a, b) : Math.max(a, b)) : Math.max(0, Math.min(text.length, b + d));
      b = to; if (!ev.shiftKey) a = b;
    } else if (ev.key === 'a' && ev.metaKey) [a, b] = [0, text.length];
    else return;
    ev.preventDefault();
    soon();
  });
  window.gtvState = () => ({text, caret: b});
  value = () => text;
  clear = () => { text = ''; a = b = 0; paint(); };
  focus = () => { if (document.activeElement !== e) { e.focus(); paint(); } };
  insertRaw = s => { put(s); paint(); };
} else if (q.get('ec')) {
  // ?ec=1: ô dùng EditContext như VS Code (từ 1.101): trang tự giữ chữ + con trỏ, tự xử lý ⌫ / ⌥⌫ / ⌘⌫ / ⏎ ở keydown, rồi
  // đặt lại chữ và vùng chọn của EditContext theo mô hình. Chromium chỉ báo lại cho phía trình duyệt khi vùng chọn đổi:
  // lần thay cùng độ dài của bộ gõ (phím dấu) để bộ đệm giữ chữ cũ.
  const e = document.createElement('div');
  e.tabIndex = 0; e.style = box;
  t.replaceWith(e);
  const ec = new EditContext();
  e.editContext = ec;
  let text = '', caret = 0;
  const sync = () => {
    ec.updateText(0, ec.text.length, text);
    ec.updateSelection(caret, caret);
    e.textContent = text;
    send();
  };
  ec.addEventListener('textupdate', ev => {
    text = text.slice(0, ev.updateRangeStart) + ev.text + text.slice(ev.updateRangeEnd);
    caret = ev.selectionStart;
    setTimeout(sync, 0);
  });
  window.gtvState = () => ({text, caret});
  e.addEventListener('keydown', ev => {
    let i = caret;
    if (ev.key === 'Backspace' && ev.altKey) {
      while (i > 0 && text[i - 1] === ' ') i--;
      while (i > 0 && text[i - 1] !== ' ' && text[i - 1] !== '\\n') i--;
      text = text.slice(0, i) + text.slice(caret); caret = i;
    } else if (ev.key === 'Backspace' && ev.metaKey) {
      while (i > 0 && text[i - 1] !== '\\n') i--;
      text = text.slice(0, i) + text.slice(caret); caret = i;
    } else if (ev.key === 'Backspace') {
      if (caret > 0) { text = text.slice(0, caret - 1) + text.slice(caret); caret--; }
    } else if (ev.key === 'Enter') {
      text = text.slice(0, caret) + '\\n' + text.slice(caret); caret++;
    } else if (ev.key === 'ArrowLeft') {
      if (caret > 0) caret--;
    } else if (ev.key === 'ArrowRight') {
      if (caret < text.length) caret++;
    } else {
      return;
    }
    ev.preventDefault();
    sync();
  });
  value = () => text;
  clear = () => { text = ''; caret = 0; sync(); };
  focus = () => e.focus();
} else if (q.get('slate')) {
  // ?slate=1: ô soạn thảo Slate thật (React + slate-react), như ô soạn tin của Discord. Ô rỗng của Slate giữ một ký tự
  // không hiện gì (U+FEFF) trong trang; chữ đầu tiên gõ vào thay chỗ nó.
  deferReady = true;
  const host = document.createElement('div');
  host.style = box;
  t.replaceWith(host);
  let editor = null;
  const load = src => new Promise((ok, bad) => {
    const s = document.createElement('script');
    s.src = src; s.onload = ok; s.onerror = bad;
    document.head.appendChild(s);
  });
  value = () => editor ? editor.children.map(n => Slate.Node.string(n)).join('\\n') : '';
  clear = () => {
    if (!editor) return;
    Slate.Transforms.select(editor, {anchor: Slate.Editor.start(editor, []), focus: Slate.Editor.end(editor, [])});
    Slate.Transforms.delete(editor);
  };
  focus = () => { if (editor) { try { SlateReact.ReactEditor.focus(editor); } catch (e) {} } };
  insertRaw = s => {
    if (!editor) return;
    Slate.Transforms.select(editor, Slate.Editor.end(editor, []));
    Slate.Transforms.insertText(editor, s);
  };
  (async () => {
    await load('https://unpkg.com/react@18.3.1/umd/react.production.min.js');
    await load('https://unpkg.com/react-dom@18.3.1/umd/react-dom.production.min.js');
    await load('https://unpkg.com/slate@0.103.0/dist/slate.js');
    await load('https://unpkg.com/slate-react@0.102.0/dist/slate-react.js');
    if (slow) document.addEventListener('keydown', () => { const t0 = performance.now() + slow; while (performance.now() < t0) {} }, true);
    editor = SlateReact.withReact(Slate.createEditor());
    const app = React.createElement(SlateReact.Slate,
      {editor, initialValue: [{type: 'paragraph', children: [{text: ''}]}], onChange: send},
      React.createElement(SlateReact.Editable, {spellCheck: false, style: {minHeight: '140px', outline: 'none'}}));
    ReactDOM.createRoot(host).render(app);
    setTimeout(() => { focus(); fetch('/ready', {method: 'POST', body: '1'}); }, 600);
  })().catch(err => { document.title = 'slate: ' + err; });
} else if (q.get('ed')) {
  // ?ed=<tên>: trình soạn thật, tự giữ mô hình riêng của chữ — chữ bộ gõ đưa vào đi qua mã của nó chứ không phải của trình duyệt. lexical (Messenger, Facebook), pm
  // (ProseMirror: ChatGPT, Claude, Notion…), quill (Slack cũ, Zalo web…), cm (CodeMirror 6: GitHub, Replit…), draft (Draft.js: X).
  deferReady = true;
  const host = document.createElement('div'), kind = q.get('ed');
  host.style = box;
  t.replaceWith(host);
  const css = document.createElement('style');
  css.textContent = '#ed,#ed [contenteditable]{outline:none;min-height:140px;margin:0} #ed p{margin:0}';
  document.head.appendChild(css);
  host.id = 'ed';
  const load = src => new Promise((ok, bad) => {
    const s = document.createElement('script');
    s.src = src; s.onload = ok; s.onerror = bad;
    document.head.appendChild(s);
  });
  const CDN = 'https://cdn.jsdelivr.net/npm/';
  let read = () => '', wipe = () => {}, take = () => {};
  value = () => read().replace(/\\n$/, '');
  clear = () => wipe();
  focus = () => take();
  const made = {
    lexical: async () => {
      const L = await import('https://esm.sh/lexical@0.17.1');
      const {registerRichText} = await import('https://esm.sh/@lexical/rich-text@0.17.1?deps=lexical@0.17.1');
      const ed = L.createEditor({namespace: 'lab', onError: e => { document.title = 'lexical: ' + e; }});
      host.contentEditable = 'true';
      ed.setRootElement(host);
      registerRichText(ed);
      ed.update(() => { const p = L.$createParagraphNode(); L.$getRoot().clear().append(p); p.select(); });
      ed.registerUpdateListener(() => send());
      read = () => ed.getEditorState().read(() => L.$getRoot().getTextContent());
      // (discrete: áp dụng ngay — không thì `clear(); send();` gửi chữ cũ sau chữ mới.)
      wipe = () => ed.update(() => { const p = L.$createParagraphNode(); L.$getRoot().clear().append(p); p.select(); }, {discrete: true});
      take = () => { if (document.activeElement !== host) ed.focus(); };
    },
    pm: async () => {
      const S = await import('https://esm.sh/prosemirror-state@1.4.3'), V = await import('https://esm.sh/prosemirror-view@1.33.8');
      const B = await import('https://esm.sh/prosemirror-schema-basic@1.2.3'), K = await import('https://esm.sh/prosemirror-keymap@1.2.2');
      const C = await import('https://esm.sh/prosemirror-commands@1.5.2');
      const view = new V.EditorView(host, {state: S.EditorState.create({schema: B.schema, plugins: [K.keymap(C.baseKeymap)]}),
        dispatchTransaction(tr) { view.updateState(view.state.apply(tr)); send(); }});
      read = () => view.state.doc.textBetween(0, view.state.doc.content.size, '\\n');
      wipe = () => view.dispatch(view.state.tr.delete(0, view.state.doc.content.size));
      take = () => { if (!view.hasFocus()) view.focus(); };
    },
    // TipTap: ô soạn tin của ứng dụng Claude.
    tiptap: async () => {
      const at = 'https://esm.sh/@tiptap/', T = await import(at + 'core@2.11.5'), S = await import(at + 'starter-kit@2.11.5'), P = await import(at + 'extension-placeholder@2.11.5');
      const ed = new T.Editor({element: host, extensions: [S.default, P.default.configure({placeholder: 'Reply...'})], content: '', onUpdate: () => send()});
      read = () => ed.getText({blockSeparator: '\\n'});
      wipe = () => ed.commands.clearContent(true);
      take = () => { if (!ed.isFocused) ed.commands.focus('end'); };
    },
    quill: async () => {
      await load('https://cdn.jsdelivr.net/npm/quill@2.0.2/dist/quill.js');
      const ed = new Quill(host, {modules: {toolbar: false}});
      ed.on('text-change', () => send());
      read = () => ed.getText();
      wipe = () => ed.setText('', 'api');
      take = () => { if (!ed.hasFocus()) ed.focus(); };
    },
    cm: async () => {
      const {EditorView, minimalSetup} = await import('https://esm.sh/codemirror@6.0.1');
      const view = new EditorView({parent: host, extensions: [minimalSetup, EditorView.updateListener.of(u => { if (u.docChanged) send(); })]});
      read = () => view.state.doc.toString();
      wipe = () => view.dispatch({changes: {from: 0, to: view.state.doc.length}});
      take = () => { if (!view.hasFocus) view.focus(); };
    },
    draft: async () => {
      await load('https://unpkg.com/react@16.14.0/umd/react.production.min.js');
      await load('https://unpkg.com/react-dom@16.14.0/umd/react-dom.production.min.js');
      await load('https://unpkg.com/immutable@3.8.2/dist/immutable.min.js');
      await load('https://unpkg.com/draft-js@0.11.7/dist/Draft.min.js');
      let state = Draft.EditorState.createEmpty(), set = null, ref = null;
      const App = () => {
        const [s, put] = React.useState(state);
        set = v => { state = v; put(v); send(); };
        return React.createElement(Draft.Editor, {editorState: s, onChange: set, ref: r => { ref = r; }});
      };
      ReactDOM.render(React.createElement(App), host);
      read = () => state.getCurrentContent().getPlainText('\\n');
      wipe = () => { set(Draft.EditorState.moveFocusToEnd(Draft.EditorState.createEmpty())); };
      take = () => { if (!host.contains(document.activeElement) && ref) ref.focus(); };
    },
    cke5: async () => {
      await load(CDN + '@ckeditor/ckeditor5-build-classic@44.3.0/build/ckeditor.js');
      const ed = await ClassicEditor.create(host, {licenseKey: 'GPL'});
      ed.model.document.on('change:data', () => send());
      const plain = e => e.is('$text') ? e.data : e.is('element', 'softBreak') ? '\\n' : [...e.getChildren()].map(plain).join('');
      read = () => [...ed.model.document.getRoot().getChildren()].map(plain).join('\\n');
      wipe = () => ed.setData('');
      take = () => { if (!ed.editing.view.document.isFocused) ed.editing.view.focus(); };
    },
    cke4: async () => {
      window.CKEDITOR_BASEPATH = CDN + 'ckeditor4@4.22.1/';
      await load(CDN + 'ckeditor4@4.22.1/ckeditor.js');
      const ed = CKEDITOR.replace(host, {height: 160, versionCheck: false, removePlugins: 'elementspath,resize,magicline,autogrow', toolbar: [['Bold']]});
      await new Promise(ok => ed.on('instanceReady', ok));
      const body = () => ed.document.getBody().$;
      ed.document.$.addEventListener('input', () => send());
      ed.on('change', () => send());
      read = () => body().innerText.replace(/\\u200b/g, '').replace(/\\u00a0/g, ' ');
      wipe = () => { body().innerHTML = '<p><br></p>'; const rg = ed.createRange(); rg.moveToElementEditStart(ed.editable()); rg.select(); };
      take = () => { if (!ed.focusManager.hasFocus) ed.focus(); };
    },
    tiny: async () => {
      await load(CDN + 'tinymce@7.6.1/tinymce.min.js');
      const [ed] = await tinymce.init({target: host, license_key: 'gpl', base_url: CDN + 'tinymce@7.6.1', suffix: '.min', menubar: false, toolbar: false, statusbar: false, promotion: false, height: 200});
      ed.getDoc().addEventListener('input', () => send());
      ed.on('change keyup SetContent', () => send());
      read = () => ed.getBody().innerText.replace(/[\\u200b\\ufeff]/g, '').replace(/\\u00a0/g, ' ');
      wipe = () => ed.setContent('');
      take = () => { if (!ed.hasFocus()) ed.focus(); };
    },
    ace: async () => {
      await load(CDN + 'ace-builds@1.36.5/src-min-noconflict/ace.js');
      const ed = ace.edit(host, {showGutter: false, useWorker: false, fontSize: 18, showPrintMargin: false});
      ed.session.on('change', () => setTimeout(send, 0));
      read = () => ed.getValue();
      wipe = () => ed.setValue('', 1);
      take = () => { if (!ed.isFocused()) ed.focus(); };
    },
    cm5: async () => {
      const link = document.createElement('link'); link.rel = 'stylesheet'; link.href = CDN + 'codemirror@5.65.18/lib/codemirror.css'; document.head.appendChild(link);
      await load(CDN + 'codemirror@5.65.18/lib/codemirror.js');
      const ed = CodeMirror(host, {value: '', lineWrapping: true});
      ed.on('change', () => send());
      read = () => ed.getValue();
      wipe = () => ed.setValue('');
      take = () => { if (!ed.hasFocus()) ed.focus(); };
    },
    trix: async () => {
      await load(CDN + 'trix@2.1.12/dist/trix.umd.min.js');
      const e = document.createElement('trix-editor'); e.style = 'display:block;min-height:140px;outline:none'; host.appendChild(e);
      await new Promise(ok => { if (e.editor) ok(); else e.addEventListener('trix-initialize', ok, {once: true}); });
      e.addEventListener('trix-change', () => send());
      read = () => e.editor.getDocument().toString();
      wipe = () => { e.editor.loadHTML(''); e.editor.setSelectedRange([0, 0]); };
      take = () => { if (document.activeElement !== e) e.focus(); };
    },
    editorjs: async () => {
      await load(CDN + '@editorjs/editorjs@2.30.8/dist/editorjs.umd.min.js');
      const ed = new EditorJS({holder: host, minHeight: 60});
      await ed.isReady;
      host.addEventListener('input', () => send());
      const rows = () => [...host.querySelectorAll('[contenteditable=true]')];
      read = () => rows().map(e => e.innerText).join('\\n');
      wipe = () => { const [first, ...rest] = rows(); rest.forEach(e => e.closest('.ce-block').remove()); if (first) { first.textContent = ''; first.focus(); } };
      take = () => { if (!host.contains(document.activeElement)) { const e = rows()[0]; if (e) e.focus(); } };
    },
    rooster: async () => {
      await load(CDN + 'roosterjs@9.20.0/dist/rooster.js');
      host.contentEditable = 'true';
      const ed = roosterjs.createEditor(host);
      host.addEventListener('input', () => send());
      new MutationObserver(() => send()).observe(host, {childList: true, characterData: true, subtree: true});
      read = () => host.innerText.replace(/[\\u200b\\ufeff]/g, '').replace(/\\u00a0/g, ' ');
      // (Qua chính API của nó: sửa thẳng DOM thì mô hình nó nhớ vẫn là chữ cũ, và lát sau nó vẽ lại chữ ấy.)
      wipe = () => ed.formatContentModel(model => { model.blocks = [{blockType: 'Paragraph', format: {}, segments: [
        {segmentType: 'SelectionMarker', isSelected: true, format: {}}, {segmentType: 'Br', format: {}}]}]; return true; });
      take = () => { if (document.activeElement !== host) ed.focus(); };
    },
  }[kind];
  if (slow) document.addEventListener('keydown', () => { const t0 = performance.now() + slow; while (performance.now() < t0) {} }, true);
  // (macOS tự sửa chính tả trong Safari: "ông" thành "ổng", "việt nam" thành "Việt Nam" — không phải việc của bộ gõ.)
  const plain = () => { for (const e of host.querySelectorAll('[contenteditable]')) for (const [k, v] of [['spellcheck', 'false'], ['autocorrect', 'off'], ['autocapitalize', 'off']]) e.setAttribute(k, v);
    if (host.isContentEditable) { host.spellcheck = false; host.setAttribute('autocorrect', 'off'); } };
  made().then(() => setTimeout(() => { plain(); focus(); fetch('/ready', {method: 'POST', body: '1'}); }, 600))
    .catch(err => { document.title = kind + ': ' + err; });
} else if (q.get('forms')) {
  // ?forms=1: vài ô thường của một trang biểu mẫu; bài thử chuyển ô bằng click thật ({AT:<ô>:<ký tự>} — `_Web.spot`).
  // a: giới hạn 6 ký tự (maxlength); b: ô thường; c: ô số lọc ở keypress (onkeypress="return isNumber(event)"); d: ô chat — ⏎ gửi, rồi
  // trang tự xoá trắng ô một nhịp sau (không nằm trong lúc xử lý phím: Chromium không báo gì). Kết quả "<a>|<b>|<c>|<các tin đã gửi, d>".
  const css = 'display:block;box-sizing:border-box;width:640px;height:34px;margin:0 0 10px;padding:4px;border:1px solid #888;'
    + 'font:18px monospace;resize:none;overflow:hidden';
  const make = (tag, id) => {
    const e = document.createElement(tag);
    e.id = id; e.style = css; e.autocomplete = 'off'; e.spellcheck = false;
    e.addEventListener('input', () => send());
    if (slow) e.addEventListener('keydown', () => { const t0 = performance.now() + slow; while (performance.now() < t0) {} });
    return e;
  };
  const a = make('input', 'a'), b = make('input', 'b'), c = make('input', 'c'), d = make('textarea', 'd');
  a.maxLength = 6;
  c.addEventListener('keypress', ev => { if (!/[0-9]/.test(ev.key)) ev.preventDefault(); });
  let sentLines = '';
  d.addEventListener('keydown', ev => {
    if (ev.key !== 'Enter' || ev.isComposing || ev.keyCode === 229) return;
    ev.preventDefault();
    const v = d.value;
    setTimeout(() => { sentLines += v + '\u23ce'; d.value = ''; send(); }, 4);
  });
  // s: nút gửi. Bấm nó thì ô chat vẫn giữ focus, và trang lấy chữ đi rồi tự xoá trắng ô bằng script.
  const s = document.createElement('button');
  s.id = 's'; s.textContent = 'Gửi'; s.style = 'display:block;width:120px;height:34px;font:16px sans-serif';
  s.addEventListener('mousedown', ev => ev.preventDefault());
  s.addEventListener('click', () => { const v = d.value; setTimeout(() => { sentLines += v + '\u23ce'; d.value = ''; send(); }, 4); });
  t.replaceWith(a, b, c, d, s);
  value = () => a.value || b.value || c.value || sentLines || d.value ? [a.value, b.value, c.value, sentLines + d.value].join('|') : '';
  clear = () => { for (const e of [a, b, c, d]) e.value = ''; sentLines = ''; if (document.activeElement) document.activeElement.blur(); };
  focus = () => {};
  const ctx = document.createElement('canvas').getContext('2d');
  ctx.font = '18px monospace';
  const cw = ctx.measureText('0'.repeat(50)).width / 50;
  const place = () => {
    const gecko = window.mozInnerScreenX !== undefined;
    const ox = gecko ? window.mozInnerScreenX : window.screenX + (window.outerWidth - window.innerWidth) / 2;
    const oy = gecko ? window.mozInnerScreenY : window.screenY + window.outerHeight - window.innerHeight;
    const spots = {cw};
    for (const e of [a, b, c, d, s]) {
      const r = e.getBoundingClientRect();
      spots[e.id] = [ox + r.left + 5, oy + r.top + 17];
    }
    fetch('/rects', {method: 'POST', body: JSON.stringify(spots)});
  };
  place();
  setInterval(place, 700);
} else if (q.get('pass')) {
  // ?pass=1: ô mật khẩu trên một ô thường (⇥ để sang), như trang đăng nhập. Kết quả "<mật khẩu>|<ô thường>".
  t.outerHTML = '<input id=p type=password style="width:640px;font-size:18px"><br><input id=u type=text autocomplete=off spellcheck=false style="width:640px;font-size:18px">';
  const p = document.getElementById('p'), u = document.getElementById('u');
  value = () => p.value || u.value ? p.value + '|' + u.value : '';
  clear = () => { p.value = ''; u.value = ''; p.focus(); };
  focus = () => { if (document.activeElement !== u) p.focus(); };
  for (const e of [p, u]) e.addEventListener('input', () => send());
  p.focus();
} else if (q.get('monaco')) {
  // ?monaco=1: trình soạn Monaco thật. Tắt mọi thứ tự chèn chữ (gợi ý, đóng ngoặc, thụt dòng) để chữ trong trình soạn chỉ
  // là thứ bàn phím + bộ gõ đưa vào.
  deferReady = true;
  const host = document.createElement('div');
  host.style = 'width:640px;height:160px;border:1px solid #888';
  t.replaceWith(host);
  let editor = null;
  const load = src => new Promise((ok, bad) => {
    const s = document.createElement('script');
    s.src = src; s.onload = ok; s.onerror = bad;
    document.head.appendChild(s);
  });
  value = () => editor ? editor.getValue() : '';
  clear = () => { if (editor) { editor.setValue(''); editor.setPosition({lineNumber: 1, column: 1}); } };
  focus = () => { if (editor && !editor.hasTextFocus()) editor.focus(); };
  insertRaw = s => { if (editor) editor.trigger('lab', 'type', {text: s}); };
  (async () => {
    const base = 'https://unpkg.com/monaco-editor@0.52.2/min';
    await load(base + '/vs/loader.js');
    require.config({paths: {vs: base + '/vs'}});
    require(['vs/editor/editor.main'], () => {
      editor = monaco.editor.create(host, {
        value: '', language: 'plaintext', fontSize: 18, lineNumbers: 'off', minimap: {enabled: false},
        quickSuggestions: false, wordBasedSuggestions: 'off', suggestOnTriggerCharacters: false,
        acceptSuggestionOnEnter: 'off', tabCompletion: 'off', autoClosingBrackets: 'never', autoClosingQuotes: 'never',
        autoSurround: 'never', autoIndent: 'none', occurrencesHighlight: 'off', renderWhitespace: 'none',
        links: false, contextmenu: false, unicodeHighlight: {ambiguousCharacters: false, invisibleCharacters: false},
      });
      editor.onDidChangeModelContent(send);
      setTimeout(() => { focus(); fetch('/ready', {method: 'POST', body: '1'}); }, 800);
    }, err => { document.title = 'monaco: ' + (err && err.message || err); });
  })().catch(err => { document.title = 'monaco: ' + err; });
} else if (q.get('adv')) {
  // ?adv=1: 14 ô một ký tự; có chữ vào ô nào thì focus sang ô kế tiếp ngay (như ô nhập mã xác nhận).
  const row = document.createElement('div');
  t.replaceWith(row);
  const cells = [];
  for (let i = 0; i < 14; i++) {
    const c = document.createElement('input');
    c.size = 2; c.autocomplete = 'off'; c.spellcheck = false; c.style = 'font:18px monospace;width:30px;margin:2px';
    c.addEventListener('input', () => { send(); if (c.value && cells[i + 1]) cells[i + 1].focus(); });
    if (slow) c.addEventListener('keydown', () => { const e = performance.now() + slow; while (performance.now() < e) {} });
    row.appendChild(c);
    cells.push(c);
  }
  value = () => cells.map(c => c.value).join('|').replace(/\\|+$/, '');
  clear = () => { for (const c of cells) c.value = ''; cells[0].focus(); };
  focus = () => { if (!cells.includes(document.activeElement)) cells[0].focus(); };
} else if (q.get('upper')) {
  // ?upper=1: ô tự viết hoa — trình xử lý input viết lại value (mọi lần soạn đang có bị kết thúc ngay). Dưới nó là hai ô họ tên: viết hoa chữ đầu mỗi từ, và chỉ chữ đầu.
  // Kết quả "<ô viết hoa>|<mỗi từ>|<đầu câu>", chỉ ô viết hoa nếu hai ô kia còn trống.
  const shapes = [v => v.toUpperCase(), v => v.replace(/(^| )([^ ])/g, (_, a, b) => a + b.toUpperCase()), v => v.slice(0, 1).toUpperCase() + v.slice(1)];
  const cells = [t];
  for (let i = 1; i < 3; i++) {
    const c = document.createElement('input');
    c.type = 'text'; c.autocomplete = 'off'; c.spellcheck = false; c.style = 'display:block;width:640px;font-size:18px;margin-top:12px';
    cells[i - 1].after(c);
    cells.push(c);
  }
  cells.forEach((c, i) => {
    c.addEventListener('input', () => {
      const v = shapes[i](c.value);
      if (v !== c.value) { const at = c.selectionStart; c.value = v; c.setSelectionRange(at, at); }
      send();
    });
    if (slow) c.addEventListener('keydown', () => { const e = performance.now() + slow; while (performance.now() < e) {} });
  });
  value = () => cells[1].value || cells[2].value ? cells.map(c => c.value).join('|') : t.value;
  clear = () => { for (const c of cells) c.value = ''; t.focus(); };
  focus = () => { if (!cells.includes(document.activeElement)) t.focus(); };
} else if (q.get('wterm')) {
  if (slow) document.addEventListener('keydown', () => { const t0 = performance.now() + slow; while (performance.now() < t0) {} }, true);
  // ?wterm=1: terminal trong trang kiểu wterm (fx.sh). Lớp nhận chữ chép theo mã của trang đó:
  // - textarea ẩn 1×1 đặt ở chỗ con trỏ của terminal, không bao giờ giữ chữ;
  // - keydown ở pha capture trên khung terminal: phím thường (không phải phím đang qua bộ gõ — mã 229) được mã hoá, gửi
  //   thẳng cho ứng dụng trong terminal, sự kiện bị chặn (preventDefault): textarea không nhận gì;
  // - sự kiện input (chữ bộ gõ chèn): lấy chữ trong textarea gửi cho ứng dụng, xoá trắng textarea;
  // - soạn từ: lúc compositionend gửi chữ đã chốt một lần, bỏ sự kiện input trùng ngay sau đó.
  // "Ứng dụng trong terminal" ở đây là một dòng lệnh: DEL / BS xoá một ký tự, ⏎ ghi "⏎".
  const host = document.createElement('div');
  host.style = box + ';position:relative';
  const view = document.createElement('div');
  host.appendChild(view);
  t.replaceWith(host);
  const ta = document.createElement('textarea');
  for (const a of ['autocapitalize', 'autocomplete', 'autocorrect']) ta.setAttribute(a, 'off');
  ta.setAttribute('spellcheck', 'false');
  ta.wrap = 'off';
  const st = ta.style;
  const hide = () => {
    st.opacity = '0'; st.width = '1px'; st.height = '1px'; st.color = 'transparent'; st.background = 'transparent';
    st.caretColor = 'transparent';
  };
  st.position = 'absolute'; st.left = '8px'; st.top = '4px'; st.boxSizing = 'border-box'; st.font = 'inherit';
  st.whiteSpace = 'pre'; st.zIndex = '2'; st.overflow = 'hidden'; st.border = '0'; st.padding = '0'; st.margin = '0';
  st.outline = 'none'; st.resize = 'none'; st.pointerEvents = 'none';
  hide();
  host.appendChild(ta);
  let line = '', right = 0, composing = false, recent = null;            // right: số ký tự của dòng cuối đứng sau con trỏ (← →)
  // (fx.sh thật chỉ dời ô ấy lúc nó được focus lại hay nhận chữ của bộ gõ: IME Lab 51115419117, 51133874963. Muốn thử đúng cảnh đó thì
  // dùng ô `*fx`.)
  // Textarea ẩn đi theo con trỏ của terminal — mỗi ⏎ xuống một hàng, mỗi ký tự sang một cột (bộ gõ nhớ
  // chỗ con trỏ của terminal đã có bằng chứng theo đúng toạ độ đó: `GeckoTerminalPlaces`).
  const place = () => {
    const rows = line.split('\\u23ce');
    st.left = (8 + 10 * (Array.from(rows[rows.length - 1]).length - right)) + 'px';
    st.top = (4 + 22 * (rows.length - 1)) + 'px';
  };
  const onData = d => {
    const all = Array.from(line), row = all.length - 1 - all.lastIndexOf('\\u23ce');
    if (d === '\\x1b[D' || d === '\\x1b[C') {
      right = d === '\\x1b[D' ? Math.min(right + 1, row) : Math.max(right - 1, 0);
      place(); send(); return;
    }
    if (d.charCodeAt(0) === 0x1b) return;                    // chuỗi ESC khác: dòng lệnh thử không dùng
    for (const ch of Array.from(d)) {
      const c = ch.codePointAt(0), now = Array.from(line), rest = right ? now.slice(-right).join('') : '';
      const left = right ? now.slice(0, -right) : now;
      if (c === 0x7f || c === 0x08) line = left.slice(0, -1).join('') + rest;
      else if (c === 0x15) { line = ''; right = 0; }
      else if (c === 0x0d) { line += '\\u23ce'; right = 0; }
      else if (c >= 0x20) line = left.join('') + ch + rest;
    }
    view.textContent = line;
    place();
    send();
  };
  const encode = e => {
    if (e.metaKey) return e.key === 'Backspace' ? '\\x15' : null;
    if (e.key === 'Backspace') return '\\x7f';
    if (e.key === 'Enter') return '\\r';
    if (e.key === 'Tab') return '\\t';
    if (e.key === 'Escape') return '\\x1b';
    if (e.key.startsWith('Arrow')) return '\\x1b[' + {ArrowUp: 'A', ArrowDown: 'B', ArrowRight: 'C', ArrowLeft: 'D'}[e.key];
    if (e.ctrlKey || e.altKey) return null;
    return Array.from(e.key).length === 1 ? e.key : null;
  };
  host.addEventListener('keydown', e => {
    if (e.defaultPrevented || e.isComposing || e.keyCode === 229) return;
    const d = encode(e);
    if (d !== null) { e.preventDefault(); e.stopImmediatePropagation(); onData(d); }
  }, {capture: true});
  ta.addEventListener('compositionstart', () => {
    composing = true; recent = null;
    st.opacity = '1'; st.width = '160px'; st.height = '22px'; st.color = '#000'; st.background = '#fff'; st.caretColor = '#000';
  });
  ta.addEventListener('compositionend', e => {
    composing = false; hide(); ta.value = '';
    if (e.data) { recent = {text: e.data, at: performance.now()}; onData(e.data); }
  });
  ta.addEventListener('input', () => {
    if (composing) return;
    const v = ta.value;
    ta.value = '';
    const r = recent;
    recent = null;
    if (!v || (r && v === r.text && performance.now() - r.at < 250)) return;
    onData(v);
  });
  ta.addEventListener('blur', () => { composing = false; recent = null; hide(); ta.value = ''; });
  value = () => line;
  clear = () => { line = ''; right = 0; ta.value = ''; view.textContent = ''; place(); };
  focus = () => ta.focus({preventScroll: true});
} else if (q.get('xterm')) {
  // ?xterm=1: terminal xterm.js thật (code-server, ttyd, Cloud Shell, JupyterLab, trang quản trị máy chủ…), nạp từ unpkg. Cùng kiểu với wterm
  // — phím thường được in và chặn ngay ở keydown — nhưng ô nhập ẩn của nó GIỮ mọi chuỗi bộ gõ đưa cho tới ⏎ / ⌃C / mất focus.
  // "Ứng dụng" là một dòng lệnh như ở trang wterm: DEL / BS xoá một ký tự, ⏎ ghi "⏎".
  if (slow) document.addEventListener('keydown', () => { const t0 = performance.now() + slow; while (performance.now() < t0) {} }, true);
  deferReady = true;
  const host = document.createElement('div');
  host.style.cssText = 'width:700px;height:220px';
  t.replaceWith(host);
  let line = '', right = 0, term = null, shown = 0;
  // ?echo=90: máy chủ ở xa, chữ gõ được in lại sau chừng ấy mili giây. ?tui=1: chương trình chiếm cả màn hình (khung chat trong terminal) vẽ lại dòng nhập sau mỗi phím, con trỏ của terminal nằm yên ở đầu dòng dưới nó;
  // ?tui=2: nó còn in thêm một dòng ở phía trên cứ mỗi 150 ms, đẩy dòng nhập xuống dần.
  const echo = +(q.get('echo') || 0), tui = +(q.get('tui') || 0);
  const draw = more => { const rows = line.split('\u23ce'), old = rows.slice(shown, -1); shown = rows.length - 1; term.write('\\x1b[2K\\x1b[1A\\x1b[2K\\x1b[G' + [...old.map(r => '> ' + r), ...more, '> ' + rows[rows.length - 1]].join('\\r\\n') + '\\r\\n'); };
  const later = f => echo ? setTimeout(f, echo) : f();
  const print = s => later(() => tui ? draw([]) : term.write(s));
  const onData = d => {
    const all = Array.from(line), row = all.length - 1 - all.lastIndexOf('\u23ce');
    if (d === '\\x1b[D' || d === '\\x1b[C') {
      const to = d === '\\x1b[D' ? Math.min(right + 1, row) : Math.max(right - 1, 0);
      if (to !== right) print(d);
      right = to; send(); return;
    }
    if (d.charCodeAt(0) === 0x1b) return;
    for (const ch of Array.from(d)) {
      const c = ch.codePointAt(0), now = Array.from(line), rest = right ? now.slice(-right).join('') : '';
      const left = right ? now.slice(0, -right) : now, back = n => n ? '\\x1b[' + n + 'D' : '';
      if (c === 0x7f || c === 0x08) {
        if (left.length && left[left.length - 1] !== '\u23ce') { line = left.slice(0, -1).join('') + rest; print('\\b' + rest + ' ' + back(right + 1)); }
      } else if (c === 0x15) { line = ''; right = 0; print('\\r\\x1b[K'); }
      else if (c === 0x0d || c === 0x0a) { line += '\u23ce'; right = 0; print('\\r\\n'); }     // (⌃J cũng chạy dòng lệnh ở mọi shell)
      else if (c >= 0x20) { line = left.join('') + ch + rest; print(ch + rest + back(right)); }
    }
    send();
  };
  value = () => line;
  // (Dấu nhắc như terminal thật: không in gì sau khi xoá thì xterm.js không dời ô nhập ẩn, nó nằm lại chỗ con trỏ của dòng trước — IME Lab
  // 51071469544, mọi hàng "lạnh" ở Gecko trượt vì vậy.)
  const prompt = () => { shown = 0; term.write(tui ? '> \\r\\n' : '$ '); };
  clear = () => { line = ''; right = 0; if (term) { term.reset(); term.textarea.value = ''; prompt(); } };
  focus = () => { if (term && document.activeElement !== term.textarea) term.focus(); };
  const css = document.createElement('link');
  css.rel = 'stylesheet'; css.href = 'https://unpkg.com/@xterm/xterm@5.5.0/css/xterm.css';
  document.head.appendChild(css);
  const js = document.createElement('script');
  js.src = 'https://unpkg.com/@xterm/xterm@5.5.0/lib/xterm.js';
  js.onload = () => {
    term = window.__term = new Terminal({fontSize: 16, cols: 70, rows: 10});
    term.open(host);
    term.onData(d => { if (window.__sent) window.__sent(d); onData(d); });
    prompt();
    if (tui === 2) { let n = 0; setInterval(() => draw(['* ' + ++n]), 150); }
    term.focus();
    setTimeout(() => fetch('/ready', {method: 'POST', body: '1'}), 600);
  };
  js.onerror = () => { document.title = 'xterm: không nạp được'; };
  document.head.appendChild(js);
} else if (q.get('ce')) {
  // ?ce=1: ô contenteditable như ô chat của Zalo / Claude / Slack. ?ce=2: không có white-space: pre-wrap (ô soạn thư của Gmail…) — trình duyệt giữ
  // dấu cách cuối dòng là U+00A0.
  const e = document.createElement('div');
  e.contentEditable = 'true'; e.spellcheck = false; e.style = q.get('ce') === '2' ? box.replace('white-space:pre-wrap;', '') : box;
  t.replaceWith(e);
  value = () => e.innerText.replace(/\\u00a0/g, ' ').replace(/\\n$/, '');
  clear = () => { e.textContent = ''; };
  focus = () => e.focus();
  e.addEventListener('input', send);
} else if (q.get('ac')) {
  // ?ac=1: gợi ý tự điền kiểu thanh địa chỉ — sau mỗi lần gõ, nếu từ cuối là phần đầu của một gợi ý thì điền nốt và bôi đen
  // phần điền thêm. Lab chấm phần chữ KHÔNG bôi đen cộng với gợi ý nào bị dính lại (đã mất bôi đen).
  const list = ['axyz', 'tiendo', 'toolbar', 'tieuhoc'];
  t.addEventListener('input', ev => {
    if (ev.inputType && ev.inputType.startsWith('delete')) { send(); return; }
    const v = t.value, at = t.selectionStart;
    if (at === v.length) {
      const word = v.slice(v.lastIndexOf(' ') + 1);
      const hit = word && list.find(x => x.startsWith(word) && x !== word);
      if (hit) {
        t.value = v + hit.slice(word.length);
        t.setSelectionRange(v.length, t.value.length);
      }
    }
    send();
  });
  value = () => t.selectionStart !== t.selectionEnd && t.selectionEnd === t.value.length
    ? t.value.slice(0, t.selectionStart) : t.value;
} else {
  if (slow) t.addEventListener('keydown', () => { const e = performance.now() + slow; while (performance.now() < e) {} });
  t.addEventListener('input', send);
}
if (q.get('ev')) {
  // ?ev=1: ghi lại mọi sự kiện bàn phím / soạn chữ / nhập liệu trang nhận (pha capture ở document, trước mọi trình xử lý của
  // trang), gửi theo lô về máy chủ thử. Ký tự điều khiển và ký tự không bề rộng được viết thành <mã hex>.
  let seq = 0, queue = [];
  const esc = v => v == null ? null : String(v).replace(/[\\x00-\\x1f\\x7f\\u200b]/g, c => '<' + c.charCodeAt(0).toString(16) + '>');
  const log = e => {
    const a = document.activeElement;
    queue.push(JSON.stringify({n: ++seq, t: Math.round(performance.now() * 10) / 10, at: Math.round(e.timeStamp * 10) / 10, type: e.type, key: esc(e.key),
      code: e.code, keyCode: e.keyCode, composing: e.isComposing, data: esc(e.data), inputType: e.inputType,
      value: a && 'value' in a ? esc(a.value) : undefined}));
    if (e.type === 'keydown') {
      const n = seq, t0 = performance.now();
      setTimeout(() => queue.push(JSON.stringify({n: ++seq, t: Math.round(performance.now() * 10) / 10, type: 'hẹn 0', of: n,
        after: Math.round((performance.now() - t0) * 10) / 10, value: a && 'value' in a ? esc(a.value) : undefined})), 0);
    }
  };
  window.__sent = d => queue.push(JSON.stringify({n: ++seq, t: Math.round(performance.now() * 10) / 10, type: 'gửi', data: esc(d)}));
  for (const type of ['keydown', 'keypress', 'beforeinput', 'input', 'compositionstart', 'compositionupdate', 'compositionend'])
    document.addEventListener(type, log, {capture: true});
  // Terminal xterm.js: từng khung hình được vẽ ra có gì — khung soạn chữ của nó (nền đen, đè lên dòng lệnh) và dòng đang có con trỏ. Một khung soạn chỉ hiện một khung hình thì mắt cũng thấy (người dùng, 01/01/2027).
  let drawn = '';
  const frame = () => {
    const v = document.querySelector('.composition-view'), b = window.__term && window.__term.buffer.active;
    const box = !b && q.get('wterm') && document.querySelector('textarea');          // (wterm mở khung soạn trắng của nó ở chính ô nhập)
    const now = (v && v.classList.contains('active') ? 'SOẠN "' + esc(v.textContent) + '" ' : box && box.style.opacity === '1' ? 'SOẠN "khung trắng ' + esc(box.value) + '" ' : '')
      + (b ? b.getLine(b.baseY + b.cursorY).translateToString(true) : box ? value() : '');
    if ((b || box) && now !== drawn) queue.push(JSON.stringify({n: ++seq, t: Math.round(performance.now() * 10) / 10, type: 'khung hình', data: drawn = now}));
    requestAnimationFrame(frame);
  };
  requestAnimationFrame(frame);
  setInterval(() => {
    if (!queue.length) return;
    const body = queue.join('\\n') + '\\n';
    queue = [];
    fetch('/ev', {method: 'POST', body});
  }, 40);
}
// Lệnh 'blur': bỏ focus khỏi ô và thôi tự focus lại; 'raw:<chữ>': focus ô rồi chèn <chữ> bằng JavaScript — như ký tự người
// dùng gõ đi thẳng vào trang lúc WebKit chưa gắn bộ gõ vào ô (ô được trang tự focus; xem `LATE_ATTACH_TESTS`).
let held = false;
setInterval(async () => {
  if (!held) focus();
  const c = await (await fetch('/cmd')).text();
  if (c === 'clear') { clear(); send(); }
  else if (c === 'sync') { const tl = JSON.stringify(TL); TL = []; await fetch('/tl', {method: 'POST', body: tl}); fetch('/t?sync=1', {method: 'POST', body: value()}); }
  else if (c === 'blur') { held = true; if (document.activeElement) document.activeElement.blur(); }
  else if (c.startsWith('raw:')) { focus(); insertRaw(c.slice(4)); held = false; send(); }
  else if (c === 'refocus') { focus(); held = false; }
}, 100);
if (!deferReady) fetch('/ready', {method: 'POST', body: '1'});
</script>"""

    def __init__(self, out_file, ready):
        import http.server
        import threading
        web = self
        self.cmd = ""
        self.asked = self.given = 0     # trang đã hỏi lệnh bao nhiêu lần, và lần nào được giao lệnh gần nhất
        self.synced = None
        self.timeline = []
        self.notes = []                 # điều trang thấy mà người dùng cũng thấy (chữ vẽ ra có gạch chân)
        self.rects = {}
        self.tab = None                 # thẻ đang hiện (`H._mine`)

        class H(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a):
                pass

            def _reply(self, body=b"", ctype="text/plain; charset=utf-8"):
                self.send_response(200)
                self.send_header("Content-Type", ctype)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def _mine(self):
                """Đường dẫn bỏ phần `tab`, và lời gọi có phải của thẻ đang hiện không. Mở lại trình duyệt thì có khi nó trả lại cả các thẻ cũ của cùng trang này: thẻ nấp phía sau
                từng nhặt mất lệnh "clear", "sync" rồi trả lời bằng ô trống của nó (IME Lab 51943077207, Brave: 10 / 19 hàng)."""
                path, _, tail = self.path.partition("tab=")
                if not tail:
                    return path, True
                tab, _, shown = tail.partition("&v=")
                if shown == "1":
                    web.tab = tab
                return path.rstrip("?&"), web.tab in (None, tab)

            def do_GET(self):
                path, mine = self._mine()
                if path == "/cmd":
                    c = ""
                    if mine:
                        web.asked += 1
                        c, web.cmd = web.cmd, ""
                        if c:
                            web.given = web.asked
                    self._reply(c.encode())
                elif self.path.startswith(("/gdocs.html", "/sheet.html", "/typetest.html")):
                    self._reply((HERE / self.path.split("?")[0][1:]).read_bytes(), "text/html; charset=utf-8")
                elif "frame=1" in self.path:
                    self._reply(FRAME_PAGE.encode(), "text/html; charset=utf-8")
                else:
                    self._reply(_Web.PAGE.encode(), "text/html; charset=utf-8")

            def do_POST(self):
                n = int(self.headers.get("Content-Length", 0))
                body = self.rfile.read(n).decode("utf-8", "replace")
                path, mine = self._mine()
                if not mine:
                    pass
                elif path == "/t":
                    out_file.write_text(body, encoding="utf-8")
                elif path == "/t?sync=1":
                    web.synced = body
                elif path == "/ev":
                    with open(str(out_file) + ".ev", "a", encoding="utf-8") as f:
                        f.write(body)
                elif path == "/tl":
                    web.timeline = json.loads(body)
                elif path == "/note":
                    web.notes.append(body)
                elif path == "/rects":
                    web.rects = json.loads(body)
                elif path == "/ready":
                    ready.write_text("ready")
                self._reply()

        self.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
        self.port = self.server.server_address[1]
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def close(self):
        self.server.shutdown()

    def done(self):
        """Trang đã LÀM xong lệnh gần nhất: nó hỏi lệnh kế tiếp. (Lấy lệnh rồi mà máy bận thì nó làm sau đó cả trăm mili giây: "clear" từng xoá mất chữ đầu của bài.)"""
        return self.asked > self.given

    def spot(self, field, index):
        """Chỗ click (toạ độ màn hình) ngay trước ký tự thứ `index` của ô `field` ở trang biểu mẫu."""
        x, y = self.rects[field]
        return round(x + index * self.rects["cw"], 1), round(y, 1)

    def inline(self, keys):
        """{GO:<ô>:<n>}: như {AT:…} mà cú click nằm trong cùng lượt gõ với các phím sau nó — tay người bấm chuột rồi gõ ngay, trước khi macOS 27 kịp công bố cú click."""
        return re.sub(r"\{GO:(\w):(\d+)\}", lambda m: "{CLICK:%s,%s}" % self.spot(m[1], int(m[2])), keys)

    def sync(self, seconds=6.0):
        """Chữ ĐANG có trong ô của trang, do chính trang trả lời một câu hỏi gửi lúc này — không dựa vào các lần trang tự báo
        sau mỗi lần nhập: mấy lần báo đó có thể tới muộn hay lộn thứ tự (máy lab bật hộp thoại "Python" xin quyền mạng nội
        bộ giữa bài: IME Lab 50013801662, ảnh chụp có đủ "HĐ đc keeper Kạn" mà file kết quả chỉ có "HĐ d"). None: trang không
        trả lời kịp."""
        self.synced = None
        self.cmd = "sync"
        end = time.time() + seconds
        while self.synced is None and time.time() < end:
            time.sleep(0.03)
        return self.synced



class _CDP:
    """Một kết nối Chrome DevTools Protocol tới một tab (WebSocket tối thiểu, đủ cho gọi-và-chờ-trả-lời)."""

    def __init__(self, ws_url):
        import base64, socket, urllib.parse
        u = urllib.parse.urlparse(ws_url)
        self.s = socket.create_connection((u.hostname, u.port), timeout=15)
        key = base64.b64encode(os.urandom(16)).decode()
        self.s.sendall((f"GET {u.path} HTTP/1.1\r\nHost: {u.hostname}:{u.port}\r\nUpgrade: websocket\r\n"
                        f"Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n").encode())
        self.buf = b""
        while b"\r\n\r\n" not in self.buf:
            chunk = self.s.recv(4096)
            if not chunk:
                raise RuntimeError("CDP: máy chủ đóng kết nối lúc bắt tay")
            self.buf += chunk
        head, self.buf = self.buf.split(b"\r\n\r\n", 1)
        if b" 101 " not in head.split(b"\r\n", 1)[0]:
            raise RuntimeError(f"CDP: không nâng cấp được WebSocket: {head[:80]!r}")
        self.n = 0

    def _take(self, n):
        while len(self.buf) < n:
            chunk = self.s.recv(65536)
            if not chunk:
                raise RuntimeError("CDP: mất kết nối")
            self.buf += chunk
        out, self.buf = self.buf[:n], self.buf[n:]
        return out

    def _send(self, payload):
        mask, n = os.urandom(4), len(payload)
        size = bytes([0x80 | n]) if n < 126 else bytes([0x80 | 126]) + n.to_bytes(2, "big") if n < 65536 \
            else bytes([0x80 | 127]) + n.to_bytes(8, "big")
        self.s.sendall(b"\x81" + size + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(payload)))

    def _message(self):
        data = b""
        while True:
            h = self._take(2)
            n = h[1] & 0x7f
            if n == 126:
                n = int.from_bytes(self._take(2), "big")
            elif n == 127:
                n = int.from_bytes(self._take(8), "big")
            body = self._take(n)
            op = h[0] & 0x0f
            if op == 8:
                raise RuntimeError("CDP: tab đã đóng kết nối")
            if op in (9, 10):
                continue
            data += body
            if h[0] & 0x80:
                return data

    def call(self, method, **params):
        self.n += 1
        self._send(json.dumps({"id": self.n, "method": method, "params": params}).encode())
        while True:
            m = json.loads(self._message())
            if m.get("id") == self.n:
                if "error" in m:
                    raise RuntimeError(f"CDP {method}: {m['error']}")
                return m.get("result", {})

    def evaluate(self, expression):
        r = self.call("Runtime.evaluate", expression=expression, returnByValue=True)
        return r.get("result", {}).get("value")

    def close(self):
        try:
            self.s.close()
        except OSError:
            pass


class _FxSite:
    """Trang fx.sh THẬT (terminal wterm chạy ứng dụng fx bằng WebAssembly) mở trong một trình duyệt Chromium: đọc dòng đang gõ
    của ứng dụng qua Chrome DevTools Protocol — chữ trên hàng có con trỏ của terminal, tính tới con trỏ, bỏ phần dấu nhắc —
    và ghi vào file kết quả như trang thử vẫn làm. Lệnh "clear": gửi ⌫ thẳng cho trang (không qua bộ gõ) tới khi dòng trống.
    Không bao giờ bấm ⏎: không có gì được gửi cho mô hình của trang."""
    PORT = 9333
    BIDI_PORT = 9334
    inline = staticmethod(lambda keys: keys)          # (trang thật không có biểu mẫu nào để bấm sang)
    URL = "https://fx.sh/"
    PROMPT = "\u2503"
    READ = """(() => {
  const host = document.querySelector('.fx-wasm-host');
  const status = (document.querySelector('.fx-terminal-status') || {}).innerText || '';
  if (!host) return JSON.stringify({live: false, status});
  const ta = host.querySelector('textarea');
  const cur = host.querySelector('.term-row .term-cursor');
  if (!ta || !cur) return JSON.stringify({live: false, status, ta: !!ta, cursor: !!cur});
  const row = cur.closest('.term-row');
  let before = '';
  const walk = n => {
    for (const c of n.childNodes) {
      if (c === cur) return true;
      if (c.nodeType === 3) before += c.data;
      else if (c.contains(cur)) { if (walk(c)) return true; }
      else before += c.textContent;
    }
    return false;
  };
  walk(row);
  const r = ta.getBoundingClientRect();
  return JSON.stringify({live: true, focused: document.activeElement === ta, before, row: row.textContent,
                         ta: [Math.round(r.x), Math.round(r.y), ta.style.pointerEvents]});
})()"""

    # Dòng thời gian của bài đang gõ (như `TL` của trang thử): chữ trên hàng có con trỏ mỗi lần terminal vẽ lại.
    WATCH = """(() => {
  if (window.__gtvTL) return 'có rồi';
  const host = document.querySelector('.fx-wasm-host');
  if (!host) return 'chưa có terminal';
  const TL = window.__gtvTL = [];
  const line = () => {
    const cur = host.querySelector('.term-row .term-cursor');
    if (!cur) return null;
    let before = '';
    const walk = n => {
      for (const c of n.childNodes) {
        if (c === cur) return true;
        if (c.nodeType === 3) before += c.data;
        else if (c.contains(cur)) { if (walk(c)) return true; }
        else before += c.textContent;
      }
      return false;
    };
    walk(cur.closest('.term-row'));
    const at = before.indexOf('\u2503');
    return at < 0 ? null : before.slice(at + 1).replace(/^ /, '');
  };
  new MutationObserver(() => {
    const v = line();
    if (v !== null && (!TL.length || TL[TL.length - 1][1] !== v)) TL.push([Date.now(), v]);
  }).observe(host, {childList: true, subtree: true, characterData: true, attributes: true});
  return 'đã gắn';
})()"""

    # Lượt đo (LAB_PROBE): ghi mọi sự kiện bàn phím / nhập liệu của trang thật (pha capture ở document, trước mọi trình xử lý của
    # trang), như trang thử `?ev=1`.
    LOG = """(() => {
  if (!window.__gtv) {
    const q = window.__gtv = []; let n = 0;
    const esc = v => v == null ? null : String(v).replace(/[\\x00-\\x1f\\x7f\\u200b]/g, c => '<' + c.charCodeAt(0).toString(16) + '>');
    for (const type of ['keydown', 'beforeinput', 'input', 'compositionstart', 'compositionend'])
      document.addEventListener(type, e => q.push(JSON.stringify({n: ++n, t: Math.round(performance.now()), type,
        key: esc(e.key), keyCode: e.keyCode, data: esc(e.data), inputType: e.inputType,
        value: esc(e.target && e.target.value), at: e.target && e.target.selectionStart})), {capture: true});
  }
  return JSON.stringify(window.__gtv.splice(0));
})()"""

    def __init__(self, out_file, ready, gecko=False):
        self.cmd = ""
        self.port = self.PORT
        self.gecko = gecko
        self._bidi = None
        self.prefix = None
        self.writes = 0
        self.note = "chưa nối được tới tab fx.sh"
        self.stop = False
        self.timeline = []
        self.out_file, self.ready = out_file, ready
        import threading
        threading.Thread(target=self._run, daemon=True).start()

    def _tab(self):
        if self.gecko:
            return self._bidi_tab()
        import urllib.request
        with urllib.request.urlopen(f"http://127.0.0.1:{self.PORT}/json", timeout=3) as r:
            for t in json.loads(r.read()):
                if t.get("type") == "page" and t.get("url", "").startswith(self.URL):
                    return _CDP(t["webSocketDebuggerUrl"])
        return None

    def _bidi_tab(self):
        """Firefox / Zen: WebDriver BiDi (cổng --remote-debugging-port). Trả về một kết nối có cùng các lệnh `call` /
        `evaluate` như `_CDP`, gắn với tab đang mở fx.sh."""
        # Một phiên BiDi duy nhất cho cả lượt (Firefox chỉ cho một phiên; tạo lại lúc phiên cũ chưa kịp đóng là bị từ chối).
        ws = self._bidi
        if ws is None:
            ws = _CDP(f"ws://127.0.0.1:{self.BIDI_PORT}/session")
            try:
                ws.call("session.new", capabilities={})
            except Exception:
                ws.close()
                raise
            self._bidi = ws
        ctx = None
        for c in ws.call("browsingContext.getTree").get("contexts", []):
            if c.get("url", "").startswith(self.URL):
                ctx = c["context"]
        if ctx is None:
            return None

        def evaluate(expression):
            r = ws.call("script.evaluate", expression=expression, target={"context": ctx}, awaitPromise=False)
            return (r.get("result") or {}).get("value")

        def call(method, **params):
            if method == "Page.bringToFront":
                return ws.call("browsingContext.activate", context=ctx)
            if method == "Page.reload":
                return ws.call("browsingContext.reload", context=ctx)
            raise RuntimeError(f"BiDi: chưa có lệnh {method}")

        ws.evaluate, ws.bidi_call, ws.call_cdp = evaluate, ws.call, call
        ws.context = ctx
        return ws

    def _key(self, cdp, key, code, vk):
        if self.gecko:
            # Phím tổng hợp thẳng trong trang (không qua bộ gõ). U+E003: Backspace trong bảng phím của WebDriver.
            cdp.bidi_call("input.performActions", context=cdp.context, actions=[{"type": "key", "id": "kbd", "actions": [
                {"type": "keyDown", "value": "\uE003"}, {"type": "keyUp", "value": "\uE003"}]}])
            return
        for kind in ("keyDown", "keyUp"):
            cdp.call("Input.dispatchKeyEvent", type=kind, key=key, code=code, windowsVirtualKeyCode=vk)

    def _run(self):
        cdp, reloads, started = None, 0, time.time()
        while not self.stop:
            try:
                if cdp is None:
                    cdp = self._tab()
                    if cdp is None:
                        time.sleep(0.5)
                        continue
                    (cdp.call_cdp if self.gecko else cdp.call)("Page.bringToFront")
                st = json.loads(cdp.evaluate(self.READ) or "{}")
                if os.environ.get("LAB_PROBE") and st.get("live"):
                    events = json.loads(cdp.evaluate(self.LOG) or "[]")
                    with open(str(self.out_file) + ".ev", "a", encoding="utf-8") as f:
                        f.writelines(e + "\n" for e in events)
                if not st.get("live"):
                    self.note = f"terminal của fx.sh chưa chạy: {st}"
                    # Bản thử WebAssembly báo "could not start" (không vẽ kịp lúc cửa sổ chưa ra trước): nạp lại trang.
                    if "could not start" in st.get("status", "") and reloads < 4:
                        reloads += 1
                        (cdp.call_cdp if self.gecko else cdp.call)("Page.reload")
                        time.sleep(4)
                    time.sleep(0.3)
                    continue
                cdp.evaluate(self.WATCH)
                if self.cmd == "timeline":
                    self.timeline = json.loads(cdp.evaluate("JSON.stringify((window.__gtvTL || []).splice(0))") or "[]")
                    self.cmd = ""
                if self.cmd == "reattach":
                    # Bỏ focus khỏi ô nhập của terminal: trình duyệt rời bộ gõ; vòng kế tiếp focus lại (gắn lại).
                    cdp.evaluate("document.activeElement && document.activeElement.blur()")
                    self.cmd = ""
                    time.sleep(0.35)
                    continue
                if not st.get("focused"):
                    cdp.evaluate("document.querySelector('.fx-wasm-host textarea').focus({preventScroll: true})")
                    time.sleep(0.2)
                    continue
                before = st.get("before", "")
                # Dòng đang gõ: chữ trước con trỏ, bỏ dấu nhắc "┃ " của ứng dụng. Chưa thấy dấu nhắc (ứng dụng chưa vẽ xong
                # khung nhập) thì chưa sẵn sàng.
                if self.PROMPT not in before:
                    self.note = f"chưa thấy dấu nhắc trên hàng có con trỏ: {before!r}"
                    time.sleep(0.2)
                    continue
                line = before.split(self.PROMPT, 1)[1]
                line = line[1:] if line.startswith(" ") else line
                if self.prefix is None:
                    self.prefix = before
                    self.note = f"sẵn sàng sau {time.time() - started:.1f} s; hàng có con trỏ {before!r}; ô nhập {st.get('ta')}"
                    print("fx.sh:", self.note, flush=True)
                if self.cmd == "clear":
                    if line:
                        for _ in range(len(line) + 2):
                            self._key(cdp, "Backspace", "Backspace", 8)
                        time.sleep(0.15)
                        continue
                    self.cmd = ""
                self.out_file.write_text(line, encoding="utf-8")
                self.writes += 1
                if not self.ready.exists():
                    self.ready.write_text("ready")
                time.sleep(0.05)
            except Exception as e:  # tab nạp lại / trình duyệt chưa mở cổng: nối lại
                self.note = f"{type(e).__name__}: {e}"
                for c in {cdp, self._bidi} - {None}:
                    c.close()
                cdp = self._bidi = None
                time.sleep(0.5)
        if self._bidi:
            try:
                self._bidi.bidi_call("session.end")
            except Exception:
                pass
        for c in {cdp, self._bidi} - {None}:
            c.close()
        self.done = True

    def take_timeline(self, seconds=3.0):
        self.timeline, self.cmd = [], "timeline"
        end = time.time() + seconds
        while self.cmd == "timeline" and time.time() < end:
            time.sleep(0.03)

    def wait_fresh(self, seconds=4.0):
        """Chờ tới khi dòng đang gõ được đọc lại ít nhất hai lần kể từ lúc gọi: con trỏ của terminal nhấp nháy, lúc nó tắt thì
        không đọc được hàng có con trỏ — file kết quả còn là lần đọc trước (IME Lab 48770578489: một bài ra '')."""
        start, end = self.writes, time.time() + seconds
        while self.writes < start + 2 and time.time() < end:
            time.sleep(0.05)

    def close(self):
        self.stop = True
        for _ in range(60):             # chờ luồng đọc đóng phiên điều khiển trước khi trình duyệt bị tắt
            if getattr(self, "done", False):
                break
            time.sleep(0.05)


def run_app_suite(app, only=None, tag=None):
    """Bài gõ trong ô của ứng dụng thường. `app`: "field" (Cocoa), "blind", "swing" (Java, JDK gốc), "swingjbr" (JetBrains
    Runtime), "swinghelper" (JDK gốc, máy ảo nạp trợ thủ Java của GTV bằng -javaagent), "swingattach" (JDK gốc, không có dòng
    cấu hình nào: bộ gõ tự nạp trợ thủ vào máy ảo đang chạy). `only`: chỉ chạy các bài có tên trong đó; `tag`: hậu tố cho file
    log (lượt đo cách gắn thuộc tính)."""
    out_file = L / f"{app}.txt"
    ready = pathlib.Path(str(out_file) + ".ready")
    out_file.unlink(missing_ok=True)
    ready.unlink(missing_ok=True)
    proc = None
    results = []
    dismiss_dialogs()
    try:
        web = None
        tests = APP_TESTS
        browser = browser_of(app)
        if app in ("field", "blind", "chat", "secure"):
            build_field_app()
            sh(["open", "-a", str(FIELD_APP), "--args", str(out_file)]
               + {"blind": ["--blind"], "chat": ["--chat"], "secure": ["--secure"]}.get(app, []))
            bid, pid = FIELD_ID, None
            if app == "blind":
                tests = BLIND_TESTS
            elif app == "chat":
                tests = CHAT_TESTS
            elif app == "secure":
                tests = PASSWORD_TESTS
            else:
                tests = APP_TESTS + DELETE_RETYPE_TESTS + LAST_TESTS + CARET_TESTS + OVER_TESTS
        elif browser:
            name, kind = browser
            if not pathlib.Path(BROWSERS[name][0]).exists():
                return [{"terminal": app, "test": "-", "error": f"chưa cài {name}"}]
            if kind == "fx" and name == "safari":
                return [{"terminal": app, "test": "-", "error": "trang fx.sh thật chưa đọc được ở Safari"}]
            if kind == "docsreal":
                return measure_real_docs(app, name)
            web = _FxSite(out_file, ready, gecko=name not in CHROMIUMS) if kind == "fx" else _Web(out_file, ready)
            tests = web_tests(kind)
            if os.environ.get("LAB_PROBE") == "digits":
                tests = PROBE_TESTS
            if os.environ.get("LAB_PROBE") == "events":       # chỉ các bài phím dồn cục / mất bằng chứng, kèm sự kiện trang nhận
                tests = [t for t in tests if "burst" in t[0] or "arrow-" in t[0]]
            if os.environ.get("LAB_PROBE") == "own":
                tests = OWN_ADV_TESTS if kind.startswith("adv") else OWN_TESTS
                if kind == "fx":            # trang thật: không gửi gì cho mô hình của trang, không ⎋
                    tests = [t for t in tests if "{RET}" not in t[2] and "{ESC}" not in t[2]]
            if name == "safari" and kind in ("", "slate", "ce"):
                tests = tests + LATE_FOCUS_TESTS + ([] if kind == "slate" else LATE_ATTACH_TESTS)
            open_browser(name, _FxSite.URL if kind == "fx" else f"http://127.0.0.1:{web.port}/{PAGE_KINDS[kind]}")
            bid, pid = BROWSERS[name][1], None
        elif app in SELF_DRAWN_APPS:
            cmd = self_drawn_app(app)
            if not cmd:
                return [{"terminal": app, "test": "-", "error": f"không dựng được ứng dụng thử {app}"}]
            tests = SELFDRAWN_TESTS + (DELETE_RETYPE_TESTS + LAST_TESTS + CARET_TESTS if app in DIRECT_APPS else [])
            if app in DIRECT_APPS:      # (ô thử SDL chỉ biết ⌫, ←, →; Emacs, Tk hiểu ⌥⌫, ⌘⌫, Home… theo nghĩa của nó, GTK không kèm bộ phím của Mac thì không hiểu)
                tests = [t for t in tests if not re.search(r"\{(OPT|CMD|HOME|END|UP|DOWN)", t[2])]
            cmd += [str(out_file)] if app != "emacs" else []
            cmd += ["entry"] if app == "gtkentry" else []
            proc = subprocess.Popen(cmd, env=os.environ | {"GTV_OUT": str(out_file)}, stdout=open(OUT / "logs" / f"{app}.log", "w"), stderr=subprocess.STDOUT)
            bid, pid = "-", proc.pid
        else:
            java = find_jbr() if app == "swingjbr" else find_java()
            if not java:
                return [{"terminal": app, "test": "-", "error": "không có JetBrains Runtime" if app == "swingjbr" else "không có JDK 11+"}]
            print(app, "java:", java, sh([java, "-version"]).stderr.strip().replace("\n", " | "), flush=True)
            cmd = [java]
            tests = (JAVA_COMPOSE_TESTS if app == "swing" else JAVA_HELPER_TESTS if app in ("swinghelper", "swingattach")
                     else JAVA_DIRECT_TESTS)
            # "swing" là đường soạn từng từ (máy ảo không có trợ thủ): ở đó bộ gõ không được tự nạp.
            set_java_auto(app != "swing")
            load_mark = log_mark()
            if app == "swinghelper":
                # Bản trợ thủ đi kèm chính bộ gõ đang thử (cũng là thử việc đóng gói).
                jar = IM / "Contents/Resources/gtv-java-helper.jar"
                if not jar.exists():
                    return [{"terminal": app, "test": "-", "error": f"bộ gõ không kèm {jar.name}"}]
                cmd.append(f"-javaagent:{jar}")
            proc = subprocess.Popen(cmd + [str(HERE / "SwingField.java"), str(out_file)],
                                    stdout=open(OUT / "logs" / f"{app}.log", "w"), stderr=subprocess.STDOUT)
            bid, pid = "-", proc.pid
        if os.environ.get("ROWS"):          # chỉ các hàng này (lượt đo)
            keep = os.environ["ROWS"].split()
            tests = [t for t in tests if t[0] in keep]
            tests = tests * int(os.environ.get("ROWS_REPEAT", "1"))         # (lỗi chỉ thỉnh thoảng mới có)
        if not wait_file(ready, 60):
            shot(f"{app}-not-ready")
            return [{"terminal": app, "test": "-", "error": f"ô {app} không sẵn sàng (front={front()}, pid={front_pid()})"
                     + (f" — {web.note}" if isinstance(web, _FxSite) else "")}]
        time.sleep(1.0)
        if browser:
            # Chrome vừa mở còn ì (phím tới trễ cả giây): gõ nháp rồi xoá trước khi chấm.
            time.sleep(3)
            # Hộp thoại hệ thống hiện lúc trình duyệt nối tới máy chủ thử ("Python" xin quyền mạng nội bộ): bỏ, rồi đưa trình
            # duyệt ra trước lại.
            if front() != BROWSERS[browser[0]][1]:
                dismiss_dialogs()
                time.sleep(0.5)
                if front() != BROWSERS[browser[0]][1]:
                    sh(["open", "-a", BROWSERS[browser[0]][0]])
                    time.sleep(1.5)
            configure("vni", "auto")
            ensure_mode(bid, "vi")
            if browser[0] not in CHROMIUMS:
                drv(bid, "{ESC}", 60)           # hộp thoại / bảng thông báo lúc mới mở (nếu có) trả focus cho trang
                time.sleep(0.5)
            for attempt in range(3):
                warm = log_mark()
                drv(bid, "khoi dong ", 45)
                time.sleep(2)
                if browser[0] not in CHROMIUMS or browser[1] == "fx" or attempt == 2 or ime_seen(warm, bid)["ime_keys"]:
                    break
                # Chrome ở máy Intel có khi mở ra mà không có cửa sổ nào (IME Lab 51370093497: 0 / 71 hàng, ảnh chụp chỉ thấy Finder): mở lại.
                print(f"{app}: không phím nào tới bộ gõ — mở lại trình duyệt (lần {attempt + 1})", flush=True)
                shot(f"{app}-no-window{attempt + 1}")
                close_browser(browser[0])
                ready.unlink(missing_ok=True)
                open_browser(browser[0], f"http://127.0.0.1:{web.port}/{PAGE_KINDS[browser[1]]}")
                if not wait_file(ready, 60):
                    break
                time.sleep(4)
                sh(["open", "-a", BROWSERS[browser[0]][0]])
                time.sleep(1.5)
                configure("vni", "auto")
                ensure_mode(bid, "vi")
            clear_field(out_file, web)
        shot(f"{app}-opened")
        if only:
            tests = [t for t in tests if t[0] in only]
        pathlib.Path(str(out_file) + ".attrs").unlink(missing_ok=True)
        load_on()
        for name, method, keys0, expect, ms in tests:
          r = {"terminal": app, "style": "-", "test": name, "expect": expect}
          disturbed = 0
          stalled = 0
          while True:
            keys = keys0
            try:
                dismiss_dialogs()       # hộp thoại hệ thống hiện muộn (vd. "Python" xin quyền mạng nội bộ) chiếm phía trước
                if browser:
                    floating_dialog()
                if browser and disturbed and front() != BROWSERS[browser[0]][1]:
                    sh(["open", "-a", BROWSERS[browser[0]][0]])
                    time.sleep(1.5)
                if pid is not None and front_pid() != pid:
                    raise RuntimeError(f"ô {app} không ở phía trước (front={front()}, pid={front_pid()})")
                cold = keys.startswith("{COLD}")
                noplace = keys.startswith("{NOPLACE}")
                if cold:
                    keys = keys[len("{COLD}"):]
                if noplace:
                    keys = keys[len("{NOPLACE}"):]
                configure(method, "auto", proof="none" if cold or noplace else None)
                ensure_mode(bid, "vi")
                if browser and (browser[1] in ("slate", "wterm", "fx", "wtermev", "xterm", "xtermev", "xtermfar", "xtermtui", "xtermstream", "wtermslow", "xtermslow", "docs", "docsev", "docsslow", "docsdefer") or browser[1].startswith("docsfresh")
                                or browser[1].removesuffix("slow") in EDITORS + ("slate",)):
                    # Bài trước có thể kết thúc giữa một từ (không có dấu cách): một phím mũi tên cho bộ gõ biết từ đó đã hết —
                    # như ⏎ gửi tin hay ⌘⌫ ở ứng dụng thật — trước khi trang tự xoá ô. Không thì bài sau bắt đầu bằng "bộ gõ
                    # còn nhớ một từ mà ô đã trống", không phải kịch bản đang thử.
                    drv(bid, "{RIGHT}", 30)
                    time.sleep(0.2)
                if app == "sdl3":           # (ô thử không báo con trỏ như Tk, GTK, Emacs: ⇥ cho bộ gõ biết ô sắp khác đi)
                    drv(bid, "{TAB}", 30)
                    time.sleep(0.2)
                clear_field(out_file, web)
                if browser and browser[1].startswith("docsfresh"):
                    # Như trang vừa mở (trang của Docs ở Chromium đã phơi đoạn văn ra rồi thì chỉ tải lại mới giấu nó đi).
                    ready.unlink(missing_ok=True)
                    web.cmd = "reload"
                    if not wait_file(ready, 20):
                        raise RuntimeError("trang không tải lại được")
                    time.sleep(0.8)
                    if browser[0] == "zen":         # (Zen bật bảng "Developer Mode" ở mỗi lần tải lại một trang trên máy này: lúc nó mở thì bộ gõ không đưa được gì vào trang)
                        drv(bid, "{ESC}", 30)
                        time.sleep(0.4)
                    clear_field(out_file, web)
                elif cold and browser and browser[0] != "safari" and web:
                    reattach(web)
                if isinstance(web, _Web):
                    web.notes = []
                mark, pressed = log_mark(), key_mark()
                ev_file = pathlib.Path(str(out_file) + ".ev")
                ev_from = ev_file.stat().st_size if ev_file.exists() else 0
                if app.startswith("swing"):
                    append_events(out_file, f"=== {name}")
                marked_flag = pathlib.Path(str(out_file) + ".marked")
                marked_flag.unlink(missing_ok=True)
                raw = re.match(r"\{RAW:([^}]*)\}|\{LATE\}", keys)
                if raw and isinstance(web, _Web):
                    late_attach(bid, web, raw.group(1))
                    keys = keys[raw.end():]
                gecko_page = bool(browser and browser[0] not in CHROMIUMS and browser[0] != "safari" and web)
                for i, part in enumerate(keys.split("{BACK}")):
                    if i and browser and browser[0] != "safari" and web:
                        time.sleep(0.5)             # terminal in xong phím cuối, textarea về đúng chỗ con trỏ
                        reattach(web)
                    for j, piece in enumerate(re.split(r"\{AT:(\w:\d+)\}", part)):
                        if j % 2:
                            field, index = piece.split(":")
                            drv(bid, "{CLICK:%s,%s}" % web.spot(field, int(index)), 60)
                            time.sleep(0.25)
                        elif piece:
                            drive(bid, web.inline(piece) if web else piece, ms, out_file)
                time.sleep(0.8)
                if front() in DIALOG_APPS and disturbed < 2:
                    # Hộp thoại hệ thống bật lên GIỮA bài (máy lab: "Python" xin quyền mạng nội bộ) — mấy phím cuối rơi vào
                    # nó, trang không nhận: bài này không chấm được. Bỏ hộp thoại, gõ lại cả bài.
                    disturbed += 1
                    r["disturbed"] = disturbed
                    shot(f"{app}{'-' + tag if tag else ''}-{name}-dialog{disturbed}")
                    print(f"{app}/{name}: hộp thoại hệ thống bật lên giữa bài — gõ lại (lần {disturbed})", flush=True)
                    continue
                if isinstance(web, _FxSite):
                    web.wait_fresh()
                    web.take_timeline()
                    # Dòng đọc ra rỗng mà bài chờ có chữ: lúc đọc con trỏ của terminal đang tắt / trang vừa mất focus một nhịp
                    # (hộp thoại hệ thống bật lên — IME Lab 49998083677, ảnh chụp có đủ chữ): đọc lại thêm vài giây.
                    for _ in range(60):
                        if read_text(out_file) or not expect:
                            break
                        time.sleep(0.05)
                elif isinstance(web, _Web):
                    if browser and browser[1] == "formsslow":       # trang còn cả chục phím chưa xử lý (220 ms mỗi phím)
                        time.sleep(0.25 * len(re.sub(r"\{[^}]*\}", "", keys)) + 1.5)
                    answer = web.sync()
                    if answer is None:
                        r["sync"] = "trang không trả lời câu hỏi đọc lại"
                    else:
                        out_file.write_text(answer, encoding="utf-8")
                if web:
                    r["timeline"] = timeline(web, pressed)
                got = read_text(out_file)
                if expect is not None and "|" in expect and app.startswith("swing"):
                    got = f"{got}|{read_text(pathlib.Path(str(out_file) + '.title')) or ''}"
                if browser and expect is not None and got != expect and stalled < 2 and ms >= 20 \
                        and not any(x in keys0 for x in ("{MS:", "{STOP}", "IMESTALL")):
                    # Bài trượt mà trong lúc gõ trình duyệt đứng hình rồi nhận bù phím dồn cục: không chấm được nhịp gõ
                    # thường trên lần gõ đó — gõ lại cả bài (nhiều nhất hai lần), giữ lại lần hỏng để báo cáo.
                    stall = delivery_stall(mark, ms)
                    if stall:
                        stalled += 1
                        r.setdefault("stalls", []).append({"gap": stall[0], "burst": stall[1], "final": got})
                        print(f"{app}/{name}: trình duyệt đứng {stall[0]} s rồi {stall[1]} phím tới dồn cục — gõ lại (lần {stalled})", flush=True)
                        continue
                    # Phím lab bấm mà KHÔNG TỚI bộ gõ (trình duyệt đứng hình rồi bỏ luôn mấy phím cuối — IME Lab 50217129088,
                    # `firefox vni-optbs-raw-word`: 22 phím bấm, bộ gõ thấy 20, sau một quãng đứng 1,2 s): bài không chấm được,
                    # và bài sau bắt đầu lúc bộ gõ còn đang dở một từ. Chữ thường, ⌫ và ⌥⌫ luôn đi qua bộ gõ ở trình duyệt
                    # Chromium / Gecko, nên bộ gõ thấy ít phím hơn số đó là phím bị rơi trước khi tới nó.
                    if browser[0] != "safari":
                        sent = len(re.sub(r"\{[^}]*\}", "", keys)) + len(re.findall(r"\{(?:BS|OPTBS)\}", keys))
                        seen = ime_seen(mark, bid)["ime_keys"]
                        if seen < sent:
                            stalled += 1
                            r.setdefault("stalls", []).append({"lost": sent - seen, "final": got})
                            print(f"{app}/{name}: {sent - seen} phím không tới bộ gõ — gõ lại (lần {stalled})", flush=True)
                            drv(bid, "{RIGHT}", 30)     # bộ gõ đang dở một từ: phím mũi tên kết thúc nó trước khi gõ lại
                            time.sleep(0.2)
                            continue
                if browser and expect is not None and got != expect and disturbed < 2 and floating_dialog():
                    # Hộp thoại nổi hiện ra giữa bài (lượt 51025105853: ô nhập của xterm.js mất focus, chuỗi đang gửi rơi mất).
                    disturbed += 1
                    r["disturbed"] = disturbed
                    print(f"{app}/{name}: hộp thoại nổi giữa bài — gõ lại (lần {disturbed})", flush=True)
                    continue
                underline = used_underline(app, out_file, name)
                if app in DIRECT_APPS and "[soạn (marked)" in log_since(mark):
                    underline = r["info"] = "có phím bị soạn từng từ (gạch chân)"
                r.update({"final": got, "pass": got == expect and not underline and "\x7f" not in got,
                          "shot": shot(f"{app}{'-' + tag if tag else ''}-{name}")})
                if gecko_page:
                    # Số lần bộ gõ phải SỬA LẠI chữ đã ra dòng lệnh của terminal trong trang (rác của đường ô web hiện ra rồi
                    # mới được sửa). Bài {BACK}: phải là 0 — chỗ con trỏ đã được nhớ, từ đầu tiên phải đúng ngay (trừ lượt ép
                    # "không nhớ chỗ nào", GECKO_PROOF=none: ở đó quay lại cũng là chỗ lạ).
                    r["line_repairs"] = log_since(mark).count("sửa lại từ đang gõ trên dòng lệnh")
                    if "{BACK}" in keys0 and r["line_repairs"] and os.environ.get("GECKO_PROOF") != "none":
                        r["pass"] = False
                        r["info"] = f"có {r['line_repairs']} lần sửa lại trên dòng lệnh sau khi quay lại terminal"
                if underline:
                    r["underline"] = underline
                r.update(ime_seen(mark, None if bid == "-" else bid))
                if browser and ev_file.exists():
                    with open(ev_file, encoding="utf-8") as f:
                        f.seek(ev_from)
                        r["page_events"] = [l.strip() for l in f.read().splitlines() if l.strip()][:260]
                if browser and os.environ.get("LAB_PROBE"):
                    r["probe_log"] = [re.sub(r"^\S+ ", "", l)[:230] for l in log_since(mark).splitlines()
                                      if " đo " in l or l.split(" ", 1)[-1].startswith("đo ") or " phím " in l][:260]
                if browser:
                    r.update(web_flash(mark))
                    # Số phím đi đường "terminal trong ô web": ở trang thường phải là 0.
                    r["web_terminal_keys"] = sum("[terminal trong ô web" in l for l in log_since(mark).splitlines())
                    if browser[0] not in CHROMIUMS:
                        # Gecko: ghi lại từng phím (đường gõ, con trỏ ô báo ngay sau phím) — xem bộ đệm của nó chậm thế nào.
                        r["keys"] = [re.sub(r"^\S+ \S+ ", "", l)[:110] for l in log_since(mark).splitlines()
                                     if " phím " in l and " sel=" in l][:70]
                    # Trong trình duyệt không từ nào được soạn bằng marked text (trang vẽ gạch chân), dù chữ cuối cùng đúng: bản thử
                    # của 1.15.7 soạn cả phiên ở fx.sh trên Zen, LibreWolf mà các bài vẫn đỗ (lab 51115419117). Riêng terminal trong
                    # trang ở Safari thì soạn từng từ là cách duy nhất.
                    r["composed_keys"] = sum("[soạn (marked)" in l for l in log_since(mark).splitlines())
                    if r["composed_keys"]:
                        r["pass"] = False
                        r["info"] = f"{r['composed_keys']} phím bị soạn từng từ (gạch chân)"
                    if isinstance(web, _Web) and web.notes:
                        r["pass"] = False
                        r["info"] = "trang vẽ ra chữ có " + "; ".join(web.notes[:4])
                    if name in FLASH_NAMES and r["raw_flash"] and tag != "nosettle":
                        r["pass"] = False
                        r["info"] = f"chữ thô ra trang {r['raw_flash']} lần rồi mới được sửa"
                if app in ("swinghelper", "swingattach"):
                    # Phím nào cũng phải đi đường thay chữ qua trợ thủ (không phím nào soạn bằng marked text).
                    lines = [l for l in log_since(mark).splitlines() if " phím " in l]
                    r["helper_keys"] = sum("trợ thủ Java" in l for l in lines)
                    if any("soạn (marked)" in l for l in lines):
                        r["pass"] = False
                        r["info"] = "có phím soạn bằng marked text"
                if got != expect or (browser and r.get("raw_flash") and name in FLASH_NAMES):
                    r["trace"] = ime_trace(mark)
                    if browser:
                        r["session"] = [l.split(" ", 1)[-1][:200] for l in log_since(mark).splitlines()
                                        if "session:" in l or "hỏi đồng bộ" in l][:80]
            except Exception as e:  # noqa: BLE001
                r["error"] = str(e)
                shot(f"{app}-{name}-error")
            break
          results.append(r)
          print(f"{app}/{name}", json.dumps(r, ensure_ascii=False), flush=True)
        if app == "field":
            results += run_race(bid, out_file, ready)
    finally:
        load_off()
        ev = pathlib.Path(str(out_file) + ".events")
        suffix = f"-{tag}" if tag else ""
        if ev.exists():
            shutil.copy(ev, OUT / "logs" / f"{app}{suffix}-events.log")
        at = pathlib.Path(str(out_file) + ".attrs")
        if at.exists():
            shutil.copy(at, OUT / "logs" / f"{app}{suffix}-attrs.log")
            # Ô nhận phần đang soạn kèm thuộc tính gì (gộp các dòng giống nhau, bỏ vị trí).
            seen = sorted({re.sub(r"\[\d+,\d+\] ", "", l) for l in at.read_text(encoding="utf-8", errors="replace").splitlines() if l})
            for r in results:
                r["info"] = "ô nhận: " + " | ".join(seen)[:300]
        if proc:
            if app.startswith("swing"):
                # Bộ gõ đã tự nạp trợ thủ vào máy ảo này chưa, mất bao lâu (hay vì sao không).
                loads = [re.sub(r"^\S+ ", "", l)[:160] for l in log_since(load_mark).splitlines() if "trợ thủ Java:" in l]
                for r in results:
                    r["helper_load"] = loads
                set_java_auto(True)
            proc.terminate()
        elif browser:
            if isinstance(web, _FxSite):        # đóng phiên điều khiển trước khi tắt trình duyệt
                web.close()
                web = None
            close_browser(browser[0])
        else:
            sh(["pkill", "-f", str(FIELD_APP / "Contents/MacOS/field")])
        if web:
            web.close()
        time.sleep(1)
    return results


VSCODE = "/Applications/Visual Studio Code.app"
VSCODE_ID = "com.microsoft.VSCode"


def run_vscode(only=None, tag=None):
    """VS Code thật (ô soạn thảo dùng EditContext): gõ vào một file văn bản, đọc lại qua file (tự lưu sau 0,2 s)."""
    app = "vscode"
    if not pathlib.Path(VSCODE).exists():
        return [{"terminal": app, "test": "-", "error": "chưa cài VS Code"}]
    dismiss_dialogs()
    sh(["xattr", "-dr", "com.apple.quarantine", VSCODE])
    profile = L / "vscode-profile"
    (profile / "User").mkdir(parents=True, exist_ok=True)
    (profile / "User" / "settings.json").write_text(json.dumps({
        "files.autoSave": "afterDelay", "files.autoSaveDelay": 200, "workbench.startupEditor": "none",
        "security.workspace.trust.enabled": False, "telemetry.telemetryLevel": "off", "update.mode": "none",
        "editor.quickSuggestions": {"other": "off", "comments": "off", "strings": "off"},
        "editor.wordBasedSuggestions": "off", "editor.acceptSuggestionOnEnter": "off", "editor.autoClosingBrackets": "never",
        "editor.autoClosingQuotes": "never", "chat.commandCenter.enabled": False, "window.restoreWindows": "none",
        "workbench.tips.enabled": False, "extensions.ignoreRecommendations": True, "files.insertFinalNewline": False,
        "window.commandCenter": False, "workbench.secondarySideBar.defaultVisibility": "hidden",
    }))
    out_file = L / "vscode.txt"
    out_file.write_text("")
    sh(["open", "-na", VSCODE, "--args", f"--user-data-dir={profile}", "--disable-extensions", "--skip-welcome",
        "--skip-release-notes", "--disable-workspace-trust", "--new-window", str(out_file)])
    results = []
    try:
        for _ in range(120):
            if front() == VSCODE_ID:
                break
            time.sleep(0.5)
        else:
            shot("vscode-not-ready")
            return [{"terminal": app, "test": "-", "error": f"VS Code không ra phía trước (front={front()})"}]
        time.sleep(10)
        shot("vscode-opened")
        bid = VSCODE_ID

        def clear():
            for attempt in range(6):
                drv(bid, "{CMDA}{BS}", 60)
                for _ in range(40):
                    if read_text(out_file) == "":
                        return
                    time.sleep(0.05)
            raise RuntimeError(f"không xoá được ô VS Code (còn {read_text(out_file)!r})")

        configure("vni", "auto")
        ensure_mode(bid, "vi")
        drv(bid, "khoi dong ", 60)
        time.sleep(2)
        clear()
        load_on()
        for name, method, keys, expect, ms in [t for t in WEB_EDIT_TESTS if not only or t[0] in only]:
            r = {"terminal": app, "style": "-", "test": name, "expect": expect}
            try:
                if front() != VSCODE_ID:
                    raise RuntimeError(f"VS Code không ở phía trước (front={front()})")
                configure(method, "auto")
                ensure_mode(bid, "vi")
                clear()
                time.sleep(1.2)                     # ngừng gõ quá 1 s: từ đầu của bài bắt đầu như sau một lúc nghỉ
                mark = log_mark()
                drv(bid, keys, ms)
                time.sleep(1.2)
                got = read_text(out_file)
                r.update({"final": got, "pass": got == expect, "shot": shot(f"{app}{'-' + tag if tag else ''}-{name}")})
                r.update(ime_seen(mark, bid))
                r.update(web_flash(mark))
                flashed = name in FLASH_NAMES and r["raw_flash"]
                if flashed and tag != "nosettle":
                    r["pass"] = False
                    r["info"] = f"chữ thô ra trang {r['raw_flash']} lần rồi mới được sửa"
                if got != expect or flashed:
                    r["trace"] = [l[:200] for l in log_since(mark).splitlines()
                                  if "session:" in l or " phím " in l or "hỏi đồng bộ" in l][:100]
            except Exception as e:  # noqa: BLE001
                r["error"] = str(e)
                shot(f"{app}-{name}-error")
            results.append(r)
            print(f"{app}/{name}", json.dumps(r, ensure_ascii=False), flush=True)
    finally:
        load_off()
        sh(["pkill", "-f", "vscode-profile"])
        time.sleep(1)
    return results


# Các ô nhập KHÁC trình soạn thảo trong VS Code thật. "ta" / "ce" / "pt": ô của một extension nằm trong webview (khung chat của Claude Code, Codex…
# là loại này) — textarea, contenteditable, contenteditable="plaintext-only"; "find" ⌘F, "quick" ⌘P, "search" ⌘⇧F: ô của chính VS Code.
VSCODE_UI_KINDS = ["ta", "ce", "pt", "find", "quick", "search"]
# Trình soạn thật trong cùng khung ấy: "pm" (ProseMirror), "tiptap" (TipTap, lớp trên ProseMirror: ô soạn tin của ứng dụng Claude), "lexical", "quill", "slate" (Discord). Chỉ khi có mạng; chạy khi được gọi tên (VSCODE_UI, thu.py).
VSCODE_UI_EDITORS = ["pm", "tiptap", "lexical", "quill", "slate"]
# (Ô trong khung nhúng của VS Code là chỗ duy nhất trên lab mà ô không cho biết chỗ con trỏ trên màn hình, như ô chat của Zalo: `flash-*pause*` phải chạy ở đây. Trang thường, kể cả trong khung khác site, thì có.)
VSCODE_UI_TESTS = LAST_TESTS + [t for t in WEB_FLASH_TESTS if "pause" in t[0]] + [t for t in CARET_TESTS if t[0] in ("caret-left", "caret-left-many", "caret-left-telex", "caret-left-word", "caret-home-end")] + [
    ("ui-words", "vni", "d9a38ng ca61p tuye65t d9o61i", "đẳng cấp tuyệt đối", 110),
    ("ui-capital", "vni", "D9u1ng ro62i", "Đúng rồi", 110),
    ("ui-capital-tone", "vni", "O73 d9a6y", "Ở đây", 110),
    ("ui-cap-typo", "vni", "A8b{BS}n nhe1", "Ăn nhé", 110),
    ("ui-cap-typo-raw", "vni", "Ag{BS}2", "À", 110),
] + OVER_TESTS
# Tin gửi bằng nút bấm (trang tự xoá trắng ô bằng script, trình duyệt không được báo), tin sau mở đầu bằng một phím vốn là dấu của chữ vừa gửi: ở ô không cho biết con trỏ đứng đâu — Zalo, khung chat trong VS
# Code — tới 1.20 mất hẳn con số ấy khi macOS đã báo cú bấm. ("⏎" trong chữ mong: chỗ tin trước được gửi.) Chỗ bấm: khoảng trống dưới ba ô của trang thử; {CLICK:600,106} là cuối dòng đầu của ô "ta".
VSCODE_UI_SEND = [
    ("send-digit", "vni", "ban{WAIT500}{CLICK:500,420}{WAIT900}1 cai1 ", "ban\u23ce1 cái ", 90),
    ("send-digit-soon", "vni", "xin ban{WAIT300}{CLICK:500,420}{WAIT350}5 phu1t ", "xin ban\u23ce5 phút ", 90),
    ("send-digit-rest", "vni", "to6i d9a6y{WAIT700}{CLICK:500,420}{WAIT2600}2 ba1n ", "tôi đây\u23ce2 bán ", 90),
    ("send-one", "vni", "ban{WAIT500}{CLICK:500,420}{WAIT1200}1", "ban\u23ce1", 90),
    ("send-telex", "telex", "ban{WAIT500}{CLICK:500,420}{WAIT1200}sao ", "ban\u23cesao ", 90),
    ("send-word", "vni", "ban{WAIT500}{CLICK:500,420}{WAIT900}d9a38ng ca61p ", "ban\u23ceđẳng cấp ", 90),
    # Dấu của từ cũ rơi vào chữ thứ nhất, thứ ba, thứ tư, thứ năm của ô: ô đã trống có khi vẫn giữ một ký tự của riêng nó (ProseMirror, Lexical, Quill, Slate) và nhận lần sửa ở đó.
    ("send-at0", "vni", "o{WAIT500}{CLICK:500,420}{WAIT900}7 cai1 ", "o\u23ce7 cái ", 90),
    ("send-at2", "vni", "tha{WAIT500}{CLICK:500,420}{WAIT900}1 cai1 ", "tha\u23ce1 cái ", 90),
    ("send-at3", "vni", "nghi{WAIT500}{CLICK:500,420}{WAIT900}1 cai1 ", "nghi\u23ce1 cái ", 90),
    ("send-at4", "vni", "xin a{WAIT500}{CLICK:500,420}{WAIT900}1 cai1 ", "xin a\u23ce1 cái ", 90),
]
VSCODE_UI_CLICK = [("click-end", "vni", "xin ba{WAIT500}{CLICK:600,106}{WAIT600}5 ", "xin bạ ", 90), ("click-end-late", "vni", "xin ba{WAIT1500}{CLICK:600,106}{WAIT350}5 nha1 ", "xin bạ nhá ", 90),
                   ("click-end-first", "vni", "ba{WAIT500}{CLICK:600,106}{WAIT600}5 ", "bạ ", 90), ("click-end-third", "vni", "tho{WAIT700}{CLICK:600,106}{WAIT700}5 ", "thọ ", 90)]
VSCODE_UI_EXT = {
    "package.json": json.dumps({
        "name": "gtvlab", "version": "0.0.1", "publisher": "gtvlab", "engines": {"vscode": "^1.80.0"}, "main": "./ext.js",
        "activationEvents": ["onStartupFinished"], "contributes": {}}),
    # kind.txt: "<ô> <số thứ tự>" — đưa focus vào ô đó và xoá trắng nó; ready.txt: đã làm xong số nào; out.txt: chữ đang có trong ô.
    "ext.js": """const vscode = require('vscode'), fs = require('fs'), path = require('path');
const at = n => path.join(__dirname, n);
exports.activate = ctx => {
  let panel = null, seen = '';
  const html = `<!doctype html><body style="font:16px sans-serif;min-height:92vh">
<textarea id=ta rows=3 cols=50></textarea>
<div id=ce contenteditable=true style="border:1px solid #888;min-height:40px"></div>
<div id=pt contenteditable="plaintext-only" style="border:1px solid #888;min-height:40px;white-space:pre-wrap"></div>
<style>.ed{border:1px solid #888;min-height:40px;display:none} .ed,.ed *{white-space:pre-wrap;outline:none;margin:0}</style>
<div id=pm class=ed></div><div id=tiptap class=ed></div><div id=lexical class=ed></div><div id=quill class=ed></div><div id=slate class=ed></div>
<script>
const v = acquireVsCodeApi(), g = i => document.getElementById(i);
const nl = String.fromCharCode(10), clean = s => { while (s.endsWith(nl)) s = s.slice(0, -1); return s.split(String.fromCharCode(160)).join(' '); };
// Trình soạn thật (VSCODE_UI_EDITORS), nạp khi cần tới: ProseMirror là ô soạn tin của ứng dụng Claude.
const script = src => new Promise((ok, bad) => { const s = document.createElement('script'); s.src = src; s.onload = ok; s.onerror = bad; document.head.appendChild(s); });
const ed = {}, make = {
  pm: async host => {
    const at = 'https://esm.sh/prosemirror-', S = await import(at + 'state@1.4.3'), V = await import(at + 'view@1.33.8'), B = await import(at + 'schema-basic@1.2.3');
    const K = await import(at + 'keymap@1.2.2'), C = await import(at + 'commands@1.5.2');
    const view = new V.EditorView(host, {state: S.EditorState.create({schema: B.schema, plugins: [K.keymap(C.baseKeymap)]}),
      dispatchTransaction(tr) { view.updateState(view.state.apply(tr)); send(); }});
    return {value: () => view.state.doc.textBetween(0, view.state.doc.content.size, nl), clear: () => view.dispatch(view.state.tr.delete(0, view.state.doc.content.size)),
      focus: () => view.focus(), active: () => view.hasFocus()};
  },
  tiptap: async host => {
    const at = 'https://esm.sh/@tiptap/', T = await import(at + 'core@2.11.5'), S = await import(at + 'starter-kit@2.11.5'), P = await import(at + 'extension-placeholder@2.11.5');
    const e = new T.Editor({element: host, extensions: [S.default, P.default.configure({placeholder: 'Reply...'})], content: '', onUpdate: () => send()});
    return {value: () => e.getText({blockSeparator: nl}), clear: () => e.commands.clearContent(true), focus: () => e.commands.focus('end'), active: () => e.isFocused};
  },
  lexical: async host => {
    const L = await import('https://esm.sh/lexical@0.17.1'), R = await import('https://esm.sh/@lexical/rich-text@0.17.1?deps=lexical@0.17.1');
    const e = L.createEditor({namespace: 'lab', onError: console.error}), reset = () => { const p = L.$createParagraphNode(); L.$getRoot().clear().append(p); p.select(); };
    host.contentEditable = 'true'; e.setRootElement(host); R.registerRichText(e); e.update(reset); e.registerUpdateListener(() => send());
    return {value: () => e.getEditorState().read(() => L.$getRoot().getTextContent()), clear: () => e.update(reset, {discrete: true}), focus: () => e.focus(), active: () => document.activeElement === host};
  },
  quill: async host => {
    await script('https://cdn.jsdelivr.net/npm/quill@2.0.2/dist/quill.js');
    const e = new Quill(host, {modules: {toolbar: false}}); e.on('text-change', () => send());
    return {value: () => clean(e.getText()), clear: () => e.setText('', 'api'), focus: () => e.focus(), active: () => e.hasFocus()};
  },
  slate: async host => {
    for (const u of ['react@18.3.1/umd/react.production.min.js', 'react-dom@18.3.1/umd/react-dom.production.min.js', 'slate@0.103.0/dist/slate.js', 'slate-react@0.102.0/dist/slate-react.js']) await script('https://unpkg.com/' + u);
    const e = SlateReact.withReact(Slate.createEditor()), all = () => ({anchor: Slate.Editor.start(e, []), focus: Slate.Editor.end(e, [])});
    ReactDOM.createRoot(host).render(React.createElement(SlateReact.Slate, {editor: e, initialValue: [{type: 'paragraph', children: [{text: ''}]}], onChange: send},
      React.createElement(SlateReact.Editable, {spellCheck: false, style: {outline: 'none'}})));
    await new Promise(ok => setTimeout(ok, 400));
    return {value: () => e.children.map(n => Slate.Node.string(n)).join(nl), clear: () => { Slate.Transforms.select(e, all()); Slate.Transforms.delete(e); },
      focus: () => { try { SlateReact.ReactEditor.focus(e); } catch (x) {} }, active: () => SlateReact.ReactEditor.isFocused(e)};
  },
};
const val = e => ed[e.id] ? ed[e.id].value() : e.id === 'ta' ? e.value : clean(e.innerText);
let cur = null, sent = '';
const send = () => cur && v.postMessage({text: sent + val(cur)});
const empty = () => { if (ed[cur.id]) ed[cur.id].clear(); else if (cur.id === 'ta') cur.value = ''; else cur.textContent = ''; };
// Khoảng trống của trang là nút gửi: ô chat vẫn giữ focus, trang lấy chữ đi rồi tự xoá trắng ô bằng script.
addEventListener('mousedown', e => {
  if (!cur || e.target.closest('#ta, #ce, #pt, .ed')) return;
  e.preventDefault();
  const t = val(cur);
  setTimeout(() => { sent += t + '\\u23ce'; empty(); send(); }, 4);
});
for (const i of ['ta', 'ce', 'pt']) g(i).addEventListener('input', send);
addEventListener('message', async m => {
  const kind = m.data.kind;
  if (make[kind] && !ed[kind]) { g(kind).style.display = 'block'; ed[kind] = await make[kind](g(kind)); }
  cur = g(kind); sent = '';
  empty();
  window.focus(); (ed[kind] || cur).focus(); send();
  setTimeout(() => v.postMessage({ready: m.data.n, focus: document.hasFocus() && (ed[kind] ? ed[kind].active() : document.activeElement === cur)}), 150);
});
</script>`;
  setInterval(() => {
    let want = '';
    try { want = fs.readFileSync(at('kind.txt'), 'utf8').trim(); } catch (e) { return; }
    if (!want || want === seen) return;
    seen = want;
    const [kind, n] = want.split(' ');
    const go = () => panel.webview.postMessage({kind, n});
    if (panel) { panel.reveal(undefined, false); setTimeout(go, 250); return; }
    panel = vscode.window.createWebviewPanel('gtvlab', 'gtvlab', vscode.ViewColumn.One, {enableScripts: true, retainContextWhenHidden: true});
    panel.webview.onDidReceiveMessage(m => {
      if ('text' in m) fs.writeFileSync(at('out.txt'), m.text);
      if ('ready' in m) fs.writeFileSync(at('ready.txt'), m.ready + ' ' + m.focus);
    });
    panel.webview.html = html;
    setTimeout(go, 1500);
  }, 100);
};
"""}


def run_vscode_ui(only=None, tag=None):
    """Khung chat của extension (webview) và các ô tìm kiếm trong VS Code thật."""
    app = "vscodeui"
    if not pathlib.Path(VSCODE).exists():
        return [{"terminal": app, "test": "-", "error": "chưa cài VS Code"}]
    dismiss_dialogs()
    sh(["xattr", "-dr", "com.apple.quarantine", VSCODE])
    profile, ext, work = L / "vscodeui-profile", L / "vscodeui-ext", L / "vscodeui-work"
    for d in (profile / "User", ext, work):
        d.mkdir(parents=True, exist_ok=True)
    for f, body in VSCODE_UI_EXT.items():
        (ext / f).write_text(body, encoding="utf-8")
    (work / "a.txt").write_text("")
    (profile / "User" / "settings.json").write_text(json.dumps({
        "workbench.startupEditor": "none", "security.workspace.trust.enabled": False, "telemetry.telemetryLevel": "off", "update.mode": "none",
        "window.restoreWindows": "none", "workbench.tips.enabled": False, "extensions.ignoreRecommendations": True, "chat.commandCenter.enabled": False,
        "window.commandCenter": False, "workbench.secondarySideBar.defaultVisibility": "hidden", "editor.find.seedSearchStringFromSelection": "never",
    }))
    sh(["open", "-na", VSCODE, "--args", f"--user-data-dir={profile}", f"--extensionDevelopmentPath={ext}", "--disable-extensions", "--skip-welcome",
        "--skip-release-notes", "--disable-workspace-trust", "--new-window", str(work)])
    results, serial = [], 0
    try:
        for _ in range(160):
            if front() == VSCODE_ID:
                break
            time.sleep(0.5)
        else:
            shot("vscodeui-not-ready")
            return [{"terminal": app, "test": "-", "error": f"VS Code không ra phía trước (front={front()})"}]
        time.sleep(12)
        shot("vscodeui-opened")
        bid = VSCODE_ID

        def enter(kind):
            nonlocal serial
            if kind in ("ta", "ce", "pt", *VSCODE_UI_EDITORS):
                serial += 1
                (ext / "kind.txt").write_text(f"{kind} {serial}")
                for _ in range(120):
                    if (read_text(ext / "ready.txt") or "").startswith(f"{serial} "):
                        return
                    time.sleep(0.05)
                raise RuntimeError(f"ô {kind} không sẵn sàng ({read_text(ext / 'ready.txt')!r})")
            drv(bid, {"find": "{ESC}{CMDF}", "quick": "{ESC}{CMDP}", "search": "{CMDSHIFT:F}"}[kind], 60)
            time.sleep(0.7)
            drv(bid, "{CMDA}{BS}", 60)
            time.sleep(0.4)

        def value(kind):
            if kind in ("ta", "ce", "pt", *VSCODE_UI_EDITORS):
                return read_text(ext / "out.txt")
            subprocess.run(["pbcopy"], input="\u2205".encode("utf-8"), check=False, env={**os.environ, "LANG": "en_US.UTF-8"})     # (ô trống thì ⌘C không chép gì)
            drv(bid, "{CMDA}{CMDC}", 60)
            time.sleep(0.4)
            return subprocess.run(["pbpaste"], capture_output=True, env={**os.environ, "LANG": "en_US.UTF-8"}).stdout.decode("utf-8", "replace")

        configure("vni", "auto")
        enter("ta")
        ensure_mode(bid, "vi")
        load_on()
        for kind in os.environ.get("VSCODE_UI", " ".join(VSCODE_UI_KINDS)).split():
            if kind in ("find",):
                sh(["open", "-a", VSCODE, str(work / "a.txt")])      # ⌘F cần một trình soạn thảo đang mở
                time.sleep(2)
            for name, method, keys, expect, ms in VSCODE_UI_TESTS + (VSCODE_UI_SEND if kind in ("ta", "ce", "pt", *VSCODE_UI_EDITORS) else []) + (VSCODE_UI_CLICK if kind == "ta" else []):
                if only and name not in only:
                    continue
                r = {"terminal": f"{app}-{kind}", "style": "-", "test": name, "expect": expect}
                try:
                    if front() != VSCODE_ID:
                        raise RuntimeError(f"VS Code không ở phía trước (front={front()})")
                    configure(method, "auto")
                    ensure_mode(bid, "vi")
                    enter(kind)
                    time.sleep(1.2)
                    mark = log_mark()
                    drv(bid, keys, ms)
                    time.sleep(1.0)
                    r.update(ime_seen(mark, bid))
                    r.update(web_flash(mark))
                    lines = log_since(mark).splitlines()
                    r["caret_hidden"] = sum("(không có trên màn hình)" in l for l in lines)
                    r["shot"] = shot(f"{app}-{kind}-{name}")
                    got = value(kind)
                    r.update({"final": got, "pass": got == expect and "\x7f" not in (got or "")})
                    if not r["pass"]:
                        r["trace"] = [l.split(" ", 1)[-1][:220] for l in lines if "session:" in l or " phím " in l or "hỏi đồng bộ" in l or "nuốt phím" in l][:90]
                except Exception as e:  # noqa: BLE001
                    r["error"] = str(e)
                    shot(f"{app}-{kind}-{name}-error")
                results.append(r)
                print(f"{app}-{kind}/{name}", json.dumps(r, ensure_ascii=False), flush=True)
    finally:
        load_off()
        sh(["pkill", "-f", "vscodeui-profile"])
        time.sleep(1)
    return results


def run_race(bid, out_file, ready):
    """Rời ô (sang Finder) rồi kích hoạt lại và gõ NGAY khi nó lên phía trước, nhiều lần."""
    method, keys, expect, ms = RACE
    configure(method, "auto")
    ensure_mode(bid, "vi")
    out = []
    for i in range(int(os.environ.get("RACE_REPEAT", "12"))):
        r = {"terminal": "field", "style": "-", "test": f"race-{i + 1}", "expect": expect}
        try:
            sh(["open", "-a", "Finder"])
            for _ in range(60):
                if front() == "com.apple.finder" and not ready.exists():
                    break
                time.sleep(0.05)
            time.sleep(0.5)
            mark = log_mark()
            sh(["open", "-a", str(FIELD_APP)])
            for _ in range(400):
                if front() == bid:
                    break
                time.sleep(0.005)
            drv(bid, keys, ms)
            time.sleep(0.8)
            got = read_text(out_file)
            r.update({"final": got, "pass": got == expect, "trace": ime_trace(mark)})
            r.update(ime_seen(mark, bid))
            if got != expect:
                r["shot"] = shot(f"field-race-{i + 1}")
        except Exception as e:  # noqa: BLE001
            r["error"] = str(e)
        out.append(r)
        print(f"field/race-{i + 1}", json.dumps(r, ensure_ascii=False), flush=True)
    return out


def run_deaf():
    """Ô vừa mở, đang bận 0,3 giây đúng lúc chế độ V/E hay nguồn gõ đổi: macOS bỏ qua bước mở phiên nhập, biểu tượng hiện V mà gõ ra số tới khi ô mất focus (tìm ra 27/12/2026).
    GTV phải tự nối lại trong chưa đầy hai giây, trước khi có phím nào được gõ. `toggle`: GTV tự đổi chế độ; `outside`: một công cụ chọn; `from-abc`: ứng dụng mở lúc máy ở ABC rồi một
    công cụ chọn GTV; `own`: GTV tự về từ ABC (như sau khi mở khoá máy), ô không bận — phải gắn được ngay.
    `restart*` (`DEAF_WAYS`): GTV khởi động lại — như lúc nó tự cập nhật — khi ô đã có phiên với nó: ngay dưới tay, lúc ứng dụng ở phía sau, nhiều lần liền,
    hay kèm một vòng qua ABC. (28/12/2026: ứng dụng của người dùng gõ ra số mãi sau nhiều lần GTV bị khởi động lại.)"""
    out, file, d = [], L / "deaf.txt", "com.gtv.inputmethod.GTV"
    exe = str(FIELD_APP / "Contents/MacOS/field")

    def fresh(source):
        sh(["pkill", "-f", exe])
        time.sleep(0.4)
        sh([str(L / "is"), "select", source])
        for f in (file, pathlib.Path(str(file) + ".ready")):
            f.unlink(missing_ok=True)
        sh(["open", "-na", str(FIELD_APP), "--args", str(file)])
        for _ in range(100):
            if pathlib.Path(str(file) + ".ready").exists() and front() == FIELD_ID:
                break
            time.sleep(0.05)
        time.sleep(0.8)

    def inside(steps):
        sh(["defaults", "write", d, "labSelect", "-string", steps])
        sh(["notifyutil", "-p", "com.gtv.lab.select"])

    def busy_change(way, mode):
        sh(["notifyutil", "-p", "com.gtv.lab.stall"])
        time.sleep(0.03)
        if way == "toggle":
            inside("toggle")
        else:
            sh([str(L / "is"), "select", f"{d}.{mode}"])

    configure("vni", "auto")
    for i in range(int(os.environ.get("DEAF_REPEAT", "8"))):
        for way in os.environ.get("DEAF_WAYS", "toggle outside from-abc own").split():
            r = {"terminal": "deaf", "style": "-", "test": f"{way}-r{i + 1}", "expect": "á"}
            try:
                mark = log_mark()
                if way == "from-abc":
                    fresh("com.apple.keylayout.ABC")
                    drv(FIELD_ID, "x", 40)
                    busy_change(way, "vi")
                elif way == "own":
                    fresh(f"{d}.vi")
                    drv(FIELD_ID, "x", 40)
                    sh([str(L / "is"), "select", "com.apple.keylayout.ABC"])
                    time.sleep(0.4)
                    drv(FIELD_ID, "x", 40)
                    inside("enter")
                elif way.startswith("restart"):
                    fresh(f"{d}.vi")
                    drv(FIELD_ID, "x", 40)
                    time.sleep(0.3)
                    for _ in range(12 if way == "restart-many" else 1):
                        if way == "restart-away":
                            sh(["open", "-a", "Finder"])
                            time.sleep(0.6)
                        if way == "restart-abc":
                            sh([str(L / "is"), "select", "com.apple.keylayout.ABC"])
                            time.sleep(0.3)
                        sh(["pkill", "-x", "GTVInput"])
                        time.sleep(0.9)
                        if way == "restart-abc":
                            sh([str(L / "is"), "select", f"{d}.vi"])
                    if way == "restart-away":
                        sh(["open", str(FIELD_APP)])
                        time.sleep(0.6)
                else:
                    fresh(f"{d}.vi")
                    drv(FIELD_ID, "x", 40)
                    busy_change(way, "en")
                    time.sleep(1.4)
                    busy_change(way, "vi")
                time.sleep(0.6 if way == "own" else 1.8)
                drv(FIELD_ID, " a1", 90)
                time.sleep(0.6)
                got = read_text(file)
                lines = log_since(mark)
                r.update({"final": got.split(" ")[-1] if got else got, "source": current_source(), "rejoined": lines.count("chọn lại để nó gắn")})
                r["pass"] = r["final"] == "á" and r["source"].endswith(".vi")
                if not r["pass"]:
                    r["trace"] = [l.split(" ", 1)[-1][:160] for l in lines.splitlines() if re.search(r"phím \d|gắn|setValue|bộ gõ đổi|Server", l)][:60]
                    r["shot"] = shot(f"deaf-{way}-{i + 1}")
            except Exception as e:  # noqa: BLE001
                r["error"] = str(e)
            out.append(r)
            print(f"deaf/{r['test']}", json.dumps(r, ensure_ascii=False), flush=True)
    sh(["pkill", "-f", exe])
    sh(["defaults", "delete", d, "labSelect"])
    sh([str(L / "is"), "select", f"{d}.vi"])
    return out


def run_deafways():
    """So các cách đưa GTV trở lại một ô đang điếc (GTV không tự chọn lại xen vào): `abc` máy đang ở ABC; `gtv` máy đã ở GTV mà ô điếc (một công cụ vừa chọn từ ngoài). DEAFWAYS=1."""
    out, file, d = [], L / "deaf.txt", "com.gtv.inputmethod.GTV"
    exe = str(FIELD_APP / "Contents/MacOS/field")
    ways = {"abc": ["tis:vi", "client:vi", "tis:en,tis:vi", "abc,tis:vi"], "gtv": ["client:en,client:vi", "client:vi", "tis:en,tis:vi", "abc,tis:vi"]}
    if os.environ.get("DEAFWAYS") not in (None, "", "0", "1"):
        ways = json.loads(os.environ["DEAFWAYS"])

    def inside(steps):
        sh(["defaults", "write", d, "labSelect", "-string", steps])
        sh(["notifyutil", "-p", "com.gtv.lab.select"])

    def attached(lines):
        now = [l for l in lines.splitlines() if f"activateServer {FIELD_ID}" in l or f"deactivateServer {FIELD_ID}" in l or f"setValue {d}." in l and FIELD_ID in l]
        return bool(now) and "deactivateServer" not in now[-1]

    configure("vni", "auto")
    sh(["defaults", "write", d, "labNoRejoin", "-bool", "YES"])
    sh(["pkill", "-f", exe]); time.sleep(0.4)
    sh([str(L / "is"), "select", f"{d}.vi"])
    file.unlink(missing_ok=True); pathlib.Path(str(file) + ".ready").unlink(missing_ok=True)
    sh(["open", "-na", str(FIELD_APP), "--args", str(file)])
    time.sleep(3)
    count, times = {}, {}
    for i in range(int(os.environ.get("DEAFWAYS_REPEAT", "8"))):
        for state, list_ in ways.items():
            for way in list_:
                sh([str(L / "is"), "select", "com.apple.keylayout.ABC"]); time.sleep(0.5)
                if state == "gtv":
                    m = log_mark(); sh([str(L / "is"), "select", f"{d}.vi"]); time.sleep(0.5)
                    if attached(log_since(m)):
                        count.setdefault((state, "(không điếc)"), [0, 0])[1] += 1; continue
                m = log_mark(); t0 = time.time(); inside(way); time.sleep(1.0)
                lines = log_since(m); k = count.setdefault((state, way), [0, 0]); k[1] += 1
                ok = attached(lines); k[0] += ok
                at = [float(l.split(" ", 1)[0]) - t0 for l in lines.splitlines() if f"activateServer {FIELD_ID}" in l and "deactivate" not in l]
                if ok and at: times.setdefault((state, way), []).append(round(1000 * at[-1]))
    for (state, way), (a, b) in count.items():
        r = {"terminal": "deafways", "style": state, "test": way, "final": f"{a}/{b}", "expect": None, "control": True, "info": str(times.get((state, way), []))}
        out.append(r); print("deafways", json.dumps(r, ensure_ascii=False), flush=True)
    for k in ("labSelect", "labNoRejoin"):
        sh(["defaults", "delete", d, k])
    sh(["pkill", "-f", exe]); sh([str(L / "is"), "select", f"{d}.vi"])
    return out


def run_modes():
    """Chế độ V/E phải cố định: đổi ứng dụng / hệ thống chọn lại GTV không được làm đổi chế độ;
    người dùng tự đổi thì theo."""
    out = []
    def check(name, expect):
        time.sleep(1.2)
        got = current_source().rsplit(".", 1)[-1]
        out.append({"terminal": "modes", "style": "-", "test": name, "expect": expect, "final": got,
                    "pass": got == expect, "shot": shot(f"modes-{name}")})
        print("modes", name, got, flush=True)
    term = TERMINALS["terminal"]
    mark = log_mark()
    sh(["open", "-a", term[1]])
    # Chờ GTV thật sự gắn vào ô của Terminal (dòng activateServer trong log) rồi thêm 1,5 s. Terminal ở phía trước (lsappinfo)
    # chưa đủ: khởi động lạnh thì cửa sổ hiện muộn, macOS khôi phục chế độ Terminal đã nhớ sau thao tác của lab và GTV coi đó
    # là người dùng chọn (lab 42044377600, 42057042497).
    for _ in range(150):
        if front() == term[0] and f"activateServer {term[0]}" in log_since(mark):
            break
        time.sleep(0.1)
    time.sleep(1.5)
    sh([DRV, "-", "20", "{TAPCTRL}{IS:en}"])
    check("start-en", "en")
    for app in ["/System/Applications/TextEdit.app", "/System/Library/CoreServices/Finder.app", term[1]]:
        sh(["open", "-a", app]); check("switch-" + pathlib.Path(app).stem, "en")
    # Ô mật khẩu: secure input bật, hệ thống chuyển sang ABC; rời ô mật khẩu thì hệ thống chọn lại GTV ở chế độ
    # chính "vi" -> GTV giữ "en"
    sh([DRV, "-", "20", "{SECURE:on}{IS:abc}{WAIT800}{SECURE:off}{IS:vi}"]); check("password-return-keeps-en", "en")
    # Người dùng tự chọn ABC rồi tự chọn "Tiếng Việt (GTV)" trong menu bộ gõ -> theo
    sh([DRV, "-", "20", "{TAPCTRL}{IS:abc}{WAIT1000}{TAPCTRL}{IS:vi}"]); check("user-abc-then-vi", "vi")
    # Chiều ngược lại: đang "vi", từ ABC chọn "English (GTV)" -> theo
    sh([DRV, "-", "20", "{TAPCTRL}{IS:abc}{WAIT1000}{TAPCTRL}{IS:en}"]); check("user-abc-then-en", "en")
    # Người dùng tự đổi (không đổi ứng dụng): theo
    time.sleep(1.0)
    sh([DRV, "-", "20", "{TAPCTRL}{IS:vi}"]); check("user-switch-to-vi", "vi")
    for app in ["/System/Applications/TextEdit.app", term[1]]:
        sh(["open", "-a", app]); check("switch-vi-" + pathlib.Path(app).stem, "vi")
    # Đổi ứng dụng rồi 0,3 s sau người dùng chọn "English (GTV)" (⌃Space, 🌐…) -> theo, không bị đảo lại
    sh(["open", "-a", "/System/Applications/TextEdit.app"]); time.sleep(0.3)
    sh([DRV, "-", "20", "{TAPCTRL}{IS:en}"]); check("user-switch-right-after-app-switch", "en")
    # Lỗi người dùng gặp (macOS 27, Burp): vừa đổi ứng dụng xong bấm ⇧ / ⌘ / ⌥ (gõ chữ hoa, ⌘V, ⌥⌫…) đúng lúc hệ thống chọn
    # lại chế độ nó nhớ cho ứng dụng đó — GTV coi là người dùng chọn, gõ ra số / không dấu. Phím đó không phải thao tác chọn
    # bộ gõ: GTV phải giữ chế độ.
    def switch_then(app, bid, keys):
        """Đổi sang `app`, và ngay khi GTV được gắn vào ô của nó (dòng activateServer trong log) thì gõ `keys` — trong
        khoảng GTV còn coi lần chọn chế độ là của hệ thống (0,6 s sau khi gắn)."""
        m = log_mark()
        sh(["open", "-a", app])
        for _ in range(400):
            if f"activateServer {bid}" in log_since(m):
                break
            time.sleep(0.01)
        sh([DRV, "-", "5", keys])
    time.sleep(1.0)
    sh([DRV, "-", "20", "{TAPCTRL}{IS:vi}"]); check("back-to-vi", "vi")
    switch_then(term[1], term[0], "{TAPSHIFT}{IS:en}"); check("shift-after-app-switch-keeps-vi", "vi")
    switch_then("/System/Applications/TextEdit.app", "com.apple.TextEdit", "{TAB}{IS:en}")
    check("tab-after-app-switch-keeps-vi", "vi")
    # Đối chứng: cùng lúc đó mà người dùng bấm ⌃ (⌃Space) thì là họ chọn — theo.
    switch_then(term[1], term[0], "{TAPCTRL}{IS:en}"); check("ctrl-after-app-switch-follows", "en")
    # Từ ABC chọn lại một chế độ của GTV, lặp nhiều lần: macOS gắn GTV vào ô rồi mới báo chế độ người dùng chọn — GTV không
    # được chọn đè chế độ cũ, lời báo cho lần GTV tự chọn không phải người dùng chọn (lab 42055281996, có lúc mới gặp).
    for i in range(int(os.environ.get("MODES_REPEAT", "3"))):
        for target in ("vi", "en"):
            sh([DRV, "-", "20", "{TAPCTRL}{IS:abc}{WAIT1000}{TAPCTRL}{IS:" + target + "}"])
            check(f"user-abc-then-{target}-{i + 1}", target)
    if os.environ.get("MODES_ONLY") != "lock":
        out += run_hotkey_modes(term, check, out)
        out += run_slip_modes(term, check, switch_then)
    out += run_lock_modes(term, check)
    sh(["pkill", "-x", "TextEdit"])
    return out


def run_lock_modes(term, check):
    """"Khoá ở Tiếng Việt" (người dùng, 26/12/2026: "phải đảm bảo tuyệt đối không nhảy mode nữa"): không phím tắt, ứng dụng, công cụ hay chính macOS nào đưa GTV sang tiếng Anh hay bỏ
    máy lại ở ABC. Và khi KHÔNG khoá: ô mật khẩu đẩy máy sang ABC thì GTV tự quay về, còn ABC do người dùng chọn thì để yên."""
    out, d = [], "com.gtv.inputmethod.GTV"
    textedit, finder = "/System/Applications/TextEdit.app", "/System/Library/CoreServices/Finder.app"
    def lock(on):
        sh(["defaults", "write", d, "vietnameseLock", "-bool", "true" if on else "false"]); sh(["notifyutil", "-p", "com.gtv.lab.reload"]); time.sleep(0.4)
    def go(app): sh(["open", "-a", app]); time.sleep(1.2)
    def do(keys): sh([DRV, "-", "20", keys])
    def types(name, keys, want):
        """Gõ thật vài phím rồi đếm xem có phím nào đi ở chế độ tiếng Anh không."""
        mark = log_mark()
        sh([DRV, "-", "60", keys]); time.sleep(0.4)
        lines = [l for l in log_since(mark).splitlines() if " phím " in l]
        got = f"{len(lines) > 0}/{sum('chế độ E' in l for l in lines)}"
        out.append({"terminal": "modes", "style": "-", "test": name, "expect": want, "final": got, "pass": got == want, "info": "bộ gõ có nhận phím / số phím đi ở chế độ tiếng Anh"})
        print("modes", name, got, flush=True)
    # --- Không khoá: chỉ quay về từ ABC do ô mật khẩu để lại.
    lock(False); go(term[1])
    if not current_source().endswith(".vi"): do("{TAPCTRL}{IS:vi}"); time.sleep(1)
    do("{SECURE:on}{IS:abc}{WAIT800}{SECURE:off}"); check("password-left-abc-comes-back", "vi")
    do("{TAPCTRL}{IS:abc}{WAIT2500}"); got = current_source()
    out.append({"terminal": "modes", "style": "-", "test": "user-abc-stays", "expect": "ABC", "final": got, "pass": "gtv" not in got.lower()})
    print("modes user-abc-stays", got, flush=True)
    do("{TAPCTRL}{IS:en}"); check("before-lock-en", "en")
    # --- Khoá.
    lock(True); check("lock-turns-to-vi", "vi")
    for i, keys in enumerate(("{TOGGLE}", "{TOGGLE:20}", "{TOGGLE:200}", "{TOGGLE}{TOGGLE}{TOGGLE}")): do(keys); check(f"lock-hotkey-{i + 1}", "vi")
    types("lock-types-after-hotkey", "{TOGGLE}d9a ", "True/0")
    do("{IS:en}"); check("lock-tool-picks-en", "vi")
    do("{TAPCTRL}{IS:en}"); check("lock-user-picks-en", "vi")
    types("lock-types-after-en", "{TAPCTRL}{IS:en}d9a ", "True/0")
    do("{TAPCTRL}{IS:abc}"); check("lock-abc-comes-back", "vi")
    do("{IS:abc}"); check("lock-tool-picks-abc", "vi")
    do("{SECURE:on}{IS:abc}{WAIT1500}{SECURE:off}"); check("lock-password-comes-back", "vi")
    for i in range(3):
        for app in (textedit, finder, term[1]): sh(["open", "-a", app]); time.sleep(0.25)
        check(f"lock-app-hopping-{i + 1}", "vi")
    for i, gap in enumerate((60, 220, 380)): go(textedit); do("{CMDSHIFT:c}{WAIT%d}{CMDTAB}" % gap); check(f"lock-copylink-cmdtab-{i + 1}", "vi")
    go(term[1]); do("{SWITCHBACK}"); go(textedit); check("lock-switcher-back", "vi")
    do("{CMDTAB:SHIFT}"); check("lock-cmdtab-shift", "vi")
    # Tiến trình bộ gõ chết rồi được dựng lại, đang ở ứng dụng khác.
    KILLS.append(1); go(textedit); sh(["pkill", "-x", "GTVInput"]); go(term[1]); types("lock-after-restart", "d9a ", "True/0"); check("lock-after-restart-mode", "vi")
    # Giành đi giành lại với một công cụ cứ chọn tiếng Anh: chữ vẫn là tiếng Việt, và bộ gõ không chọn lại mãi.
    mark = log_mark(); do("{IS:en}" * 12); time.sleep(0.6); held = log_since(mark).count("đang khoá ở Tiếng Việt")
    types("lock-under-attack", "d9a ", "True/0"); print("modes lock-under-attack: từ chối", held, "lần", flush=True)
    # --- Bỏ khoá: mọi thứ như cũ.
    lock(False); time.sleep(6)
    if not current_source().endswith(".vi"): do("{TAPCTRL}{IS:vi}"); time.sleep(1)
    do("{TOGGLE}"); check("unlock-hotkey-works", "en")
    do("{TOGGLE}"); check("unlock-hotkey-back", "vi")
    return out


def run_slip_modes(term, check, switch_then):
    """Lỗi người dùng báo 2026-12-22: "không dùng LockIME thì GTV tiếng Việt hay bị nhảy sang GTV English khi chuyển sang app
    khác". Sổ của LockIME trên máy họ: mỗi lần nhảy bắt đầu bằng chính phím tắt ⌘⇧ của GTV, dưới 1 s trước một lần chuyển ứng
    dụng (⌘Tab bấm hụt thành ⌘⇧); và GTV giành lại chế độ với LockIME nhiều lần mỗi giây tới khi LockIME bỏ cuộc."""
    out = []
    textedit = "/System/Applications/TextEdit.app"
    def to_vi():
        for _ in range(4):
            if current_source().endswith(".vi"):
                return
            sh([DRV, "-", "20", "{TOGGLE}"])
            time.sleep(0.5)
    sh(["open", "-a", term[1]]); time.sleep(1.5)
    to_vi()
    time.sleep(1.0)
    # Bấm hụt: ⌘⇧, nhả, ⌘ lại, sang ứng dụng khác — chưa gõ gì.
    for i in range(2):
        sh([DRV, "-", "20", "{TOGGLE}{TAPCMD}"]); sh(["open", "-a", textedit])
        check(f"slip-then-switch-keeps-vi-{i + 1}", "vi")
        sh([DRV, "-", "20", "{TOGGLE}{TAPCMD}"]); sh(["open", "-a", term[1]])
        check(f"slip-then-switch-back-keeps-vi-{i + 1}", "vi")
        to_vi()
    # Như trên mà ứng dụng đang rời bận: lần nhấn lại ⌘ không tới bộ gõ.
    sh([DRV, "-", "20", "{TOGGLE}{BUSYFRONT}{TAPCMD}"]); sh(["open", "-a", textedit]); check("slip-in-a-busy-app-keeps-vi", "vi")
    sh(["open", "-a", term[1]]); time.sleep(1.5)
    to_vi()
    # Đối chứng: đổi thật rồi mới sang ứng dụng khác (không ⌘ ngay sau đó; hay đã gõ ở chế độ mới) — giữ tiếng Anh.
    sh([DRV, "-", "20", "{TOGGLE}{WAIT1500}{TAPCMD}"]); sh(["open", "-a", textedit]); check("toggle-then-switch-later-keeps-en", "en")
    sh([DRV, "-", "20", "{TOGGLE}"]); check("toggle-back-to-vi", "vi")
    sh([DRV, "-", "60", "{TOGGLE}ls {TAPCMD}"]); sh(["open", "-a", term[1]]); check("toggle-type-then-switch-keeps-en", "en")
    sh([DRV, "-", "20", "{TOGGLE}"]); check("toggle-back-to-vi-2", "vi")
    # Phím tắt ⌘⇧+chữ của ứng dụng (⌘⇧C chép địa chỉ trang ở Zen — thao tác của người dùng ngay trước mỗi lần chế độ nhảy; ở
    # TextEdit nó mở / đóng bảng màu): không phải phím tắt đổi chế độ, dù bộ gõ không thấy phím chữ. (⌘⇧Z thì không dùng được: chưa
    # có gì để làm lại thì TextEdit đưa phím Z cho bộ gõ — bản cũ cũng đạt.) Ở lượt "coarse" không có đồng hồ HID
    # nào cho phím giả — đúng như máy đang được điều khiển từ xa: bản cũ đổi sang tiếng Anh ở mỗi lần bấm.
    sh(["open", "-a", textedit]); time.sleep(1.5)
    to_vi(); time.sleep(0.8)
    for i in range(3):
        sh([DRV, "-", "20", "{CMDSHIFT:c}"]); check(f"cmdshift-letter-keeps-vi-{i + 1}", "vi")
        to_vi()
    sh([DRV, "-", "20", "{CMDSHIFT:c}{WAIT250}{TAPCMD}"]); sh(["open", "-a", term[1]]); check("cmdshift-letter-then-switch-keeps-vi", "vi")
    to_vi()
    # Máy người dùng 23/12/2026: ba lần chế độ nhảy, đều là ⌘⇧C ở Zen rồi ⌘Tab sang terminal sau 0,2 – 0,5 giây; và quy tắc "bấm hụt" đã tự tắt vĩnh viễn
    # ở đó từ trước (`hotkeySlipGuard` = 0, do 1.15.7 ghi). Đổi nhịp để ⌘ rơi vào mọi chỗ so với mốc nửa giây của bộ đếm.
    d = "com.gtv.inputmethod.GTV"
    sh(["defaults", "write", d, "hotkeySlipGuard", "-bool", "false"])
    for i, gap in enumerate((60, 140, 220, 300, 380)):
        sh(["open", "-a", textedit]); time.sleep(1.3)
        to_vi(); time.sleep(0.4)
        sh([DRV, "-", "20", "{CMDSHIFT:c}{WAIT" + str(gap) + "}{CMDTAB}"]); check(f"copylink-then-cmdtab-keeps-vi-{i + 1}", "vi")
        to_vi()
    for i in range(2):
        sh(["open", "-a", textedit]); time.sleep(1.3)
        to_vi(); time.sleep(0.4)
        sh([DRV, "-", "20", "{TOGGLE}{TAPCMD}"]); sh(["open", "-a", term[1]]); check(f"slip-with-the-old-switch-off-keeps-vi-{i + 1}", "vi")
        to_vi()
    sh(["defaults", "delete", d, "hotkeySlipGuard"])
    sh(["open", "-a", term[1]]); time.sleep(1.2)
    sh(["open", "-a", textedit]); time.sleep(1.2)
    # Bấm ⌘⇧ chậm (giữ 200 ms) rồi gõ ngay: có tác dụng từ phím đầu tiên, dù còn chờ đối chiếu.
    mark = log_mark()
    sh([DRV, "-", "60", "{TOGGLE:200}d9a "])
    time.sleep(0.3)
    raw = sum("chế độ E, đi thẳng" in l and " phím " in l for l in log_since(mark).splitlines())
    out.append({"terminal": "modes", "style": "-", "test": "slow-tap-applies-to-the-next-key", "expect": "4", "final": str(raw),
                "pass": raw == 4, "info": "số phím đi ở chế độ tiếng Anh ngay sau phím tắt"})
    print("modes", "slow-tap-applies-to-the-next-key", raw, flush=True)
    check("slow-tap-then-typing", "en")
    sh([DRV, "-", "20", "{CMDSHIFT:c}"]); check("cmdshift-letter-keeps-en", "en")
    sh([DRV, "-", "20", "{TOGGLE:250}"]); check("slow-tap-back-to-vi", "vi")
    to_vi()
    sh(["open", "-a", term[1]]); time.sleep(1.2)
    # ⌘Tab rồi chạm ⇧ trước khi nhả ⌘: không phải phím tắt đổi chế độ.
    for i in range(2):
        sh([DRV, "-", "20", "{CMDTAB:SHIFT}"]); check(f"cmdtab-shift-keeps-vi-{i + 1}", "vi")
        to_vi()
    # Bảng chuyển ứng dụng nuốt phím Tab (BetterCmdTab, máy người dùng 24/12/2026 22:33): ⌘ giữ sẵn gần một giây, chạm ⇧, thả ra là sang ứng dụng khác.
    for i in range(2):
        sh([DRV, "-", "20", "{SWITCHBACK}"]); sh(["open", "-a", textedit]); check(f"switcher-back-keeps-vi-{i + 1}", "vi")
        to_vi()
        sh([DRV, "-", "20", "{SWITCHBACK}"]); sh(["open", "-a", term[1]]); check(f"switcher-back-again-keeps-vi-{i + 1}", "vi")
        to_vi()
    # Công cụ giữ bộ gõ (như LockIME): đổi sang tiếng Anh ngay sau khi chuyển ứng dụng, lúc GTV đang giữ chế độ của mình —
    # GTV phải nhường, không giành nhau mãi.
    for app, bid in ((textedit, "com.apple.TextEdit"), (term[1], term[0])):
        lock = subprocess.Popen([str(L / "is"), "lock", "com.gtv.inputmethod.GTV.vi", "6"], stdout=subprocess.PIPE, text=True)
        lock.stdout.readline()
        mark = log_mark()
        switch_then(app, bid, "{TOGGLE}")
        again = int((lock.communicate(timeout=20)[0] or "0").strip() or 0)
        name = pathlib.Path(app).stem
        check(f"locker-wins-{name}", "vi")
        out.append({"terminal": "modes", "style": "-", "test": f"locker-fight-{name}", "expect": "≤4", "final": str(again),
                    "pass": again <= 4, "info": f"số lần công cụ giữ bộ gõ phải chọn lại; GTV nhường: {log_since(mark).count('thôi giành')}"})
        print("modes", f"locker-fight-{name}", again, flush=True)
        to_vi()
    return out


def run_hotkey_modes(term, check, checked):
    """Lỗi người dùng gặp ở bản gốc: đổi V/E bằng phím tắt ⌘⇧ của GTV, đổi ứng dụng rồi quay lại — chế độ tự nhảy. Đổi bằng ⌘⇧
    thật rồi đổi qua lại các ứng dụng: chế độ phải giữ nguyên, và không ô nào phát lại chế độ cũ (dòng "giữ chế độ" trong log:
    lần GTV phải chọn lại chế độ của nó).
    (Lab 44067817184 đã thử đổi chế độ qua `IMKTextInput.selectMode` kèm TISSelectInputSource: hai đường chọn chồng nhau làm hệ
    thống báo lại chế độ cũ ngay sau phím tắt, đổi sang tiếng Anh không ăn — bỏ. Chỉ TISSelectInputSource: 0 lần phát lại.)"""
    apps = ["/System/Applications/TextEdit.app", term[1], "/System/Library/CoreServices/Finder.app", term[1]]
    out = []
    sh(["open", "-a", term[1]])
    time.sleep(1.5)
    mark = log_mark()
    for i in range(2):
        for target in ("en", "vi"):
            for _ in range(3):
                if current_source().endswith("." + target):
                    break
                sh([DRV, "-", "20", "{TOGGLE}"])
                time.sleep(0.4)
            check(f"hotkey-{target}-{i + 1}", target)
            for app in apps:
                sh(["open", "-a", app])
                check(f"hotkey-{target}-{i + 1}-to-{pathlib.Path(app).stem}", target)
    log = log_since(mark)
    replays = log.count("giữ chế độ")
    (OUT / "logs" / "modes-hotkey.log").write_text(
        "\n".join(l for l in log.splitlines() if re.search(r"setValue|bộ gõ đổi|giữ chế độ|chế độ ->|toggle|activateServer", l)))
    out.append({"terminal": "modes", "style": "-", "test": "hotkey-replays", "expect": "0", "final": str(replays),
                "pass": replays == 0, "info": "số lần ô phát lại chế độ cũ"})
    print("modes", "hotkey-replays", replays, flush=True)
    return out


def run_suite(key, bid, style, delay, method, repeat):
    """Các bài của một kiểu gõ trên một terminal; bài capture có kết quả mong đợi thì chạy `repeat` lần."""
    configure(method, style, delay)
    tests = [("capture", t) for t in CAPTURE if t[1] == method]
    if method == "vni":
        tests.append(("capture", ("keys-seen", "vni", KEYS_SEEN, None, 120)))
    if shutil.which("fish"):
        tests += [("fish", t) for t in FISH if t[1] == method]
    out = []
    load_on()
    for kind, (name, _, keys, expect, ms) in tests:
        reps = repeat if kind == "capture" and expect is not None else 1
        for i in range(reps):
            tag = name + (f"-d{delay}" if delay is not None else "") + (f"-r{i + 1}" if reps > 1 else "")
            r = {"terminal": key, "style": style, "test": tag, "expect": expect}
            try:
                run = run_capture if kind == "capture" else run_fish
                r.update(run(key, bid, f"{style}-{tag}", method, keys, expect, ms))
            except Exception as e:  # noqa: BLE001
                r["error"] = str(e)
                shot(f"{key}-{style}-{tag}-error")
            out.append(r)
            print(f"{style}/{tag}", json.dumps({k: v for k, v in r.items() if k != "raw"}, ensure_ascii=False), flush=True)
    load_off()
    return out


def gtv_starts():
    """GTV đã khởi động mấy lần (nhật ký Debug). Trong lúc chạy các bài không ai tắt nó: thêm một lần là nó đã chết giữa chừng — phím ở ứng
    dụng đang mở đi thẳng tới khi người dùng đổi ứng dụng (lượt 51009927093, Zen: 83 phím liền không tới bộ gõ)."""
    try:
        return GTV_LOG.read_text(errors="replace").count("khởi động, phiên bản")
    except OSError:
        return 0


def preflight():
    """Gõ thử ở ô thường của lab trước cả lượt. GTV không nhận phím (chưa được bật, máy ảo hỏng) thì dừng ngay: cả trăm hàng chữ thô vừa mất
    một tiếng máy vừa trông như một lỗi thật (lab 51106905086, máy Intel)."""
    for _ in range(2):
        part = run_app_suite("field", only={"vni-words"})
        if part and all(r.get("pass") for r in part):
            return
    shot("preflight")
    print(f"::error::GTV không nhận phím trên máy này: {part}")
    sys.exit(1)


def main():
    (OUT / "logs").mkdir(parents=True, exist_ok=True)
    preflight()
    starts = gtv_starts()
    # Lượt đo: ở mỗi phím vào ô web, bản Debug ghi trang trả lời gì về các ký tự quanh con trỏ (`labRectProbe`).
    if os.environ.get("RECT_PROBE") == "1":
        sh(["defaults", "write", "com.gtv.inputmethod.GTV", "labRectProbe", "-bool", "true"])
    else:
        sh(["defaults", "delete", "com.gtv.inputmethod.GTV", "labRectProbe"])
    # XTERM=off: lượt đối chứng — bộ gõ không nhận ra terminal trong ô web ở ứng dụng nào (đường ô web như 1.14.1).
    # XTERM_FORWARDS=1: coi mọi ô web như ô của Orca (ứng dụng duy nhất còn được gõ kiểu terminal trong ô web) — ô thường
    # không được nhận ký tự xoá. (Từ 1.14.4 terminal xterm.js nguyên bản — `vscodeterm` — không còn được nhận ra: dấu hiệu
    # "ô không có con trỏ trên màn hình" cũng có ở ô chat thường của ZCode.)
    # SWALLOW=all: theo dõi ô nuốt phím (terminal vẽ trong trang, `SwallowedKeysWatch`) ở mọi ô web Chromium — Chrome thay
    # cho trình duyệt thật; SWALLOW=off: lượt đối chứng, không theo dõi ở đâu cả (đường ô web như 1.15.4). Không đặt: như
    # bản phát hành (chỉ Helium).
    # LAB_PROBE=digits: mỗi phím số chạy một thí nghiệm (`PROBE_TESTS`); LAB_PROBE=term: mọi ô web được gõ kiểu terminal.
    if os.environ.get("LAB_PROBE") in ("digits", "term", "own"):
        sh(["defaults", "write", "com.gtv.inputmethod.GTV", "labProbe", "-string", os.environ["LAB_PROBE"]])
    else:
        sh(["defaults", "delete", "com.gtv.inputmethod.GTV", "labProbe"])
    # ATTACH_RESUME=off: lượt đối chứng — không gõ tiếp vào chữ cái đã lọt ra ngoài trước khi ô WebKit được gắn.
    if os.environ.get("ATTACH_RESUME") == "off":
        sh(["defaults", "write", "com.gtv.inputmethod.GTV", "labNoAttachResume", "-bool", "YES"])
    else:
        sh(["defaults", "delete", "com.gtv.inputmethod.GTV", "labNoAttachResume"])
    # PLAIN_CARETS="15 21": ở ứng dụng Electron của lab đã gặp ô giữ chữ có con trỏ cao như vậy (`PlainCarets`), nên terminal cao đúng bằng thế phải tự chứng tỏ nó là terminal. (Người rà, 02/01/2027: chương trình tự vẽ con trỏ của nó thì từng
    # nằm nguyên con số mãi.)
    if os.environ.get("PLAIN_CARETS"):
        heights = "".join(f"<real>{h}</real>" for h in os.environ["PLAIN_CARETS"].split())
        sh(["defaults", "write", "com.gtv.inputmethod.GTV", "plainCarets", "-dict", "com.gtv.lab.electron", f"<array>{heights}</array>"])
    if os.environ.get("SWALLOW") in ("all", "off"):
        sh(["defaults", "write", "com.gtv.inputmethod.GTV", "labSwallow", "-string", os.environ["SWALLOW"]])
    else:
        sh(["defaults", "delete", "com.gtv.inputmethod.GTV", "labSwallow"])
    for flag, on in (("labNoXterm", os.environ.get("XTERM") == "off"),
                     ("labXtermForwards", os.environ.get("XTERM_FORWARDS") == "1"),
                     # XTERM_KEEP_PROOF=1: phím tắt ⌘ / click không bỏ bằng chứng "ô không giữ chữ" — đo riêng lớp "hỏi trang
                     # trước lần sửa đầu của từ" khi bằng chứng cũ của terminal còn nguyên lúc focus đã sang ô thường.
                     ("labKeepProof", os.environ.get("XTERM_KEEP_PROOF") == "1"),
                     # MARKED_PROBE=1: lượt đo — ô soạn bằng marked text còn báo marked text không, ở từng mốc sau mỗi phím.
                     ("labMarkedProbe", os.environ.get("MARKED_PROBE") == "1")):
        sh(["defaults", "write", "com.gtv.inputmethod.GTV", flag, "-bool", "true"] if on
           else ["defaults", "delete", "com.gtv.inputmethod.GTV", flag])
    # LAB_DEFAULTS="tên=giá trị …": công tắc riêng của một lượt đo / đối chứng, chỉ bản Debug đọc (vd. labGlyph=1).
    for pair in os.environ.get("LAB_DEFAULTS", "").split():
        name, value = pair.split("=", 1)
        sh(["defaults", "write", "com.gtv.inputmethod.GTV", name, *(["-bool", "true"] if value == "1" else ["-string", value])])
    (L / "fd" / "suoddms-quickstart-6.0.23.tar").mkdir(parents=True, exist_ok=True)
    shutil.copy(HERE / "capture.py", L / "c.py")
    subprocess.run(["pbcopy"], input=PASTE, text=True, check=False)
    terms = os.environ.get("TERMS", "terminal ghostty rex muxy herdr kitty wezterm iterm2").split()
    methods = os.environ.get("METHODS", "vni telex").split()
    styles = os.environ.get("STYLES", "marked inline deferred direct").split()
    # Lặp các bài capture để đo lỗi thỉnh thoảng mới gặp; Ghostty (kiểu deferred) chạy với từng độ trễ gửi.
    repeat = int(os.environ.get("REPEAT", "1"))
    delays = os.environ.get("DEFER_DELAYS", "").split()
    # COUNTER_MODES: "auto" = GTV tự nhận biết bộ đếm sự kiện (macOS 26: cập nhật ngay); "coarse" = ép chế độ của macOS 27
    # (bộ đếm chỉ công bố mỗi 0,5 s: không dùng sổ phím, chỉ đọc trạng thái phím / nút chuột) — máy GitHub chưa có macOS 27.
    # Mỗi terminal chỉ mở một lần, chạy lần lượt các chế độ (mở lại iTerm2 lần hai hay kẹt hộp thoại).
    counter_modes = os.environ.get("COUNTER_MODES", "auto").split()

    def set_counter_mode(mode):
        d = "com.gtv.inputmethod.GTV"
        if mode == "auto":
            sh(["defaults", "delete", d, "counterMode"])
        else:
            sh(["defaults", "write", d, "counterMode", "-string", mode])
        sh(["notifyutil", "-p", "com.gtv.lab.reload"])
        time.sleep(0.4)
        return "" if mode == "auto" else f"·{mode}"

    results = []
    for key in terms:
        if key not in TERMINALS or not pathlib.Path(TERMINALS[key][1]).exists():
            results.append({"terminal": key, "test": "-", "error": "chưa cài"})
            continue
        bid = None
        try:
            bid = open_terminal(key)
            shot(f"{key}-opened")
            if key == "tern" and os.environ.get("TERNPROBE"):
                tern_probe(bid, results)
                if os.environ["TERNPROBE"] in ("2", "3"):
                    continue
            for counter_mode in counter_modes:
                suffix = set_counter_mode(counter_mode)
                part = []
                try:
                    for style in styles:
                        for delay in (delays if key == "ghostty" and delays else [None]):
                            for method in methods:
                                part += run_suite(key, bid, style, delay, method, repeat)
                    if os.environ.get("FIELDS", "1") == "1" and counter_mode == counter_modes[0]:
                        configure("vni", styles[0])
                        part += probe_fields(key, bid)
                    if key == "tern" and counter_mode == counter_modes[0]:
                        part += tern_extra(bid, styles[0])
                    if key == "orca":
                        part += orca_plain_field()
                        part += orca_new_terminal()
                        # Các bài ghi chú để focus ở một ghi chú: mở terminal mới cho lượt kế tiếp (lab 46415463347: lượt
                        # "coarse" gõ lệnh chạy capture.py vào ghi chú).
                        drv(bid, "{CMDT}", 30)
                        time.sleep(4)
                except Exception as e:  # noqa: BLE001
                    part.append({"terminal": key, "test": "-", "error": str(e)})
                    shot(f"{key}{suffix}-fatal")
                for r in part:
                    r["terminal"] = r.get("terminal", key) + suffix
                results += part
        except Exception as e:  # noqa: BLE001
            results.append({"terminal": key, "test": "-", "error": str(e)})
            shot(f"{key}-fatal")
        finally:
            close_terminal(key)

    # Ứng dụng thường cũng chạy từng chế độ bộ đếm: ô web trên macOS 27 khác macOS 26.
    for counter_mode in counter_modes:
        suffix = set_counter_mode(counter_mode)
        for app in os.environ.get("APPS", "field blind swing swingattach chrome").split():
            for attempt in range(2):
                try:
                    part = run_vscode() if app == "vscode" else run_vscode_ui() if app == "vscodeui" else run_rustcord() if app == "rustcord" else run_app_suite(app)
                    break
                except Exception as e:  # noqa: BLE001
                    part = [{"terminal": app, "test": "-", "error": str(e)}]
                    shot(f"{app}{suffix}-fatal{attempt or ''}")
                    # (Máy ảo Intel: Helium tự thoát ngay sau lần mở đầu tiên — lab 51123727331. Mở lại thì chạy.)
                    print(f"{app}{suffix}: {e} — chạy lại cả loạt bài", flush=True)
                    time.sleep(3)
            for r in part:
                r["terminal"] = r.get("terminal", app) + suffix
            results += part

    # Đối chứng cho các bài "không chữ thô ra trang": cùng bài đó với bộ gõ KHÔNG hỏi trang đồng bộ (cách cũ) — phải thấy chữ thô
    # ra trang (`raw_flash` > 0) thì bài thử mới thật sự bắt được lỗi người dùng báo. Chỉ ghi lại, không chấm.
    for app in os.environ.get("NOSETTLE_APPS", "").split():
        set_counter_mode(counter_modes[0])
        set_settle(False)
        try:
            part = run_vscode(only=FLASH_NAMES, tag="nosettle") if app == "vscode" \
                else run_app_suite(app, only=FLASH_NAMES, tag="nosettle")
        except Exception as e:  # noqa: BLE001
            part = [{"terminal": app, "test": "-", "error": str(e)}]
        finally:
            set_settle(True)
        for r in part:
            r["terminal"] = r.get("terminal", app) + "-nosettle"
            r["control"] = True
            r["expect_final"] = r.get("expect")
            r["expect"] = None
            r.pop("pass", None)
        results += part

    # Đối chứng cho Gecko: cùng các bài đó với ô web của Firefox / Zen đi đường gõ trực tiếp cũ — gõ nhanh / trang chậm phải thấy
    # từ mất dấu như người dùng báo (2026-11-26), thì kết quả của đường mới mới có nghĩa. Chỉ ghi lại, không chấm.
    for app in os.environ.get("GECKODIRECT_APPS", "").split():
        set_counter_mode(counter_modes[0])
        set_gecko_direct(True)
        try:
            part = run_app_suite(app, tag="direct")
        except Exception as e:  # noqa: BLE001
            part = [{"terminal": app, "test": "-", "error": str(e)}]
        finally:
            set_gecko_direct(False)
        for r in part:
            r["terminal"] = r.get("terminal", app) + "-direct"
            r["control"] = True
            r["expect_final"] = r.get("expect")
            r["expect"] = None
            r.pop("pass", None)
        results += part

    # Đo riêng câu hỏi "ký tự ở điểm này": hỏi nó TRƯỚC câu hỏi chỗ con trỏ. Ở trang chậm (chromeslow) câu nào chờ trang thì mất
    # cỡ 100 ms — biết chắc câu nào là rào thật. Chấm như thường.
    for app in os.environ.get("INDEXFIRST_APPS", "").split():
        set_counter_mode(counter_modes[0])
        set_settle(True, probe="index-first")
        try:
            part = run_vscode(only=FLASH_NAMES, tag="idx") if app == "vscode" else run_app_suite(app, tag="idx")
        except Exception as e:  # noqa: BLE001
            part = [{"terminal": app, "test": "-", "error": str(e)}]
        finally:
            set_settle(True)
        for r in part:
            r["terminal"] = r.get("terminal", app) + "-idx"
        results += part

    # Đo: bộ gõ gắn thuộc tính kiểu nào cho phần đang soạn thì ô nhận được gì (bản Debug, `labComposing`). "plain" = chuỗi thường.
    d = "com.gtv.inputmethod.GTV"
    for recipe in os.environ.get("COMPOSE_RECIPES", "").split():
        if recipe == "plain":
            sh(["defaults", "delete", d, "labComposing"])
        else:
            sh(["defaults", "write", d, "labComposing", "-string", recipe])
        sh(["notifyutil", "-p", "com.gtv.lab.reload"])
        time.sleep(0.4)
        for app in os.environ.get("COMPOSE_APPS", "blind swing").split():
            try:
                part = run_app_suite(app, only={"vni-punct"}, tag=recipe)
            except Exception as e:  # noqa: BLE001
                part = [{"terminal": app, "test": "-", "error": str(e)}]
            for r in part:
                r["terminal"] = f"{r.get('terminal', app)}@{recipe}"
            results += part
    sh(["defaults", "delete", d, "labComposing"])
    sh(["notifyutil", "-p", "com.gtv.lab.reload"])

    if os.environ.get("DEAFWAYS", "0") not in ("", "0"):
        try:
            if not (FIELD_APP / "Contents/MacOS/field").exists():
                build_field_app()
            results += run_deafways()
        except Exception as e:  # noqa: BLE001
            results.append({"terminal": "deafways", "test": "-", "error": str(e)})

    if os.environ.get("DEAF", "0") == "1":
        try:
            if not (FIELD_APP / "Contents/MacOS/field").exists():
                build_field_app()
            results += run_deaf()
        except Exception as e:  # noqa: BLE001
            results.append({"terminal": "deaf", "test": "-", "error": str(e)})

    if os.environ.get("MODES_TEST", "1") == "1":
        for counter_mode in counter_modes:
            suffix = set_counter_mode(counter_mode)
            try:
                part = run_modes()
            except Exception as e:  # noqa: BLE001
                part = [{"terminal": "modes", "test": "-", "error": str(e)}]
            for r in part:
                r["terminal"] = r.get("terminal", "modes") + suffix
            results += part
    set_counter_mode("auto")
    died = max(0, gtv_starts() - max(starts, 1) - len(KILLS))            # (bài khoá tự tắt nó: không tính)
    results.append({"terminal": "gtv", "style": "-", "test": "never-died", "expect": "0", "final": str(died), "pass": died == 0,
                    "info": f"GTV khởi động lại {died} lần giữa chừng" if died else ""})
    (OUT / "results.json").write_text(json.dumps(results, ensure_ascii=False, indent=1))
    rows = ["| terminal | kiểu | bài | kết quả | shell nhận | xoá tách rời | ghi chú |", "|---|---|---|---|---|---|---|"]
    for r in results:
        ok = "lỗi" if "error" in r else "ghi" if r.get("control") else ("✅" if r.get("pass") else "❌")
        split = f"{r.get('edits_split', '')}/{r.get('edits', '')}" if "edits" in r else ""
        note = r.get("error", "") or ("mong đợi: " + r["expect"] if not r.get("pass") and r.get("expect") is not None
                                      and r.get("final") != r["expect"] else "")
        if r.get("underline"):
            note = (note + "; " if note else "") + "ô vẽ gạch chân"
        if r.get("info"):
            note = (note + "; " if note else "") + r["info"]
        rows.append(f"| {r['terminal']} | {r.get('style', '')} | {r['test']} | {ok} | `{r.get('final', '')}` | {split} | {note} |")
    md = "\n".join(rows)
    (OUT / "summary.md").write_text(md + "\n")
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as f:
            f.write("## IME Lab\n\n" + md + "\n")
    print(md)


if __name__ == "__main__":
    main()
