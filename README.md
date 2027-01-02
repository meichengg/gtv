# GTV – Gõ Tiếng Việt cho macOS

Bộ gõ tiếng Việt viết bằng Swift + InputMethodKit, nhắm vào 2 lỗi phổ biến:

| Lỗi | Nguyên nhân | Cách GTV xử lý |
|---|---|---|
| Gạch chân chữ đang gõ (bộ gõ có sẵn của macOS) | Dùng *marked text* (vùng soạn thảo tạm) | Không dùng marked text: chữ được ghi thẳng vào ô nhập liệu |
| "dđ", "oô", "uư" ở thanh địa chỉ / ô tìm kiếm (bộ gõ bên thứ 3) | Gửi phím Backspace giả để xoá chữ cũ. Khi trình duyệt đang bôi đen phần **gợi ý tự động**, Backspace chỉ xoá phần gợi ý chứ không xoá chữ cũ | Không gửi phím giả. Thay đúng đoạn chữ trước con trỏ bằng `insertText(_:replacementRange:)`; vùng gợi ý đang bôi đen cũng nằm trong vùng thay thế |

Trước mỗi lần thay, GTV đọc lại văn bản trước con trỏ để kiểm tra có khớp với từ đang gõ không.
Nếu không khớp (ví dụ đã click sang chỗ khác) thì bắt đầu một từ mới, không bao giờ ghi sai chỗ.

Tài liệu kỹ thuật chi tiết (kiến trúc, lý do thiết kế, giải thích code): [docs/TECHNICAL.md](docs/TECHNICAL.md).

## Tính năng

- Kiểu gõ: **Telex**, **VNI**, **Telex đơn giản** (`w` đứng riêng không thành `ư`, không dùng `[ ]`)
- Bảng mã: **Unicode dựng sẵn**, **Unicode tổ hợp**, **TCVN3 (ABC)**
- Đặt dấu kiểu cũ (`hòa`, `thúy`, mặc định) hoặc kiểu mới (`hoà`, `thuý`); bỏ dấu tự do (`nguoiwf` → `người`)
- Gõ phím lặp lại để huỷ (`ass` → `as`, `ddd` → `dd`, `ww` → `w`)
- Tự khôi phục từ không phải tiếng Việt: gõ `windows`, `facebook`, `text`… ra đúng chữ mà không cần tắt bộ gõ
- Kiểu viết thân mật: phụ âm đầu `z`, `dz`, `q` không có `u` — `zij` → `zị`, `zaayj` → `zậy`, `dzoo` → `dzô`, `qas` → `qá`. Đánh đổi: vài từ tiếng Anh trùng với cách gõ một âm tiết thân mật sẽ không được tự khôi phục (`zoom` → `zôm`, `zero` → `zẻo`), và `raw`, `law`, `NASA` ra `ră`, `lă`, `NẤ` vì `ră`, `lă` là phần đầu của `răng`, `lăng`. Gõ lặp phím dấu là lấy lại đúng chữ: `raww`, `laww`, `zooom`, `NASSA`
- Ứng dụng không gõ tiếng Việt (vd. IDE): khi chuyển sang, GTV tự đổi sang chế độ tiếng Anh; khi rời đi thì quay lại tiếng Việt nếu trước đó đang gõ tiếng Việt. Thêm/bỏ trong menu V/E: *Không gõ tiếng Việt trong …* (ứng dụng đang dùng) hoặc *Ứng dụng không gõ tiếng Việt → Thêm ứng dụng…*. Trong các ứng dụng này không gõ được tiếng Việt: nếu chọn lại tiếng Việt (⌘⇧, menu bộ gõ, phím 🌐) thì GTV tự chuyển về tiếng Anh
- **Sửa dấu cho từ đứng ngay trước con trỏ**, dù con trỏ tới đó bằng cách nào: ← →, ⌥← ⌘←, Home / End, chuột, ⌫ lùi qua dấu cách, hay quay lại từ ứng dụng khác. Gõ `lớn`, dấu cách, ←, `2` ra `lờn`. Trong terminal không cho đọc màn hình thì GTV đi theo ← → ⌫ của dòng đang gõ; nhảy cả từ hay về đầu / cuối dòng ở đó (⌥←, ⌃A…) thì từ kế tiếp tính là từ mới.
- Terminal (Ghostty, iTerm2, Terminal.app, Rex, Muxy, Herdr, kitty, WezTerm, Kaku, Iruka): gõ thẳng, không gạch chân. Phím tới shell ngay khi gõ nên gợi ý lệnh (fish, zsh-autosuggestions) hiện đúng và Ctrl+E nhận gợi ý ngay; khi cần thêm dấu, GTV gửi một lần "xoá + chữ mới" xuống shell. Trong lúc gõ, GTV đọc trạng thái phím đặc biệt và nút chuột của hệ thống (không event tap, không cần quyền) để biết khi có phím hay click không qua bộ gõ (⌘V, mũi tên, Ctrl+A, Tab tự hoàn thành, click dời con trỏ…), nên không xoá nhầm chữ không do nó gõ. Thanh Find, command palette trong app terminal gõ như ô văn bản thường. Terminal nào gõ sai thì bật *Soạn từng từ trong …* trong menu bộ gõ (từ đang gõ chỉ tới shell khi gõ xong)
- Tern: gõ thẳng, không gạch chân, ở terminal, khung soạn tệp và trong vim. Tern chỉ cho bộ gõ thay đúng đoạn vừa chèn, nên GTV chèn lại phần cuối của từ cùng mỗi chữ gõ thêm — chỉ khi con trỏ trên màn hình cho thấy chữ đang thật sự vào dòng, để lệnh vim không bị đụng tới. Dấu cho chữ gõ từ trước (ngay sau ⌫, lùi bằng mũi tên về một từ cũ, dấu gõ muộn ở từ đầu dòng): ở fish, zsh, bash, vim và Claude Code chạy ngay trên máy này, phím dấu hiện ra đúng cột của nó rồi GTV mới sửa, chừng một nhịp. Giới hạn: qua ssh, tmux, docker, hay ở các chương trình khác, chữ gõ từ trước ⌫ giữ nguyên — ở đó GTV không biết chắc dòng còn gì
- vim / nvim, vi-mode của shell: ở normal mode các phím là lệnh — để chế độ tiếng Anh khi gõ lệnh (⌘⇧), hoặc dùng plugin tự đổi bộ gõ như im-select.nvim với `com.gtv.inputmethod.GTV.en` / `com.gtv.inputmethod.GTV.vi`
- *Soạn từng từ* (marked text của InputMethodKit; ứng dụng vẽ gạch chân cho từ đang soạn) cho ứng dụng nào gõ sai dấu với cách thay chữ trực tiếp: bật/tắt cho từng ứng dụng trong menu, hoặc *Luôn soạn từng từ* cho mọi ứng dụng. Trong terminal, chỉ phần còn có thể thêm dấu mới được soạn: phụ âm đầu từ và từ không phải tiếng Việt (`ls`, `brew`, `git status`…) tới shell ngay khi gõ
- Chrome, ứng dụng Electron (VS Code, Slack, Discord, Claude, Zalo, Notion…) và Firefox / Zen / LibreWolf (Gecko): gõ thẳng, không gạch chân, kể cả khi trang chậm hay gõ rất nhanh — trình duyệt chỉ cho bộ gõ thấy một bản sao văn bản cập nhật sau khi trang xử lý xong phím, nên GTV tự giữ vị trí của chuỗi đang gõ liền và chỉ dùng bản sao để nhận ra trang chậm, chữ bị đổi bởi thứ khác, hay con trỏ đã dời. Ô mà trang tự viết hoa (họ tên, tên trên thẻ) cũng ra dấu; ở ô mã giảm giá thì con số giữ nguyên là con số
- GTV là bộ gõ InputMethodKit thuần: mọi chữ tới ứng dụng qua đúng giao tiếp của bộ gõ. **Không gửi phím giả** (CGEventPost), không event tap, không cần quyền Trợ năng. Ngoại lệ duy nhất, chỉ khi bạn tự bật: ứng dụng winit (xem dưới) — ở đó InputMethodKit không có cách nào xoá chữ đã gõ, nên GTV gửi phím ⌫; chữ thì vẫn tới ứng dụng qua InputMethodKit
- Terminal vẽ trong trang web, trong ứng dụng Electron hay ứng dụng nhúng WebKit: xterm.js — terminal của **VS Code và các ứng dụng cùng họ (Cursor, Windsurf, VSCodium…)**, code-server, ttyd, JupyterLab, trang quản trị máy chủ — và wterm (fx.sh). Gõ thẳng, **không gạch chân**: ký tự xoá + chữ mới trong một lần chèn của InputMethodKit, không phím giả. Với bộ gõ, ô nhập ẩn của các terminal này trông như một ô thường, nên GTV chỉ gõ kiểu đó khi có **bằng chứng** ô không giữ chữ người dùng vừa gõ — không bao giờ đoán, vì ký tự xoá gửi nhầm vào một ô thường là rác trong văn bản. Chưa đủ bằng chứng (từ đầu tiên sau khi bấm vào terminal) thì lần sửa đầu được gửi theo cách đúng cho cả terminal lẫn ô thường, không phải chờ; trang quá chậm để làm vậy thì phím dấu hiện nguyên văn một nhịp rồi cả từ được sửa lại. Chạy ở mọi trình duyệt nhân Chromium (Chrome, Brave, Edge, Arc, Helium…) và Gecko (Firefox, Zen, LibreWolf…), ở ứng dụng Electron có kèm xterm.js, và từ 1.23.0 ở WebKit: Safari, cùng các ứng dụng nhúng xterm.js trong WKWebView (trình quản lý SSH, ứng dụng Tauri…). Terminal của **Orca** có lớp nhận chữ riêng, gõ được cùng cách. Ở Firefox / Zen / LibreWolf, từ tiếng Anh gõ kiểu Telex (`user`, `way`, `yes`…) hiện đúng các phím đã gõ ngay trong lúc gõ, vì ⏎ tới terminal trước mọi lần sửa. Giới hạn: VS Code đang bật chế độ hỗ trợ đọc màn hình (*Accessibility Support*) thì ô nhập ẩn giữ cả chữ đã gõ, GTV không phân biệt được với ô thường; ở WebKit, lần đầu tiên bấm vào một terminal mà mở đầu bằng chữ hoa thì dấu hiện muộn một chữ, viết hoa cả từ thì từ ấy nằm nguyên (rời đi rồi quay lại thì ra dấu ngay). Cách lấy bằng chứng, từng trình duyệt: ghi ở đầu `Sources/VietEngine/SwallowedKeysWatch.swift` và `GeckoSwallowWatch.swift`; WebKit: `Session.kitTerminal`
- **Google Docs, Google Slides**: gõ thẳng, không gạch chân, ngay từ từ đầu tiên, kể cả ở tab vừa mở còn đang tải. Trang tự vẽ chữ và chỉ cho bộ gõ thấy một ký tự giữ chỗ trước con trỏ; GTV thay từng ký tự một ngay trước con trỏ của tài liệu, đúng cách bảng dấu lúc giữ phím của macOS làm — chỉ InputMethodKit, không phím giả. Ở trình duyệt nhân Chromium, sau từ đầu tiên trang cho đọc cả đoạn văn nên từ cũ cũng sửa dấu được; tài liệu đã có sẵn chữ thì GTV đợi thấy chữ vừa gõ nằm ở đâu trong đoạn rồi mới sửa, không bao giờ đè lên chữ cũ. Ở Firefox, Zen, LibreWolf, Safari trang không bao giờ cho đọc chữ: GTV đi theo dòng đang gõ (⌫, ← →), còn click vào một từ cũ rồi gõ phím dấu thì ra con số
- **Google Sheets và các trình soạn thảo trên web** — CKEditor 4 và 5, TinyMCE, Ace, Monaco, Trix, Editor.js, Slate (Discord), Quill (Slack), ProseMirror, Lexical…: gõ thẳng, không gạch chân, trong ô bảng tính lẫn khi in đậm, xoá rồi gõ lại, dừng tay giữa từ. CodeMirror 5 (HackMD, HedgeDoc, CodePen, W3Schools) tự làm ⌫ và mũi tên rồi làm trống ô nhập của nó; ở đó GTV tự xoá chữ thay trang nên từ vẫn ra dấu (ở Firefox, Zen, LibreWolf: trừ lần ⌫ đầu tiên sau khi bấm vào trang); từ cũ mà con trỏ được dời về thì không sửa dấu được
- Ứng dụng Java chạy JetBrains Runtime (IntelliJ, Android Studio…): gõ thẳng, không gạch chân — AWT của JetBrains Runtime nhận vùng thay chữ của bộ gõ. Riêng ứng dụng giao diện Compose Desktop (AB Download Manager…) soạn từng từ: ô chữ của Compose bỏ qua vùng thay đó
- Ứng dụng Java chạy JDK gốc (Burp Suite, Ghidra, JMeter…): AWT của JDK gốc bỏ vùng thay chữ của bộ gõ. **GTV tự nạp trợ thủ Java của nó vào máy ảo của ứng dụng thì gõ thẳng như ô thường** — không gạch chân, con trỏ đứng sau chữ, phím tắt / mũi tên bấm ngay sau từ vẫn ăn. Việc nạp diễn ra lúc ô nhập liệu của ứng dụng nhận focus, qua cổng attach của máy ảo (cổng `jcmd` / VisualVM dùng), không cần cấu hình gì ở ứng dụng nên không mất khi ứng dụng cập nhật; tắt ở menu GTV: *Tự nạp trợ thủ vào ứng dụng Java*. Trợ thủ (mã nguồn ở `JavaHelper/`) chỉ làm một việc trong máy ảo: đọc vùng cần thay GTV ghi ở đầu chuỗi gửi, chọn đúng vùng đó trong ô văn bản rồi cho ô chèn chữ — như `CInputMethod.selectRange` của JetBrains Runtime. Máy ảo không cho nạp lúc đang chạy (`-XX:-EnableDynamicAgentLoading`, `-XX:+DisableAttachMechanism`, ứng dụng trong sandbox) thì thêm một dòng vào tham số JVM của ứng dụng rồi mở lại nó (menu GTV: *Gõ thẳng trong … (Java)…* nêu lý do và chép sẵn dòng này):

  ```
  -javaagent:/Users/<tên>/Library/GTV/gtv-java-helper.jar
  ```

  Burp Suite: file `user.vmoptions` trong gói ứng dụng (cạnh `vmoptions.txt`), mỗi tham số một dòng — file này mất khi Burp cập nhật. Ghidra: dòng `VMARGS` trong `support/launch.properties`. Không có trợ thủ thì các ứng dụng này soạn từng từ như dòng dưới
- Ứng dụng GTK từ 3.24.24 (CherryTree, GIMP 3…), SDL 3 (ô chat trong game), Tk từ 8.6.10 (IDLE, ứng dụng tkinter), Emacs bản NS và terminal SwiftTerm nhúng: gõ thẳng, **không gạch chân**. Mỗi bộ công cụ này nhận một cách sửa chữ riêng qua InputMethodKit (GTK: độ dài vùng thay; SDL 3 và Tk: một lần chèn có vùng thay là một phím ⌫, đúng cách bảng dấu lúc giữ phím của macOS sửa chữ; Emacs, SwiftTerm: ký tự xoá trong chuỗi chèn), GTV nhận ra bộ nào từ chính thư viện của ứng dụng. Chúng không cho bộ gõ đọc chữ, nên GTV chỉ sửa chữ nó vừa thấy gõ ra, và đối chiếu với con trỏ trên màn hình: ứng dụng tự xoá ô hay đổi ô thì thôi không sửa
- Ứng dụng bỏ qua cách thay chữ trực tiếp — Java chạy JDK gốc không có trợ thủ (AWT bỏ vùng thay chữ), Compose Desktop, Qt 5 và Qt 6.0 / 6.1 (VLC, KeePassXC…), GTK 2, GTK 4 tới 4.20 và Inkscape, winit (egui, iced, Alacritty…), SDL 2, Jump Desktop, Tk trước 8.6.10, Blender, ứng dụng Windows chạy bằng Wine / CrossOver, LibreOffice, MacVim, terminal xterm.dart nhúng: GTV soạn từ đang gõ bằng *marked text* của InputMethodKit — cách duy nhất các bộ công cụ này cho bộ gõ sửa chữ đã gõ. Trong lúc gõ một từ, ứng dụng vẽ gạch chân cho phần đang soạn (như với bộ gõ tiếng Nhật / Trung); gõ xong từ thì hết. Ứng dụng winit (đã kiểm chứng: RustCord — egui 0.29, vẽ phần đang soạn như một vùng bôi nền): từ đang soạn được chốt khi gõ dấu cách / dấu câu / ⏎, khi ⌘ / ⌃ / ⌥ được nhấn, hoặc sau 1 giây không gõ; mũi tên bấm ngay sau chữ cuối của từ đang soạn bị egui bỏ một lần (bấm lại)
- **Ứng dụng winit không gạch chân / bôi nền** (RustCord, Serein…; tuỳ chọn): menu GTV → "Ứng dụng winit: gõ không gạch chân — cấp quyền gửi phím…", rồi tự bật công tắc GTV trong Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Trợ năng. Khi có quyền, ở các ứng dụng winit không phải terminal GTV gõ như ở ứng dụng thường: chữ đi thẳng vào ô; ở phím phải sửa chữ (phím dấu…), GTV giữ phím đó lại, gửi vài phím ⌫ qua hệ thống cho ứng dụng xoá phần khác đi, và chốt phần chữ mới bằng InputMethodKit ngay ở phím ⌫ cuối — phím dấu không bao giờ hiện nguyên văn trong ô. Chỉ dùng ở ứng dụng winit; mọi ứng dụng khác không đổi. Không có quyền (hoặc bỏ dấu tích ở mục menu): soạn từng từ như dòng trên. Đã chạy trên RustCord và Serein thật; các ứng dụng winit khác dùng chung đường này. Ở RustCord, ⌥⌫ sau một từ có dấu xoá cả từ (egui 0.29 của nó chỉ coi chữ không dấu là chữ của từ — `đẳng` ⌥⌫ còn `đẳ`; GTV tự xoá cả từ bằng phím ⌫ khi biết chữ đứng trước con trỏ, tức chữ gõ liền từ lần click / dời con trỏ gần nhất)
- Ứng dụng GTV chưa biết, có ô tự vẽ không cho biết vị trí con trỏ: GTV nhận ra ở phím sửa đầu tiên, từ sau soạn bằng marked text — không đoán vị trí nên không xoá nhầm
- Không bộ gõ nào của macOS gõ được ở chỗ ứng dụng không chuyển phím cho bộ gõ (trò chơi chỉ đọc phím thô, màn hình máy từ xa của Jump Desktop…): màn hình RDP của Royal TSX (dùng bộ gõ tiếng Việt bên Windows — Windows 10/11 có sẵn "Vietnamese Telex" — hoặc Windows App của Microsoft ở chế độ Unicode, ⌃⌘U), ô tìm nhanh trong danh sách file của Nimble Commander (bấm vào ô hiện truy vấn ở đầu bảng rồi gõ)

## Chạy như một app riêng

- Mở GTV từ Applications/Spotlight: app tự cài bộ gõ vào `~/Library/Input Methods` và tự chọn nó. Không cần vào Cài đặt bàn phím. macOS chỉ hỏi cho phép thêm bộ gõ ở lần cài đầu tiên.
- GTV có 2 chế độ: **Tiếng Việt (GTV)** và **Tiếng Anh (GTV)**. Biểu tượng bộ gõ của macOS hiện **V** / **E** theo chế độ.
- Chuyển Anh/Việt: nhấn rồi nhả **⌘⇧ (Command + Shift)** (đổi được trong menu: ⌘⇧, ⌃⇧, ⌥⇧ hoặc không dùng), chọn trong menu bộ gõ, hoặc phím 🌐 / Ctrl+Space. Có âm báo của hệ thống khi chuyển (tắt được trong menu). Chế độ chỉ đổi khi người dùng đổi: ⌘⇧ kèm phím khác (⌘⇧C, ⌘⇧4…) không tính, ⌘⇧ bấm hụt ngay trước lúc ⌘Tab sang ứng dụng khác cũng không (đổi sang tiếng Anh mà chưa gõ phím nào đã sang ứng dụng khác ngay thì giữ tiếng Việt), và chế độ macOS tự chọn lại cho ứng dụng vừa mở bị bỏ qua. Điều khiển máy từ xa (Chrome Remote Desktop…) trên macOS 27 thì GTV phải đối chiếu bộ đếm phím của hệ thống nên biểu tượng / âm báo có thể tới chậm nhất nửa giây (chữ gõ ngay sau phím tắt thì đúng chế độ mới). Không bao giờ gõ tiếng Anh: chọn "Không dùng" ở *Phím chuyển Anh/Việt*.
- **Khoá ở Tiếng Việt** (trong menu bộ gõ, mặc định tắt): không phím tắt, ứng dụng, công cụ hay chính macOS nào đưa GTV sang tiếng Anh được; máy bị đẩy sang ABC (ô mật khẩu, công cụ khác) thì GTV tự quay về ngay khi rời chỗ đó. Bộ gõ khác do bạn chọn (tiếng Nhật…) và các ứng dụng trong danh sách *không gõ tiếng Việt* thì để yên. Bỏ khoá bằng chính mục ấy, hay bấm *Gõ tiếng Việt*.
- Mọi cài đặt nằm trong **menu bộ gõ của macOS**. Muốn có biểu tượng V/E riêng như Unikey thì bật *Hiện biểu tượng GTV trên thanh menu*.
- **Chọn GTV khi đăng nhập** (macOS 13 trở lên; mặc định bật, tắt được trong menu): GTV.app nằm trong *Mở khi đăng nhập*; khi đăng nhập nếu đang ở bộ gõ khác (vd. ABC) thì tự chọn Tiếng Việt (GTV), nếu đang ở GTV thì giữ nguyên chế độ.
- Nhiều bộ gõ (vd. GTV + tiếng Nhật): đổi giữa các bộ gõ bằng phím 🌐 / ⌃Space của macOS; ⌘⇧ chỉ chuyển Việt ↔ Anh khi đang ở GTV. Không cần bỏ ABC: nó chỉ nằm trong vòng xoay của 🌐 / ⌃Space; lúc đăng nhập GTV tự được chọn, và khi thoát GTV hệ thống quay về ABC.
- **Thoát GTV** trong menu: chuyển về bàn phím ABC rồi tắt hẳn. Mở lại GTV để dùng tiếp (không bị hỏi lại).

Bên trong, phần gõ là một input source của macOS (`GTVInput.app`), vì chỉ input source mới thay được
chữ trong ô nhập liệu mà không phải gửi phím Backspace giả.

Vì sao tiếng Anh là một chế độ của GTV chứ không chuyển sang bàn phím ABC: khi một input method được
chọn từ một tiến trình nền, ứng dụng đang dùng thường không gắn nó vào ô đang gõ (biểu tượng hiện V mà gõ
ra số, tới khi ô mất focus rồi có lại). Chuyển giữa 2 chế độ của cùng một bộ gõ thì không gặp chuyện đó:
không nháy, ⌘⇧ luôn do bộ gõ bắt được, không cần theo dõi phím nền. Lúc buộc phải về từ ABC (mở khoá máy,
đăng nhập), GTV đi qua chế độ kia của nó rồi về, liền một mạch: ứng dụng phải tự đổi thật nên ô được gắn,
không phải giành focus của cửa sổ nào.

Khi cập nhật, GTV chỉ chép đè các file bên trong bộ gõ chứ không xoá thư mục của nó (xoá thư mục sẽ
khiến macOS gỡ bộ gõ khỏi danh sách và hỏi lại người dùng).

## Hiệu năng

- Chỉ một tiến trình chạy ngầm: bộ nhớ thực dùng ~12 MB, không tốn CPU khi rảnh (không timer, không
  event tap, không theo dõi phím nền, không gửi phím giả, không cần quyền Trợ năng — trừ kiểu gõ không gạch chân cho ứng dụng
  winit, nếu bạn tự bật)
- Phím thường không cần thêm dấu được trả lại cho ứng dụng xử lý như bình thường; GTV chỉ can thiệp khi thật sự cần đổi chữ
- Ở chế độ E, phím đi thẳng qua mà không xử lý gì thêm

## Build & phát hành

Cần Xcode trên macOS 12 trở lên.

- **Xcode:** mở `GTV.xcodeproj`, chọn scheme **GTV**, bấm Run (⌘R) hoặc Test (⌘U).
  Project được sinh từ `project.yml` bằng [XcodeGen](https://github.com/yonaskolb/XcodeGen):
  thêm/xoá file hay đổi cài đặt build thì sửa `project.yml` rồi chạy `xcodegen`.
  (`GTV.xcodeproj` vẫn mở bình thường khi không có XcodeGen.)
- **Dòng lệnh:**

```bash
./build.sh       # build/GTV.app (Release, universal arm64 + x86_64)
./dmg.sh         # build/GTV-<phiên bản>.dmg để gửi cho người dùng
./install.sh     # (lúc phát triển) build, chép vào /Applications và mở
./uninstall.sh   # gỡ
xcrun swift test # chạy nhanh test của bộ xử lý gõ
```

Người dùng chỉ cần mở file `.dmg`, kéo **GTV** vào **Applications**, rồi mở GTV.

### Ký & notarize

Đang đi mua acc dev :(

## Cấu trúc

```
project.yml           Cấu hình Xcode project (XcodeGen) -> GTV.xcodeproj
Sources/VietEngine/   Bộ xử lý gõ thuần Swift (không phụ thuộc AppKit)
  Engine.swift        Phân tích âm tiết, biến đổi Telex/VNI, đặt dấu, khôi phục
  Tables.swift        Bảng mã Unicode/TCVN3, quy tắc âm tiết hợp lệ
  Session.swift       Nối engine với ô nhập liệu: thay văn bản, phát hiện văn bản bị đổi
                      ngoài tầm bộ gõ (Cmd+A, Cmd+Z, chuột...) và đọc lại từ trên màn hình
Sources/GTVInput/     Bộ gõ (InputMethodKit) + biểu tượng V/E, chạy chung một tiến trình
  InputController.swift  Nhận phím, phím tắt chuyển Anh/Việt, chuyển cho Session
  StatusController.swift Theo dõi Anh/Việt; biểu tượng V/E (tuỳ chọn) trên thanh menu
  AppMenu.swift       Menu cài đặt (menu bộ gõ macOS và biểu tượng V/E)
  Modes.swift         Chế độ Tiếng Việt/Tiếng Anh, ứng dụng loại trừ
  InputSources.swift  Đọc/chọn bộ gõ của macOS
  Hotkey.swift        Nhận biết nhấn-nhả phím tắt "trơn" (không kèm phím/click khác; luật thuần: VietEngine/ModeGuard)
  Settings.swift      Cài đặt (UserDefaults)
Sources/GTVLauncher/  GTV.app: cài/cập nhật bộ gõ, chọn nó, khởi động rồi thoát
Resources/            Info.plist, icon (vẽ lại bằng scripts/make_icon*.swift)
Tests/                Test engine + Session (ô nhập liệu giả có gợi ý tự động, Cmd+A...)
```
