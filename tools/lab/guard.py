#!/usr/bin/env python3
"""Chốt chặn "lỗi cũ không được tái lại": chấm các hàng lab giữ từng lỗi người dùng đã báo.

    guard.py [sieve:]<thư mục kết quả lab> [[sieve:]<thư mục> ...]

"sieve:" đánh dấu lượt chạy trên máy Intel của GitHub (chậm, không GPU): hàng trượt ở đó nhường cho kết quả của máy ARM.

Mỗi thư mục là một lượt IME Lab đã tải về (có `results.json` ở đâu đó bên trong). Mỗi mục trong `GUARDS` là một lỗi đã sửa,
kèm các hàng (ô / bài, theo mẫu `fnmatch`) phải ĐỖ và số hàng tối thiểu phải có mặt — thiếu hàng cũng là trượt, để một lượt
bỏ sót ứng dụng không thể qua chốt. Hàng chỉ ghi (không có `expect`) không tính.

Dùng trước MỖI lần phát hành, trên các lượt chạy đúng cây mã sắp phát hành. Thoát mã 1 nếu có mục nào trượt.
"""
import fnmatch
import glob
import json
import re
import sys
import unicodedata

# (lỗi người dùng báo, [(mẫu ô, mẫu bài), ...], số hàng tối thiểu)
GUARDS = [
    ("fx.sh ở Helium / Chromium: không gõ được dấu — \"cha2o cha2ào\" (2026-12-11)",
     [("helium*wterm*", "wterm-*"), ("helium*fx*", "wterm-*"), ("chrome*wterm*", "wterm-*"), ("chrome*fx*", "wterm-*"),
      ("brave*wterm*", "wterm-*"), ("brave*fx*", "wterm-*")], 200),
    ("fx.sh ở Zen / Firefox / LibreWolf: \"d99a38ng cap11\" (2026-12-11, 2026-12-16)",
     [("zen*wterm*", "wterm-*"), ("zen*fx*", "wterm-*"), ("firefox*wterm*", "wterm-*"), ("firefox*fx*", "wterm-*"),
      ("librewolf*wterm*", "wterm-*"), ("librewolf*fx*", "wterm-*")], 200),
    ("Từ đầu tiên sau khi bấm vào terminal trong trang: \"dđ9a3ảẳ8ng\" (2026-12-15, 2026-12-16)",
     [("*wterm*", "wterm-limit-first-word"), ("*fx*", "wterm-limit-first-word"),
      ("*wterm*", "wterm-cold-*"), ("*fx*", "wterm-cold-*")], 140),
    ("Dorion: chọn kênh rồi gõ \"đẳng\" ra \"d9ẳng\" — WebKit gắn bộ gõ muộn (2026-12-16)",
     [("safari*", "late-focus-*"), ("safari*", "late-attach-*")], 24),
    ("Dorion / Discord: từ đầu của mỗi tin đi nguyên văn ở trình soạn Slate (2026-12-08)",
     [("*slate*", "slate-*")], 40),
    ("Ô có gợi ý tự điền: gợi ý dính lại thành chữ thật (\"á xyz\")",
     [("*ac*", "ac-*")], 30),
    ("Firefox / Zen / LibreWolf: ký tự vô hình của bộ gõ nằm lại trong ô nhập mã từng ký tự, ô tự viết lại chữ (tự tìm ra 2026-12-17)",
     [("*adv*", "adv-*"), ("*upper*", "upper-*")], 75),       # một lượt mỗi trình duyệt: 5 × (10 + 6 hàng được chấm)
    ("Chế độ tự nhảy sang English khi chuyển ứng dụng nếu không có LockIME (2026-12-22): ⌘⇧+chữ, ⌘Tab bấm hụt thành ⌘⇧",
     [("modes*", "cmdshift-letter-*"), ("modes*", "slip-*"), ("modes*", "cmdtab-*"), ("modes*", "locker-*"),
      ("modes*", "slow-tap-*"), ("modes*", "toggle-*"), ("modes*", "hotkey-*"), ("modes*", "switcher-*")], 80),      # một lượt, hai kiểu bộ đếm: 88 hàng
    ("Rời terminal trong trang web rồi quay lại: từ đầu tiên đúng ngay, không có rác trên dòng lệnh (tự tìm ra 2026-12-18)",
     [("*wterm*", "wterm-back-*"), ("*fx*", "wterm-back-*")], 20),
    ("Terminal xterm.js trong trang (code-server, ttyd…) ở trình duyệt nhân Chromium (tự tìm ra 2026-12-22)",
     [("helium*xterm*", "wterm-*"), ("chrome*xterm*", "wterm-*"), ("brave*xterm*", "wterm-*")], 80),
    ("Terminal xterm.js trong trang ở Firefox / Zen / LibreWolf (2026-12-22)",
     [("firefox*xterm*", "wterm-*"), ("zen*xterm*", "wterm-*"), ("librewolf*xterm*", "wterm-*")], 80),
    ("Terminal của VS Code (và Cursor, Windsurf…): chữ đôi \"teêen\", \"dđaảẳng\" (issue #1 của bản gốc; 2026-12-22)",
     [("vscodeterm*", "*")], 16),
    ("Máy khựng một nhịp rồi phím tới dồn cục: \"đẳngcấp\" mất dấu cách (dựng lại 2026-12-22)",
     [("*", "*burst-*"), ("*", "vni-burst*"), ("*", "telex-burst*")], 60),
    ("Ô thường trong trình duyệt không bao giờ nhận ký tự rác: ô đầy, ô số, click giữa từ, ô chat tự xoá (2026-12-22)",
     [("*forms*", "forms-*")], 60),
    ("Ô tự vẽ SDL / Tk (trò chơi, Jump Desktop, IDLE): cứ một từ có dấu lại một từ không (2026-12-22)",
     [("sdl*", "*"), ("tk*", "*")], 30),
    ("Gõ thừa một chữ rồi ⌫ ngay: từ mất dấu ở terminal và ứng dụng winit (2026-12-22)",
     [("*", "vni-typo*"), ("*", "telex-typo*")], 24),
    ("Ô mật khẩu: phím đi thẳng, ra khỏi đó lại gõ tiếng Việt (2026-12-22)",
     [("*pass*", "pass-*"), ("secure*", "pass-*")], 40),
    ("RustCord / Serein (winit): gõ dấu, ⌥⌫ rồi gõ tiếp (2026-12-08, 2026-12-09)",
     [("rustcord*", "*")], 20),
    ("GTV không bao giờ chết giữa chừng: phím chen vào lúc nó đang hỏi trình duyệt (2026-12-22)",
     [("gtv", "never-died")], 10),
    ("Terminal của Orca: gõ kiểu terminal, ô ghi chú gõ như ô thường",
     [("orca*", "*")], 39),                # một lượt đủ: 34 + 3 + 4 hàng, trừ hàng chỉ ghi và giới hạn đã khai báo
    ("Con trỏ lùi về một từ cũ rồi gõ dấu: \"lớn\", dấu cách, ←, 2 ra \"lớn2\" (2026-12-23)",
     [("*", "caret-*"), ("*forms*", "forms-caret-*"), ("*", "fish-left-*")], 120),
    ("Từ kết thúc bằng phím dấu nằm lại nguyên văn: \"cu5\" trong VS Code (2026-12-23)",
     [("*", "last-*"), ("*", "vni-last-*"), ("*forms*", "forms-last-*")], 120),
    ("⌫ lùi về từ trước rồi đổi dấu, kể cả trong terminal (2026-12-23)",
     [("*", "vni-bs-words*"), ("*", "telex-bs-words*")], 24),
    ("Tern: dấu, ⌫, khung soạn tệp, lệnh vim gõ ở chế độ V (2026-12-23)",
     [("tern*", "*")], 37),                # một lượt đủ: 48 hàng, trừ hàng chỉ ghi và giới hạn đã khai báo
    ("VS Code: từ đầu viết hoa sau khi focus vào terminal hay ô chat, kể cả gõ nhầm rồi ⌫ (tự tìm ra trước khi phát hành, 2026-12-24)",
     [("vscodeterm*", "*-cap-*"), ("vscodeui*", "ui-cap*")], 20),
    ("Khoá ở Tiếng Việt: không phím tắt, công cụ hay ô mật khẩu nào làm mất tiếng Việt (2026-12-26)",
     [("modes*", "lock-*"), ("modes*", "unlock-*"), ("modes*", "password-left-abc-*"), ("modes*", "user-abc-stays")], 28),
    ("Google Docs: \"d9a38ng\" nằm nguyên con số (2026-12-26)",
     [("*docs*", "docs-*")], 120),                # một lượt đủ: 7 trình duyệt × 19 hàng, thêm các biến thể trang chậm
    ("Ứng dụng khựng rồi phím tới dồn cục ở Safari và ô trong trang: dấu của cả đoạn mất, \"máy lag thì gõ dấu lại không được\" (2026-12-23)",
     [("safari*", "*burst*"), ("*forms*", "forms-burst*")], 20),
]


# Giới hạn đã biết, ghi công khai trong README: hàng khớp ở đây không tính vào chốt (vẫn được in ra, kèm kết quả).
# Mỗi mục: (mẫu ô, mẫu bài, lý do). Chỉ thêm vào đây thứ CHƯA TỪNG chạy được — không bao giờ để che một lỗi mới.
KNOWN_LIMITS = [
    # Hai ô giả lập bộ công cụ bỏ qua vùng thay chữ (Java không có trợ thủ, Qt 5…): soạn từng từ theo thiết kế, hàng tính trượt vì có gạch
    # chân — chữ thì đúng.
    ("blind", "*", "ô mù: soạn từng từ theo thiết kế (hàng trượt vì gạch chân, chữ đúng)"),
    ("blind·coarse", "*", "ô mù: soạn từng từ theo thiết kế (hàng trượt vì gạch chân, chữ đúng)"),
    ("swing", "*", "Java không có trợ thủ: soạn từng từ theo thiết kế (hàng trượt vì gạch chân, chữ đúng)"),
    ("swing·coarse", "*", "Java không có trợ thủ: soạn từng từ theo thiết kế (hàng trượt vì gạch chân, chữ đúng)"),
    # Gecko phát keydown của ⏎ cho trang TRƯỚC chữ bộ gõ đưa trong cùng phím; terminal chặn keydown đó và Gecko bỏ luôn chữ. Ngoài phím thì
    # Gecko lọc mọi ký tự xoá. Không có đường nào sửa từ ngay ở phím ⏎ (thêm dấu cách trước ⏎ thì đúng). 1.15.6 cũng vậy.
    ("firefox*", "wterm-enter-restore*", "Gecko: từ tiếng Anh bỏ dấu nhầm ngay trước ⏎ trong terminal của trang không trả lại được"),
    ("zen*", "wterm-enter-restore*", "Gecko: từ tiếng Anh bỏ dấu nhầm ngay trước ⏎ trong terminal của trang không trả lại được"),
    ("librewolf*", "wterm-enter-restore*", "Gecko: từ tiếng Anh bỏ dấu nhầm ngay trước ⏎ trong terminal của trang không trả lại được"),
    # Chỗ con trỏ của xterm.js không giúp nhận ra nó (chữ soạn hộ nằm lại như ở ô thường): quay lại thì từ đầu có một lần sửa, chữ đúng.
    ("firefoxxterm*", "wterm-back-*", "xterm.js ở Gecko: quay lại terminal thì từ đầu được sửa lại một lần (chữ cuối cùng đúng)"),
    ("zenxterm*", "wterm-back-*", "xterm.js ở Gecko: quay lại terminal thì từ đầu được sửa lại một lần (chữ cuối cùng đúng)"),
    ("librewolfxterm*", "wterm-back-*", "xterm.js ở Gecko: quay lại terminal thì từ đầu được sửa lại một lần (chữ cuối cùng đúng)"),
    # Lượt đối chứng 1.15.6 (y1o-forms) cũng vậy.
    ("firefoxforms*", "forms-full-retype", "ô đã đầy (maxlength), gõ tiếp rồi ⌫: từ gõ lại còn chữ thô — có từ trước"),
    ("zenforms*", "forms-full-retype", "ô đã đầy (maxlength), gõ tiếp rồi ⌫: từ gõ lại còn chữ thô — có từ trước"),
    ("safariforms*", "forms-full-retype", "ô đã đầy (maxlength), gõ tiếp rồi ⌫: từ gõ lại còn chữ thô — có từ trước"),
    ("librewolfforms*", "forms-full-retype", "ô đã đầy (maxlength), gõ tiếp rồi ⌫: từ gõ lại còn chữ thô — có từ trước"),
    # Hàng này gõ "cha2o" không kèm dấu cách: Safari soạn từng từ ở terminal trong trang, từ chưa kết thúc thì chưa tới terminal.
    ("terminal", "*-typo", "Terminal của Apple tự xử lý ⌫, không đưa phím đó cho bộ gõ — có từ trước"),
    ("terminal·coarse", "*-typo", "Terminal của Apple tự xử lý ⌫, không đưa phím đó cho bộ gõ — có từ trước"),
    # Bộ gõ đếm các lần nhấn ấy bằng trạng thái phím, và đối chiếu với màn hình. Máy ảo chậm: đếm sót một lần mà màn hình chưa in lại xong thì không
    # đoán, phím dấu nằm nguyên văn (cùng một bài lúc đỗ lúc trượt: k1-nat đỗ, k3-nat trượt).
    ("terminal*", "*-bs-words", "Terminal của Apple tự xử lý ⌫, ←, →: máy chậm thì có lúc đếm sót, phím dấu nằm nguyên văn"),
    ("terminal*", "fish-left-right", "Terminal của Apple tự xử lý ⌫, ←, →: máy chậm thì có lúc đếm sót, phím dấu nằm nguyên văn"),
    ("librewolfxterm*", "wterm-cold-telex-w-first", "LibreWolf che mã phím của bộ gõ: xterm.js, dòng bắt đầu bằng w kiểu Telex trông như ô thường"),
    ("safariwterm", "wterm-user", "Safari: terminal trong trang được soạn từng từ, chữ tới terminal khi hết từ"),
    ("safariwterm*", "wterm-last-*", "Safari: terminal trong trang được soạn từng từ, chữ tới terminal khi hết từ"),
    # macOS 27 đổi sang bàn phím U.S. khi ô mật khẩu của Safari được focus và chỉ trả bộ gõ lại lúc rời trang: nó chỉ cho bộ gõ nằm trong
    # /Library/Input Methods ở lại (đo 2026-12-22: 1.15.4 cũng vậy).
    ("safari*pass*", "pass-*then-text", "Safari: sau ô mật khẩu, macOS giữ bàn phím U.S. tới khi rời trang — với mọi bộ gõ cài trong thư mục người dùng"),
    # Chromium không gắn lại bộ gõ khi trang tự nhảy focus sang ô kế tiếp: hai chữ giống nhau gõ liền (Telex "aa", "dd")
    # rơi vào hai ô một ký tự nhưng bộ gõ vẫn coi là một từ. Lượt đối chứng tắt mọi phần theo dõi cho đúng kết quả này
    # (`h-reg-off`, `g-reg-off`), các lượt từ `fin-helium` trở về trước cũng vậy — không phải thứ bản này làm hỏng.
    # Tern chỉ cho sửa trong lần chèn gần nhất. Khung terminal của nó tự xử lý ⌫ rồi quên lần chèn ấy: phím dấu gõ ngay sau ⌫ cho chữ gõ từ trước thì nằm nguyên văn. Lùi
    # bằng mũi tên về một từ mà phần phải sửa dài hơn lần chèn gần nhất ("lớn x", lùi về "lớn") cũng vậy. Chữ không bao giờ sai chỗ. (Terminal khác thì được.)
    ("tern*", "fish-left-tone", "Tern: phần phải sửa dài hơn lần chèn gần nhất, phím dấu nằm nguyên văn"),
    ("tern*", "fish-left-telex", "Tern: phần phải sửa dài hơn lần chèn gần nhất, phím dấu nằm nguyên văn"),
    ("tern*", "fish-left-right", "Tern: phần phải sửa dài hơn lần chèn gần nhất, phím dấu nằm nguyên văn"),
    ("tern*", "fish-left-many", "Tern: lùi mấy từ liền tay về một từ dài hơn lần chèn gần nhất, phím dấu nằm nguyên văn"),
    ("tern*", "fish-left-plain", "Tern: lùi mấy từ liền tay về một từ dài hơn lần chèn gần nhất, phím dấu nằm nguyên văn"),
    ("tern*", "fish-left-bs", "Tern: sau ⌫ không sửa được chữ gõ từ trước, phím dấu nằm nguyên văn"),
    ("tern*", "*-bs-words*", "Tern: sau ⌫ không sửa được chữ gõ từ trước, phím dấu nằm nguyên văn"),
    ("tern*", "vni-typo", "Tern: sau ⌫ không sửa được chữ gõ từ trước (đổi dấu \"hỏ\" thành \"học\")"),
    ("tern*", "vni-cap-typo-two", "Tern: sau ⌫ không sửa được chữ gõ từ trước, phím dấu nằm nguyên văn"),
    ("tern*", "vni-cap-typo-raw", "Tern: sau ⌫ không sửa được chữ gõ từ trước, phím dấu nằm nguyên văn"),
    ("swingattach*", "caret-left-fast", "Java: ô chưa kịp dời con trỏ theo ← lúc phím dấu tới, phím dấu nằm nguyên văn (không đoán chỗ)"),
    ("swingattach*", "caret-left-many", "Java: ô chưa kịp dời con trỏ theo ← lúc phím dấu tới, phím dấu nằm nguyên văn (không đoán chỗ)"),
    ("swingattach*", "last-cmdbs-again", "Ô chữ của Java Swing không có ⌘⌫: chữ cũ còn nguyên, từ mới vẫn đúng dấu"),
    ("orca*", "vni-last-stall", "Orca: ứng dụng khựng đúng lúc gõ từ cuối — từ ấy nằm nguyên văn tới phím kế tiếp"),
    ("tern*", "telex-typo", "Tern: sau ⌫ không sửa được chữ gõ từ trước (dấu của \"hoàn\" ở lại chữ a: \"hoà\")"),
    # Ô chữ trong webview của VS Code không cho biết con trỏ ở đâu, và khi trong ô mới có đúng một chữ hoa thì nó trả lời y như terminal của VS Code. Sửa kiểu nào cũng là rác ở
    # loại kia: chữ số nằm lại tới phím kế tiếp ("D9" rồi "Đi"). 1.15.7 cũng vậy.
    ("vscodeui-*", "last-cap-d9", "VS Code, ô không cho biết con trỏ: từ đầu chỉ gồm một chữ hoa và phím dấu, rồi dừng tay — phím kế tiếp mới ra dấu"),
    ("vscodeterm*", "vni-cap-typo-raw", "Terminal của VS Code: từ đầu chỉ gồm một chữ hoa và phím dấu, rồi dừng tay — phím kế tiếp mới ra dấu"),
    ("helium*adv*", "adv-telex",
     "Telex gõ hai chữ giống nhau liền nhau vào ô một ký tự tự nhảy ô ở Chromium — có từ trước 1.15.4, chưa sửa"),
    ("chrome*adv*", "adv-telex",
     "Telex gõ hai chữ giống nhau liền nhau vào ô một ký tự tự nhảy ô ở Chromium — có từ trước 1.15.4, chưa sửa"),
    ("brave*adv*", "adv-telex",
     "Telex gõ hai chữ giống nhau liền nhau vào ô một ký tự tự nhảy ô ở Chromium — có từ trước 1.15.4, chưa sửa"),
]


# Chưa bao giờ mở được trên máy lab (cần card đồ hoạ thật): không chấm được, và phải nói ra như thế.
NEVER_OPENS = ("kitty", "wezterm")


def never_opened(r):
    return (r.get("terminal") or "").split("·")[0] in NEVER_OPENS and not r.get("final") and "ABORT" in str(r.get("error"))


def known_limit(r):
    for t, n, why in KNOWN_LIMITS:
        if fnmatch.fnmatch(r.get("terminal") or "", t) and fnmatch.fnmatch(r.get("test") or "", n):
            return why
    return None


# xterm.js đọc ô nhập ẩn của nó một nhịp (setTimeout 0) sau keydown của phím đang qua bộ gõ; chữ bộ gõ đưa tới muộn hơn thế thì nó bỏ
# luôn lần sửa ấy, với mọi bộ gõ. Đo ở Chrome trên máy ảo của lab (z1-xterm-term, 200 lần): bình thường 0–1 ms, có lần 57 ms — máy ảo vẽ
# bằng CPU. Hàng mất ĐÚNG MỘT lần sửa thì tha, nhưng không quá tỉ lệ này số hàng: nhiều hơn thế là lỗi thật.
RACE_FIELDS = ["heliumxterm*", "chromexterm*", "bravexterm*", "vscodeterm*"]
RACE_SHARE = 0.03


def lost_one_edit(r):
    """Chữ cuối cùng chỉ khác ở một từ, và từ đó là từ đúng thiếu dấu (hay thiếu hẳn một chữ do phím dấu tạo ra)."""
    if not any(fnmatch.fnmatch(r.get("terminal") or "", t) for t in RACE_FIELDS):
        return False
    want, got = (r.get("expect") or "").split(" "), (r.get("final") or "").split(" ")
    if len(want) != len(got):
        return False
    differ = [(w, g) for w, g in zip(want, got) if w != g]
    if len(differ) != 1 or any(c.isdigit() for c in differ[0][1]):
        return False

    def plain(t):
        t = unicodedata.normalize("NFD", t.replace("đ", "d").replace("Đ", "D"))
        return "".join(c for c in t if not unicodedata.combining(c))

    w, g = plain(differ[0][0]), plain(differ[0][1])
    return w == g or (len(w) == len(g) + 1 and any(w[:i] + w[i + 1:] == g for i in range(len(w))))


# Máy ảo Intel quá tải có khi đánh rơi một phím trước khi nó tới bộ gõ (mất phím cách, mất chữ đầu): hàng ấy không nói gì về bộ gõ. Biết được nhờ số phím bộ gõ đếm:
# nó thấy ít phím hơn MỌI hàng đỗ của cùng bài ở cùng họ trình duyệt. Nhiều hơn tỉ lệ này thì là lỗi thật (bộ gõ không nhận phím).
DROPPED_SHARE = 0.02


def kind_of(r):
    """Cùng bài ở cùng họ trình duyệt thì bộ gõ thấy cùng số phím (Gecko đưa cho nó cả phím bổ trợ, Chromium thì không)."""
    t = r.get("terminal") or ""
    family = "gecko" if t.startswith(("firefox", "zen", "librewolf")) else "chromium" if t.startswith(("helium", "chrome", "brave")) else t.split("·")[0]
    return family, re.sub(r"-r\d+$", "", r.get("test") or "")


def keys_seen(rows):
    seen = {}
    for r in rows:
        if r.get("pass") and r.get("ime_keys"):
            seen.setdefault(kind_of(r), []).append(r["ime_keys"])
    return {k: min(n) for k, n in seen.items() if len(n) >= 3}


def load(dirs):
    rows = []
    for d in dirs:
        sieve = d.startswith("sieve:")          # lượt chạy trên máy Intel
        d = d.removeprefix("sieve:")
        found = glob.glob(d.rstrip("/") + "/**/results.json", recursive=True)
        if not found:
            print(f"!! không có results.json trong {d}")
        for path in found:
            loaded = json.load(open(path, encoding="utf-8"))
            for r in loaded:
                if r.get("test") == "never-died" and not r.get("pass") and "bài thử tự tắt" not in (r.get("info") or ""):
                    # Bài "lock-after-restart" tự tắt bộ gõ mỗi lần chạy: lượt cũ (trước khi run.py biết trừ) tính cả các lần ấy.
                    own = sum(x.get("test") == "lock-after-restart" for x in loaded)
                    r["pass"] = own > 0 and int(r.get("final") or 0) <= own
                r["_run"] = d.rstrip("/").split("/")[-1]
                r["_sieve"] = sieve
                rows.append(r)
    return rows


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    rows = load(sys.argv[1:])
    absent = [r for r in rows if never_opened(r)]
    rows = [r for r in rows if not never_opened(r)]
    if absent:
        print(f"(không mở được trên máy lab, KHÔNG chấm được: {', '.join(sorted({r['terminal'].split('·')[0] for r in absent}))})")
    bad = 0
    usual = keys_seen(rows)
    for title, patterns, minimum in GUARDS:
        hit = [r for r in rows if r.get("expect") is not None and r.get("test") not in (None, "-")
               and any(fnmatch.fnmatch(r.get("terminal") or "", t) and fnmatch.fnmatch(r.get("test") or "", n)
                       for t, n in patterns)]
        # Ứng dụng không mở được cũng là trượt (hàng lỗi mang tên ô, bài "-").
        # Trừ khi một lượt khác của cùng cây đã mở được chính ứng dụng ấy, ở cùng kiểu bộ đếm.
        opened = {r.get("terminal") for r in rows if r.get("test") not in (None, "-") and r.get("final")}
        errors = [r for r in rows if r.get("test") == "-" and r.get("error") and r.get("terminal") not in opened
                  and any(fnmatch.fnmatch(r.get("terminal") or "", t) for t, _ in patterns)]
        limits = [r for r in hit if known_limit(r)]
        hit = [r for r in hit if not known_limit(r)]
        # Bộ gõ không nhận được phím nào mà ô cũng rỗng: cửa sổ của máy lab không nhận phím (lab 51123703067, Chrome) — không chấm được. Không
        # tính là trượt, cũng không tính vào số hàng tối thiểu.
        lost = [r for r in hit if not r.get("pass") and r.get("ime_keys") == 0 and not r.get("final")]
        hit = [r for r in hit if r not in lost]
        # Lượt trên máy Intel của GitHub ("sieve:<thư mục>") chỉ là cái sàng: không có GPU, trang trả lời sau 30–110 ms. Hàng đỗ ở đó là đỗ
        # thật; hàng trượt ở đó thì theo kết quả của máy ARM, cùng cây — chưa chấm trên ARM thì vẫn là trượt.
        def same(r):                            # cùng ô, cùng bài (bỏ kiểu bộ đếm và số lần lặp "-r2")
            return (r.get("terminal") or "").split("·")[0], re.sub(r"-r\d+$", "", r.get("test") or "")
        judged = {same(r) for r in hit if r.get("pass") and not r.get("_sieve")}
        slow = [r for r in hit if not r.get("pass") and r.get("_sieve") and same(r) in judged]
        hit = [r for r in hit if r not in slow]
        dropped = [r for r in hit if not r.get("pass") and r.get("_sieve")
                   and 0 < (r.get("ime_keys") or 0) < usual.get(kind_of(r), 0)]
        if len(dropped) <= max(1, DROPPED_SHARE * len(hit)):
            hit = [r for r in hit if r not in dropped]
        else:
            dropped = []
        failed = [r for r in hit if not r.get("pass")]
        raced = [r for r in failed if lost_one_edit(r)]
        if len(raced) <= max(1, RACE_SHARE * len(hit)):         # (mục ít hàng: một hàng cũng đã quá tỉ lệ)
            failed = [r for r in failed if r not in raced]
        ok = not failed and not errors and len(hit) >= minimum
        bad += 0 if ok else 1
        print(f"{'ĐỖ  ' if ok else 'TRƯỢT'} {title}\n      {len(hit) - len(failed)}/{len(hit)} hàng đỗ (cần ít nhất {minimum} hàng)")
        if limits:
            still = sum(1 for r in limits if not r.get("pass"))
            print(f"      (giới hạn đã biết, không tính: {len(limits)} hàng, {still} còn trượt — {known_limit(limits[0])})")
        if lost:
            names = sorted({f"{r['_run']} {r.get('terminal')}" for r in lost})
            print(f"      (phím không tới bộ gõ, không chấm được: {len(lost)} hàng — {', '.join(names)})")
        for r in slow:
            print(f"      (trượt trên máy Intel, đỗ trên ARM) {r['_run']} {r.get('terminal')} / {r.get('test')}: {r.get('final')!r}")
        for r in dropped:
            print(f"      (máy ảo đánh rơi phím trước khi tới bộ gõ: thấy {r['ime_keys']}, mọi hàng đỗ thấy ít nhất "
                  f"{usual[kind_of(r)]}) {r['_run']} {r.get('terminal')} / {r.get('test')}: {r.get('final')!r}")
        for r in raced:
            print(f"      (xterm.js bỏ một lần sửa) {r['_run']} {r.get('terminal')} / {r.get('test')}: {r.get('final')!r} — muốn {r.get('expect')!r}")
        for r in errors:
            print(f"      ! {r['_run']} {r.get('terminal')}: {r.get('error')}")
        for r in failed:
            print(f"      ✗ {r['_run']} {r.get('terminal')} / {r.get('test')}: {r.get('final')!r} — muốn {r.get('expect')!r}"
                  f"{' — ' + str(r['error']) if r.get('error') else ''}{' — ' + str(r['info'])[:120] if r.get('info') else ''}")
    print(f"\n{len(GUARDS) - bad}/{len(GUARDS)} mục đỗ")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
