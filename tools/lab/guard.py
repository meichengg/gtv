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
     [("*adv*", "adv-*"), ("*upper*", "upper-*")], 75),       # một lượt mỗi trình duyệt: 5 × (10 + 6 hàng được chấm ở mọi trình duyệt)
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
    ("Google Docs, tab vừa mở, còn đang tải hay đang khựng: \"đẳng\" thành \"d9ẳng\" (2026-12-29)",
     [("*docsfresh*", "docs-*")], 300),               # 28 hàng mỗi trình duyệt, mỗi biến thể
    ("Google Sheets: dừng tay giữa một từ trong ô bảng tính rồi bấm phím dấu, \"cuụ\" (tự tìm ra 2026-12-29)",
     [("*sheet*", "sheet-*")], 120),
    ("Trình soạn thảo trên web — CKEditor, TinyMCE, Ace, Rooster, CodeMirror 5…: từ đầu, in đậm, gõ đè, xoá rồi gõ lại (tự tìm ra 2026-12-29)",
     [("*" + t + "*", n) for t in ("cke5", "cke4", "tiny", "ace", "rooster", "cm5", "trix", "editorjs") for n in ("ed-*", "bold-*", "over-*", "slate-*", "vni-*", "telex-*")], 200),
    ("Zen, Firefox, LibreWolf, mọi ô: ⌘A, ⌫ rồi gõ lại thì con số của từ đầu nằm trơ hơn một giây (tự tìm ra 2026-12-30)",
     [("*", "clear-*")], 30),
    ("Trang luyện gõ (Monkeytype): từ sau một từ không dấu mất dấu, từ cuối dòng nằm nguyên con số (tự tìm ra 2026-12-29)",
     [("*typetest*", "typetest-*")], 12),
    ("Ứng dụng khựng rồi phím tới dồn cục ở Safari và ô trong trang: dấu của cả đoạn mất, \"máy lag thì gõ dấu lại không được\" (2026-12-23)",
     [("safari*", "*burst*"), ("*forms*", "forms-burst*")], 20),
    ("Terminal xterm.js và wterm trong WebKit (ứng dụng nhúng WKWebView, Safari): mọi từ nằm nguyên con số, hay bị gạch chân (người dùng gặp ở một ứng dụng SSH, 2026-12-31)",
     [("safarixterm*", "wterm-*"), ("safariwterm*", "wterm-*"), ("webkitappxterm*", "wterm-*"), ("webkitappwterm*", "wterm-*")], 142),
    ("Máy nghẽn, trang cần 40–90 ms cho mỗi phím: fx.sh và xterm.js vẫn ra dấu, \"không rõ là khi cpu cao hay máy lag thì gõ dấu lại không được\" (2026-12-23)",
     [("*wtermslow*", "slowterm-*"), ("*xtermslow*", "slowterm-*")], 28),
    ("Ứng dụng bận đúng lúc chế độ hay nguồn gõ đổi: biểu tượng V mà gõ ra số (tự tìm ra 2026-12-27)",
     [("deaf*", "*")], 32),
    ("Ô tự viết hoa, ô họ tên, ô mã giảm giá: tên ra dấu, mã giữ nguyên số (tự tìm ra 2026-12-27)",
     [("*upper*", "upper-*")], 60),
    ("Java (Burp Suite): lùi về từ vừa gõ rồi bấm phím dấu ngay (tự tìm ra 2026-12-27)",
     [("swingattach*", "caret-left*")], 7),
    ("Bấm sang ô khác, hay bấm nút gửi, lúc từ còn dở rồi gõ ngay: từ đầu nằm nguyên phím, mất chữ hay thừa chữ (tự tìm ra 2026-12-28)",
     [("*forms*", "forms-away*"), ("*forms*", "forms-send*")], 40),
    ("Zalo: dừng tay giữa một từ rồi bấm phím số thì con số hiện ra trước, sau mới thành dấu — \"cực kì khó chịu\" (2026-12-28)",
     [("*frame*", "flash-*"), ("vscode*", "flash-*"), ("helium*", "flash-*"), ("chrome*", "flash-*")], 60),
    ("Khung chat trong VS Code (và Zalo): gửi tin bằng nút bấm rồi mở đầu tin sau bằng con số, số ấy mất hẳn (tự tìm ra 2026-12-28)",
     [("vscodeui*", "send-*"), ("vscodeui*", "click-end*")], 20),
    ("Khung chat của ứng dụng Claude: nghỉ tay một lúc rồi ⌫ hay gõ dấu thì ra chữ thô, chữ lộn chỗ, ký tự lạ (nhật ký của người dùng 2027-01-01)",
     [("electronchat*", "back-*"), ("electronchat*", "mark-*"), ("electronchat*", "vni-*"), ("electronchat*", "last-*"), ("electronchat*", "flash-*")], 110),
    ("Ứng dụng Electron có xterm.js: terminal của nó vẫn gõ kiểu terminal, khung chat thì không bao giờ (2027-01-02)",
     [("electronxterm*", "wterm-*")], 120),
    ("Firefox, Zen, LibreWolf, xterm.js mới gặp: ký tự vô hình kèm theo từ đầu viết hoa, \"Đ‹200B›úng\" (tự tìm ra 2027-01-02)",
     [("firefoxxterm*", "wterm-cold-capital*"), ("zenxterm*", "wterm-cold-capital*"), ("librewolfxterm*", "wterm-cold-capital*")], 140),
    ("CodeMirror 5 (CodePen, W3Schools, HackMD): ⌫ đầu tiên rồi bấm phím dấu; Monaco thì ⌫ vẫn là của trang (gõ thật 2027-01-02)",
     [("*cm5*", "ed-first-bs"), ("*monaco*", "vni-backspace"), ("*monaco*", "vni-typo"), ("*monaco*", "vni-bs-words"), ("*monaco*", "last-*")], 12),
    ("Ứng dụng GTK, SDL 3, Tk, Emacs: gõ thẳng, không gạch chân (2026-12-26)",
     [("gtk*", "*"), ("sdl3*", "*"), ("tk*", "*"), ("emacs*", "*")], 130),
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
    # Chỗ con trỏ của xterm.js không giúp nhận ra nó (chữ soạn hộ nằm lại như ở ô thường): quay lại thì từ đầu có một lần sửa, chữ đúng.
    ("firefoxxterm*", "wterm-back-*", "xterm.js ở Gecko: quay lại terminal thì từ đầu được sửa lại một lần (chữ cuối cùng đúng)"),
    ("zenxterm*", "wterm-back-*", "xterm.js ở Gecko: quay lại terminal thì từ đầu được sửa lại một lần (chữ cuối cùng đúng)"),
    ("librewolfxterm*", "wterm-back-*", "xterm.js ở Gecko: quay lại terminal thì từ đầu được sửa lại một lần (chữ cuối cùng đúng)"),
    ("safariforms*", "forms-full-retype", "Safari: ô đã đầy (maxlength), gõ tràn rồi ⌫: từ gõ lại còn chữ thô — có từ trước 1.15.6 (Gecko: 1.17.0 sửa)"),
    ("terminal", "*-typo", "Terminal của Apple tự xử lý ⌫, không đưa phím đó cho bộ gõ — có từ trước"),
    ("terminal·coarse", "*-typo", "Terminal của Apple tự xử lý ⌫, không đưa phím đó cho bộ gõ — có từ trước"),
    # Bộ gõ đếm các lần nhấn ấy bằng trạng thái phím, và đối chiếu với màn hình. Máy ảo chậm: đếm sót một lần mà màn hình chưa in lại xong thì không
    # đoán, phím dấu nằm nguyên văn (cùng một bài lúc đỗ lúc trượt: k1-nat đỗ, k3-nat trượt).
    ("terminal*", "*-bs-words", "Terminal của Apple tự xử lý ⌫, ←, →: máy chậm thì có lúc đếm sót, phím dấu nằm nguyên văn"),
    ("terminal*", "fish-left-right", "Terminal của Apple tự xử lý ⌫, ←, →: máy chậm thì có lúc đếm sót, phím dấu nằm nguyên văn"),
    # Lượt đối chứng 1.15.9 trên cùng loại máy, cùng ngày (u0-term159, 27/12/2026) trượt đúng hai hàng này.
    ("terminal*", "fish-left-many", "Terminal của Apple tự xử lý ⌫, ←, →: máy chậm thì có lúc đếm sót, phím dấu nằm nguyên văn"),
    ("terminal*", "fish-left-plain", "Terminal của Apple tự xử lý ⌫, ←, →: máy chậm thì có lúc đếm sót, phím dấu nằm nguyên văn"),
    # Gecko, terminal vẽ trong trang mà trang cần 60 ms cho mỗi phím, gõ 45–100 ms một phím. Tới 1.20 chỉ chạy các hàng "slowterm-…" ở đó; 29/12/2026 chạy cả bộ "wterm-…" trên máy thật (macOS 27, Zen và
    # LibreWolf) thì bốn hàng này trượt, và đối chứng 1.20.0 trên cùng máy, cùng thứ tự bài cũng trượt đúng như thế (lần trượt: 1.20.0 / 1.21).
    *[(t + "wtermslow*", "wterm-enter-restore", "Gecko, trang rất chậm: dòng đầu tiên, từ tiếng Anh kiểu Telex (\"user\") chưa kịp trả lại nguyên văn trước ⏎ — 6/6 và 6/6") for t in ("zen", "librewolf", "firefox")],
    *[(t + "?termslow*", "wterm-cold-enter-fast", "Gecko, trang rất chậm: chưa biết ô là gì mà gõ nhanh hơn trang, từ sửa dở có chữ thừa hay còn nguyên con số — 10/12 và 7/12") for t in ("zen", "librewolf", "firefox")],
    *[(t + "xtermslow*", "wterm-cold-fast", "Gecko, trang rất chậm: chưa biết ô là gì mà gõ nhanh hơn trang, từ sửa dở có chữ thừa — 1/6 và 1/6") for t in ("zen", "librewolf", "firefox")],
    *[(t + "wtermslow*", "wterm-last-tone", "chữ của bài ngay trước (wterm-cold-enter-fast) còn nằm trên dòng — 3/6 và 2/6") for t in ("zen", "librewolf", "firefox")],
    # Từ ĐẦU TIÊN ở một terminal xterm.js chưa từng gặp, 45–55 ms một phím: hai lần sửa liền nhau mà xterm.js chỉ đọc kịp một, thừa hay thiếu một chữ. Máy thật (macOS 27, Zen, 30/12/2026), cùng giờ, mỗi bản 40 lần: 1.21.0 trượt 3, bản này trượt 1.
    *[(t + "xterm*", "wterm-cold-fast", "Gecko, từ đầu tiên ở một terminal xterm.js chưa từng gặp, gõ nhanh: xterm.js có lần đọc sót một lần sửa — có từ trước") for t in ("zen", "librewolf", "firefox")],
    ("librewolfxterm*", "wterm-cold-telex-w-first", "LibreWolf che mã phím của bộ gõ: xterm.js, dòng bắt đầu bằng w kiểu Telex trông như ô thường"),
    # macOS 27 đổi sang bàn phím U.S. khi ô mật khẩu của Safari được focus. GTV tự chọn lại mình được sau đó, nhưng Safari không gắn bộ gõ vào ô đang gõ cho tới khi ô ấy mất focus rồi có lại
    # (IME Lab 51956276074: không có activateServer nào). Chỉ bộ gõ nằm trong /Library/Input Methods mới được ở lại suốt (đo 2026-12-22: 1.15.4 cũng vậy).
    ("safari*pass*", "pass-*then-text", "Safari: sau ô mật khẩu, macOS giữ bàn phím U.S. tới khi rời trang — với mọi bộ gõ cài trong thư mục người dùng"),
    # Tern chỉ cho sửa trong lần chèn gần nhất; chữ gõ từ trước ⌫ thì GTV sửa được khi chương trình ở đó tự soạn dòng (shell: các hàng "fish-…"). Các bài này gõ vào chương trình ghi phím của
    # lab, xoá từng mã chữ: màn hình không nói đúng dòng còn gì, nên phím dấu nằm nguyên con số. Chữ không bao giờ sai chỗ.
    ("tern*", "*-bs-words*", "Tern, chương trình không phải shell: sau ⌫ không sửa được chữ gõ từ trước, phím dấu nằm nguyên văn"),
    ("tern*", "*-typo", "Tern, chương trình không phải shell: sau ⌫ không sửa được chữ gõ từ trước, phím dấu nằm nguyên văn"),
    ("tern*", "vni-cap-typo-*", "Tern, chương trình không phải shell: sau ⌫ không sửa được chữ gõ từ trước, phím dấu nằm nguyên văn"),
    ("tern*", "fish-left-*", "Tern tự xử lý ⌫, ←, →: máy ảo chậm thì có lúc đọc sót một lần bấm, phím dấu nằm nguyên văn (không sửa nhầm) — có từ 1.17.0"),
    ("swingattach*", "last-cmdbs-again", "Ô chữ của Java Swing không có ⌘⌫: chữ cũ còn nguyên, từ mới vẫn đúng dấu"),
    # Trang tự xử lý ⌫ ở keydown rồi làm trống ô nhập ẩn của nó: chữ gõ trước ⌫ không còn với tới được. Bộ gõ nhận ra loại trang ấy ở lần ⌫ đầu tiên, và từ đó tự làm ⌫; mỗi bài thử lại bắt đầu từ chỗ chưa biết.
    # Con số nằm nguyên thì tha, thừa hay thiếu chữ cái thì không (`LETTERS_KEPT`): tới 1.21.0 là "d9a3đả8ng", "hoàòa", "đảng ẳ".
    *[(t + "cm5*", "ed-first-bs", "Gecko, CodeMirror 5: lần ⌫ đầu tiên sau khi bấm vào trang, phần còn lại của từ ấy nằm nguyên con số (không thừa, không thiếu chữ nào); Gecko không cho bộ gõ biết ô ấy khác ô thường ở đâu") for t in ("zen", "librewolf", "firefox")],
    # Gecko thay chữ bằng hai việc (chọn vùng, rồi chèn): trang chặn việc sau thì vùng ấy còn bôi đen và chữ kế tiếp đè mất. Chưa bản nào có cách nào ở đó; 10fastfingers thật ở Zen thì đúng 30/30 (30/12/2026).
    *[(t + "typetest*", "typetest-*", "Gecko, trang luyện gõ chặn lần thay chữ ở từ cuối dòng — có từ trước") for t in ("zen", "librewolf", "firefox")],
    # Chromium: trang chặn lần thay chữ ở từ cuối dòng, GTV đặt lại nó sau vài chục mili giây; máy ảo đang bận thì có khi phím kế tiếp tới trước. 30/12/2026: 17/18 lượt trên máy ảo, 18/18 trên máy thật; 1.21.0 mất chữ
    # ở mọi lượt. Đã ghi trong "Cần biết" của 1.22.0.
    *[(t + "typetest*", "typetest-telex", "Chromium, trang luyện gõ chặn lần thay chữ ở từ cuối dòng: gõ dồn lúc máy bận thì có lần mất chữ (1.21.0 lần nào cũng mất)") for t in ("helium", "chrome", "brave")],
    # Trang cần 60 ms cho mỗi phím, gõ 40 ms một phím rồi ⏎: từ được chốt vào ô bảng tính trước khi trang báo nó nằm ở đâu, có lần nằm nguyên con số (IME Lab, Zen: 1/4 lượt). Gõ nhịp thường ở trang chậm ấy thì đúng.
    *[(t + "sheetslow*", "sheet-fast", "Gecko, trang bảng tính chậm hơn tay gõ (60 ms một phím, gõ 40 ms), ⏎ ngay sau từ: có khi con số nằm nguyên") for t in ("zen", "librewolf", "firefox")],
    # Trang chèn gợi ý (đang bôi đen) sau chữ vừa gõ, mà 15 ms sau phím dấu đã tới: lần sửa bỏ mất vùng bôi đen ấy, gợi ý thành chữ thật. Máy thật (macOS 27, Zen, 30/12/2026), cùng giờ, mỗi bản tám lượt: 1.21.0 trượt 6, bản này trượt 7. Từ 45 ms một phím trở lên thì đúng.
    *[(t + "ac*", "ac-fast", "Gecko, ô tự điền gợi ý, 15 ms một phím: gợi ý nằm lại thành chữ thật — có từ trước") for t in ("zen", "librewolf", "firefox")],
    # Trang tự xoá ô bằng script, trình duyệt không báo, rồi cả từ tới trong một cục 12 ms một phím: bộ đệm còn chữ cũ suốt cục ấy. Máy thật (macOS 27): CKEditor 5, 30/12/2026, 1.21.0 trượt 6/6 lượt; Ace, 31/12/2026,
    # cùng giờ, mỗi bản 14 lượt: 1.21.0 đúng 7, 1.22.0 đúng 9.
    *[(t, "ed-first-burst", "Trình soạn vừa bị trang tự xoá ô thì phím tới dồn một cục 12 ms một phím: từ ấy mất dấu — có từ trước") for t in ("*cke5*", "*ace*", "*rooster*")],
    # Bài này xoá trắng ô bằng script (không trình duyệt nào báo), bấm →, rồi "d" kiểu Telex: "dẳngd". 1.21.0 trên cùng loại máy, cùng ngày (n0-ro, Helium và Chrome) y hệt.
    ("*rooster*", "slate-first-telex", "Rooster ở nhân Chromium: trang tự xoá trắng ô mà không báo, bấm → rồi d: từ cũ đã mất vẫn bị sửa — có từ trước"),
]


# Con số vừa bấm không bao giờ được hiện ra rồi mới thành dấu (người dùng, 28/12/2026: "ấn phím số để gõ dấu thì đáng ra chỉ hiện dấu thôi"). `raw_flash`: số lần bộ gõ phải cho một phím dấu
# đi nguyên văn vào ô web rồi mới sửa. Mọi hàng ở mọi ô web đều phải là 0, trừ các chỗ sau.
FLASH_ALLOWED = [
    ("*", "*burst*", "máy khựng, phím tới dồn cục: chưa chữ nào kịp vẽ ra"),
    ("*", "*-fast3", "3 ms mỗi phím, nhanh hơn tay người"),
    ("*", "vni-optbs-fast", "5–8 ms mỗi phím, nhanh hơn tay người"),
    ("*slow*", "*", "trang thử cố ý chậm"),
    ("*docsfreshhang*", "docs-*", "trang Docs vừa tải đứng hình một phần tư giây: chữ gõ lúc ấy được sửa ngay khi nó trả lời"),
    ("*docsfreshjam*", "docs-*", "trang Docs vừa tải bận một phần ba giây ngay sau chữ đầu tiên: chữ gõ lúc ấy được sửa ngay khi nó trả lời"),
    ("*docsfresh*", "docs-first-fast*", "tab Docs vừa mở, 30 ms một phím ngay từ chữ đầu: phím dấu tới trước câu trả lời của trang"),
    *[(t + "*", "bold-first", "Gecko, ⌘B rồi gõ ngay từ đầu tiên: chưa biết con trỏ có bị dời không, và không hỏi nó được") for t in ("zen", "librewolf", "firefox")],
    ("*cm5*", "*", "CodeMirror 5 làm trống ô nhập ẩn của nó sau ⌫ và mỗi khi con trỏ dời"),
    *[(t, "slate-first-telex", "trang vừa tự xoá trắng ô mà không báo, bấm → rồi mới gõ: chưa biết trước con trỏ có gì") for t in ("*cke5*", "*ace*", "*rooster*", "*trix*")],
    ("*upper*", "upper-tab-*", "6 ms mỗi phím, nhanh hơn tay người"),
    ("*forms*", "forms-full-retype", "ô đã đầy (maxlength): trang bỏ bớt chữ, bộ gõ chỉ biết sau đó"),
    *[(t + "*", "caret-home-end", "Gecko không báo gì khi Home / End không dời con trỏ, và không hỏi nó được: phím dấu ra trước 20 ms rồi mới sửa") for t in ("zen", "librewolf", "firefox")],
    *[(t + "forms*", "forms-away-now-name", "Gecko, từ đầu viết hoa ở một ô vừa bấm vào: chưa phân biệt được với ô nhập ẩn của xterm.js, vốn cũng giữ chữ hoa") for t in ("zen", "librewolf", "firefox")],
    *[(t + "forms*", "forms-away-now*", "Gecko, từ đầu ở một ô vừa bấm vào, máy ảo: trang báo chữ vừa gõ muộn hơn cả phím dấu (45 ms một phím), và không hỏi nó được; máy thật (macOS 27, Zen, LibreWolf) không gặp") for t in ("zen", "librewolf", "firefox")],
    ("vscodeui*", "send-*", "phím đầu của tin mới là chữ thật của tin ấy (\"1 cái\", \"sao\"): đi thẳng ra là đúng, bộ đếm không phân biệt được; chữ cuối cùng đã có chốt riêng"),
    ("vscodeui-quick*", "*cap*", "ô mở nhanh của VS Code, từ đầu viết hoa: chưa phân biệt được với terminal của nó"),
    ("*wterm*", "*", "terminal vẽ trong trang: từ đầu tiên chưa biết ô là gì (đã có chốt riêng)"),
    ("*fx*", "*", "terminal vẽ trong trang: từ đầu tiên chưa biết ô là gì (đã có chốt riêng)"),
    ("*xterm*", "*", "terminal vẽ trong trang: từ đầu tiên chưa biết ô là gì (đã có chốt riêng)"),
    ("vscodeterm*", "*", "terminal vẽ trong trang: từ đầu tiên chưa biết ô là gì (đã có chốt riêng)"),
    ("orca*", "*", "terminal vẽ trong trang: từ đầu tiên chưa biết ô là gì (đã có chốt riêng)"),
]


# Chỉ ở các lượt gõ ngay trên máy thật (`"may"`: tools/local/thu.py, màn hình và card đồ hoạ thật): trang trả lời chậm hơn máy ảo của lab một hai khung hình, nên ở 5–15 ms một phím — nhanh gấp mười lần tay người —
# phím kế tiếp tới trước câu trả lời.
FLASH_ALLOWED_HERE = ["vni-fast", "vni-fast6", "telex-fast8", "*-optbs-fast", "ac-fast"]


def flashes(rows):
    """(số hàng chấm được, các hàng có chữ thô nháy ra mà không được phép, các hàng được phép)."""
    seen = [r for r in rows if r.get("raw_flash") is not None and r.get("test") not in (None, "-")]
    def why(r):
        if r.get("may") and any(fnmatch.fnmatch(r.get("test") or "", n) for n in FLASH_ALLOWED_HERE):
            return "máy thật, 5–15 ms một phím, nhanh hơn tay người"
        # `raw_ms`: con số nằm trên trang bao lâu, theo chính trang (chỉ các lượt trên máy thật đo được). Dưới một khung hình thì chưa ai thấy nó.
        if r.get("raw_ms") is not None and r["raw_ms"] <= 17:
            return "con số chưa ở lại trang trọn một khung hình (đo ở trang)"
        return next((w for t, n, w in FLASH_ALLOWED if fnmatch.fnmatch(r.get("terminal") or "", t) and fnmatch.fnmatch(r.get("test") or "", n)), None)
    hot = [r for r in seen if r["raw_flash"]]
    return len(seen), [r for r in hot if not why(r)], [r for r in hot if why(r)]


# Chưa bao giờ mở được trên máy lab (cần card đồ hoạ thật): không chấm được, và phải nói ra như thế.
NEVER_OPENS = ("kitty", "wezterm")


def never_opened(r):
    return (r.get("terminal") or "").split("·")[0] in NEVER_OPENS and not r.get("final") and "ABORT" in str(r.get("error"))


# Ở các ô này giới hạn chỉ là "con số nằm nguyên": chữ cái phải đủ và đúng thứ tự.
LETTERS_KEPT = ["*cm5*"]


def letters(text):
    """Chỉ còn chữ cái không dấu, và dấu cách."""
    text = unicodedata.normalize("NFD", (text or "").replace("đ", "d").replace("Đ", "D"))
    return "".join(c for c in text if not unicodedata.combining(c) and not c.isdigit())


def same_letters(r):
    """Chữ cái đủ và đúng thứ tự; kiểu Telex thì các phím dấu cũng là chữ cái, được phép còn nằm lại."""
    got, want = letters(r.get("final")), letters(r.get("expect"))
    if "telex" not in (r.get("test") or ""):
        return got == want
    i, extra = 0, ""
    for c in got:
        if i < len(want) and c == want[i]:
            i += 1
        else:
            extra += c
    return i == len(want) and not set(extra) - set("sfrxjwaeod")


def known_limit(r):
    if any(fnmatch.fnmatch(r.get("terminal") or "", t) for t in LETTERS_KEPT) and not same_letters(r):
        return None
    # Tab Docs vừa mở ở Gecko, máy ảo đứng hình 2–3 giây đúng lúc bộ gõ dò ô bằng một chữ soạn (bình thường nó nằm đó dưới 20 ms): chữ ấy có gạch chân tới khi trang chạy lại. Chữ ra vẫn phải đúng.
    if re.match(r"(zen|librewolf|firefox)docsfreshjam", r.get("terminal") or "") and r.get("final") == r.get("expect") and "gạch chân" in (r.get("info") or ""):
        return "Gecko, tab Docs vừa mở mà máy đứng hình vài giây đúng chữ đầu tiên: chữ ấy có gạch chân tới khi trang chạy lại (chữ ra đúng)"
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
    count, hot, allowed = flashes(rows)
    ok = not hot and count >= 1000
    bad += 0 if ok else 1
    print(f"{'ĐỖ  ' if ok else 'TRƯỢT'} Con số vừa bấm không bao giờ hiện ra rồi mới thành dấu, ở mọi ô web (2026-12-28)\n      {count - len(hot)}/{count} hàng không nháy (cần ít nhất 1000 hàng)")
    if allowed:
        print(f"      (được phép, không tính: {len(allowed)} hàng — {', '.join(sorted({(r.get('terminal') or '').split('·')[0] + ' / ' + (r.get('test') or '') for r in allowed})[:12])})")
    for r in hot:
        print(f"      ✗ {r['_run']} {r.get('terminal')} / {r.get('test')}: chữ thô hiện ra {r['raw_flash']} lần")
    total = len(GUARDS) + 1
    print(f"\n{total - bad}/{total} mục đỗ")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
