# Nhật ký thay đổi

Mỗi phiên bản là một mục `## <phiên bản> — <ngày>`. Nội dung của mục được dùng nguyên văn làm release
note trên trang GitHub Releases (workflow `Release`). Phiên bản phải khớp `MARKETING_VERSION` trong
`project.yml`.

## 1.25.0 — 2027-01-02

**Tóm tắt.** Khung chat của ứng dụng Claude trên Mac: gửi tin xong gõ tiếp là ra dấu ngay từ chữ đầu, nghỉ tay rồi xoá và gõ lại cũng đúng, không còn ký tự lạ. CodePen, W3Schools, HackMD: ⌫ rồi gõ tiếp vẫn ra dấu, kể cả ở lần ⌫ đầu tiên. Terminal trong Firefox, Zen, LibreWolf: từ đầu viết hoa không còn kèm ký tự vô hình.

### Sửa lỗi
- **Khung chat của ứng dụng Claude: từ đầu tiên của tin kế tiếp hiện "d9" một lúc rồi mới thành "đ"; Telex thì ra hẳn "ddẳng". Nghỉ tay rồi ⌫ hay bấm phím dấu, có lúc ra chữ thô hoặc kèm hai ký tự lạ** ("cu5" ra "cu", hai ô vuông, rồi "ụ"). Ứng dụng ấy tự ghi lại chữ vừa gõ và báo cho bộ gõ chậm đúng một phím,
  nên GTV tưởng khung chat là một terminal. Nay GTV đòi bằng chứng khác hẳn trước khi coi một ô ở đó là terminal, và hiểu đúng chỗ của chữ khi ô báo chậm. Trên 1.500 tin mô phỏng báo chậm như vậy, 1.24.0 sai 190, nay 3; ở 9.000 phiên cố tình làm khó, ký tự lạ từng lọt vào gần 2.900 phiên, nay 2.
- **Trình soạn CodeMirror 5 (CodePen, W3Schools, HackMD, HedgeDoc, phpMyAdmin) trong Chrome, Helium, Brave, Edge: ⌫ lần đầu rồi bấm phím dấu thì con số nằm nguyên** ("tuye65t", ⌫ ⌫, 3 ra "tuy3"). Nay đúng từ lần ⌫ đầu tiên.
- **Cũng ở đó, máy chậm thì ⌫ có lúc làm từ bị viết thêm lần nữa** ("tie61njến"). Lần sửa GTV gửi ngay sau một phím có khi tới trình duyệt lúc nó còn chưa xong phím ấy. Nay GTV chờ thêm hai phần nghìn giây. Ô nào của trang web trong Chrome và ứng dụng Electron cũng được lợi.
- **Terminal xterm.js mở lần đầu ở Firefox, Zen, LibreWolf: từ đầu tiên viết hoa kèm một ký tự không bề rộng** ("Đ", ký tự ấy, rồi "úng"), có khi cả chữ "x".
- **Zen, Firefox, LibreWolf: bấm ⌘A, ⌫ hay phím mũi tên trong một ô còn trống rồi gõ ngay, lúc trang còn đang tải, thì con số nằm lộ ra chừng 0,2 giây** (thấy ở ô tìm của Wikipedia và khung chat Gemini).
- Đổi Telex ↔ VNI khi từ đang gõ dở: từ kế tiếp vẫn gõ theo kiểu cũ.

### Cần biết
- Ứng dụng Claude: terminal nằm trong chính ứng dụng ấy, mà chương trình ở đó tự vẽ con trỏ (Claude Code, vim): lần đầu gõ vào, con số của từ đầu tiên hiện chừng một phần bảy giây rồi mới thành dấu. Từ đó trở đi thì ra ngay.
- CodeMirror 5, mọi trình duyệt: dùng mũi tên lùi về một từ cũ rồi bấm phím dấu thì con số nằm nguyên. Trang không cho bộ gõ thấy chữ cũ, cũng không nhận lệnh xoá nào ở đó. Ở Firefox, Zen, LibreWolf thì cả lần ⌫ đầu tiên sau khi bấm vào trang cũng vậy.
- Xterm.js tự nó có lúc bỏ sót một lần bỏ dấu ("hom nay"), như đã nói ở 1.24.0: 0 trên 1.412 lần ở nhịp gõ 70 mili giây một phím.
- Terminal trong trang, máy đứng hình trên nửa giây đúng lúc gõ những từ đầu tiên sau khi bấm vào nó: các từ ấy có khi nằm nguyên con số, các từ sau thì đúng.
- Google Docs tự viết hoa đầu câu, mà trang đang chậm: thỉnh thoảng chữ hoa ấy mất đi khi dấu vào sau ("đi" thay vì "Đi").
- Monkeytype ở Zen, Firefox, LibreWolf: dấu vẫn chưa vào được. Đang làm cho bản sau.

## 1.24.0 — 2027-01-02

**Tóm tắt.** Terminal trong Chrome, Helium, Brave, Edge và VS Code: con số của phím dấu không còn lóe lên trước khi thành dấu, và máy khựng giữa lúc gõ thì vẫn ra dấu ngay. Google Docs: gõ vào tài liệu đã có sẵn chữ lúc trang còn đang tải thì không lần sửa nào đụng tới chữ cũ nữa.
Terminal kiểu fx.sh: sang ứng dụng khác rồi quay về vẫn gõ được như trước. HackMD, W3Schools, Monkeytype trong Safari và ứng dụng WebKit: hết mất dấu, thừa chữ.

### Sửa lỗi
- **Terminal trong trang web, trong VS Code và các ứng dụng cùng họ: "cha2" hiện ra một khung hình rồi mới thành "chà".** Chuỗi sửa của GTV mở đầu bằng chính phím vừa gõ rồi mới xoá nó, và terminal có lúc vẽ đúng vào giữa hai việc ấy. Nay trong chuỗi chỉ còn ký tự xoá và chữ mới.
- **Cũng ở đó, máy hay trang khựng một lúc giữa khi đang gõ: cả cục phím nằm nguyên con số tới lúc gõ xong, có khi nằm luôn.** Nay dấu hiện ngay từng phím khi trang tỉnh lại. Trên 1.200 câu gõ dồn mô phỏng, 1.23.0 đúng chừng 1.165, nay 1.196 tới 1.200; con số từng lộ ra trung bình 49 mili giây mỗi lần khựng, nay không.
  Dòng kế tiếp gõ luôn sau ⏎, và ⏎ bấm ngay khi máy vừa tỉnh, cũng đúng. Gõ bình thường thì không chậm đi.
- **Google Docs đã có sẵn chữ, mở ra gõ ngay lúc trang còn đang tải: dấu đầu tiên có thể đè lên đầu đoạn văn** ("Nam |nay", gõ "d9" ra "đ9nay"). Lỗi này có ở mọi bản trước. Nay GTV đợi thấy chữ vừa gõ nằm ở đâu trong đoạn rồi mới sửa. Trên 13.771 phiên mô phỏng có chữ sẵn, 1.23.0 làm hỏng chữ cũ ở 46 phiên, nay không
  phiên nào.
- **Google Docs lúc trang chậm hay đứng hình: còn sót ký tự xoá vô hình, từ nằm nguyên con số, hay mất chữ.** Cả khi trang tự viết hoa chữ đầu câu, khi gõ xen một từ tiếng Anh, khi cửa sổ vừa đổi cỡ.
- **Terminal kiểu wterm (fx.sh): đang gõ mà một ứng dụng khác ra trước rồi quay về, gõ nhanh thì các từ nằm nguyên con số.** GTV nhận nhầm terminal ấy thành loại khác. Trên 9.422 phiên mô phỏng như vậy, 1.23.0 nhận nhầm 6.549, nay 7.
- **Đang gõ trong terminal, ⏎ hay một cú bấm chuột đưa con trỏ sang một ô thường của cùng trang: ký tự xoá vô hình lọt vào ô ấy** ("Gi2␡␡ìk…"). Nay GTV nhận ra ô đã đổi, và nếu lỡ thì tự dọn.
- **Gõ vài chữ ở chế độ tiếng Anh rồi về tiếng Việt, ở terminal trong trang và ở Google Docs vừa mở: từ đầu tiên thừa chữ hay kèm ký tự xoá.**
- **Ứng dụng dùng WebKit và Safari:**
  - Rời terminal rồi quay lại, từ đầu tiên viết hoa ("Đây", "VIỆT") ra dấu ngay. Ở 1.23.0 dấu hiện muộn một chữ, viết hoa cả từ thì nằm nguyên không dấu.
  - CodeMirror 5 (HackMD, HedgeDoc, W3Schools, phpMyAdmin): ⌫ giữa từ rồi bấm phím dấu vẫn ra dấu ("tuye65t", ⌫ ⌫, 3 từng ra "tuy3"). Ở mỗi trang, GTV nhận ra trình soạn ấy từ đoạn gõ dài ba chữ đầu tiên.
  - Monaco: từ mở đầu bằng chữ hoa không còn thừa chữ.
  - Trang luyện gõ Monkeytype: dấu vào được, kể cả khi trang chặn lần thay chữ.

### Cần biết
- Xterm.js tự nó có lúc bỏ sót một lần bỏ dấu ("hom nay"): nó đọc ô nhập của mình trước khi chữ kịp tới, mà GTV không nhìn được chữ trên màn hình của nó nên không biết để gửi lại. Đo trong terminal của VS Code: gõ nhanh 70 mili giây một phím thì 0 trên 1.412 lần bỏ dấu, kể cả lúc máy quá tải;
  33 mili giây một phím mà máy quá tải thì chừng 4 trên 1.000, như 1.23.0.
- Terminal trong trang, máy đứng hình trên nửa giây đúng lúc gõ những từ đầu tiên sau khi bấm vào nó: các từ ấy có khi nằm nguyên con số, các từ sau thì đúng.
- Trang đứng hình mà ngay lúc ấy ⏎ vừa đưa con trỏ sang một ô khác, và cả dòng sau kể cả ⏎ đã được gõ xong trước khi nó tỉnh: dấu ⏎ thứ hai có thể thành một dấu xuống dòng trong ô ấy.
- Google Docs tự viết hoa đầu câu, mà trang đang chậm: thỉnh thoảng chữ hoa ấy mất đi khi dấu vào sau ("đi" thay vì "Đi").
- Terminal xterm.js mà GTV mới gặp lần đầu ở Firefox, Zen, LibreWolf: từ đầu tiên viết hoa thì có lúc kèm một ký tự không bề rộng ("Đ" rồi ký tự ấy rồi "úng"). Trên máy ảo chậm: 2–3 lần trên 100, 1.23.0 cũng vậy; trên máy thật chưa thấy lần nào. Để bản sau.
- CodeMirror 5 trong Safari và ứng dụng WebKit: dùng mũi tên lùi về một từ cũ rồi bấm phím dấu thì con số vẫn nằm nguyên.
- Monkeytype ở Zen, Firefox, LibreWolf: dấu vẫn chưa vào được, dù ghi chú 1.22.0 đã hẹn. Firefox thay chữ bằng hai bước, trang chen vào giữa, và chưa có cách nào không gạch chân mà trang ấy chịu nhận.

## 1.23.0 — 2027-01-01

**Tóm tắt.** Gõ được trong terminal của các ứng dụng nhúng xterm.js bằng WebKit (trình quản lý SSH, ứng dụng Tauri…) và terminal mở trong Safari: ra dấu ngay, không gạch chân. Trước đây mọi từ ở đó nằm nguyên con số hoặc thừa chữ.

### Sửa lỗi
- **Terminal xterm.js trong ứng dụng dùng WebKit và trong Safari: "xin cha2o" nằm nguyên, hoặc "dđ", "tieesng".** Xterm.js in chữ ngay khi phím được bấm và không để nó vào ô nhập, nên GTV tưởng ô ấy báo con trỏ chậm và bỏ cuộc. Nay GTV nhận ra terminal
  từ chính nó: chữ vừa gõ không vào ô, mà ô lại nhích theo đúng một cột. Từ đó nó sửa dấu như ở mọi terminal khác. Trong 71 bài gõ thật, 1.22.0 chỉ đúng 2 bài; nay một ứng dụng WebKit trên macOS 27 đúng cả 71.
- **Terminal kiểu wterm (fx.sh) trong Safari: chữ bị gạch chân và chỉ tới terminal khi hết từ, ⌫ rồi gõ dấu thì ra con số.** Nay gõ thẳng như ở trình duyệt khác: 1.22.0 đúng 49 trên 71 bài, nay đủ 71.
- Máy chủ ở xa in chữ lại muộn, chương trình chiếm cả màn hình (khung chat trong terminal), phím tới dồn một cục sau khi máy khựng: cũng ra dấu.

### Cần biết
- Ngay sau khi bấm vào terminal, từ đầu tiên mở đầu bằng chữ hoa ("Đây") thì dấu hiện muộn một chữ; lần đầu tiên ở một ứng dụng chưa từng gõ terminal, từ ấy có thể thiếu dấu. Viết hoa cả từ ("VIỆT") ngay lúc đó thì từ ấy nằm nguyên không dấu. Các từ sau thì đúng.
- fx.sh và các terminal kiểu wterm trong Safari, khi chương trình đang chạy giấu con trỏ và để nó nằm yên một chỗ: sau vài từ GTV có khi chuyển sang soạn từng từ (gạch chân) như bản trước. Bấm chuột vào terminal thì nó gõ thẳng lại.
- Trang trong Safari hay ứng dụng WebKit mà nuốt phím nhưng không phải terminal (trình soạn tự vẽ chữ, màn hình từ xa mở trong trình duyệt): vài dấu đầu tiên có thể thừa chữ và kèm một ký tự xoá vô hình, rồi GTV nhận ra và soạn từng từ như bản trước.
- Ô thường không bị ảnh hưởng: chỉ cần một chữ thường vào được ô là GTV gõ như trước.

## 1.22.0 — 2026-12-31

**Tóm tắt.** Google Docs, Google Slides: tab vừa mở, gõ ngay là ra dấu, kể cả từ đầu tiên và lúc trang còn đang tải. "đẳng" không còn thành "d9ẳng". Zen, Firefox, LibreWolf: xoá cả ô bằng ⌘A, ⌫ rồi gõ lại thì con số không còn nằm trơ hơn một giây.
Google Sheets, trang luyện gõ (Monkeytype), trình soạn thảo trên web (CodeMirror 5, Ace, CKEditor 4) không còn mất dấu hay thừa chữ.

### Sửa lỗi
- **Google Docs, Slides, tab vừa mở: từ đầu tiên ra "d9ẳng" ở Zen, Firefox, LibreWolf, và ra "dxđẳng" ở Chrome, Helium, Brave, Edge.** Có từ 1.16.0. Tới lần đầu con trỏ dời đi, trang Docs không cho bộ gõ thấy gì của tài liệu, nên GTV tưởng
  đó là một ô trống hay một terminal. Nay GTV nhận ra trang ấy và gõ đúng kiểu của nó. Đo trên 28 bài gõ ở tab vừa mở: 1.21.0 đúng 4 bài ở Helium, 20 bài ở Zen và Firefox; nay đúng cả 28.
- **Cũng ở tab ấy, lúc trang còn đang tải hay đứng khựng: chữ gõ trong lúc đó mất dấu, hoặc lẫn ký tự xoá vô hình.** Nay GTV nhớ các phím đã gõ và sửa lại ngay khi trang trả lời. ⌫ giữa từ, bôi đen chữ vừa gõ rồi gõ đè cũng đúng.
- **Zen, Firefox, LibreWolf, ở mọi ô: ⌘A, ⌫ rồi gõ lại thì con số của từ đầu tiên nằm trơ hơn một giây ("u72", "cu5") rồi mới thành dấu.** Trình duyệt chưa kịp báo con trỏ về đầu ô nên GTV chờ. Nay nó hiểu ngay ô vừa được xoá trắng.
  Gõ thật trên Google, YouTube, Google Dịch, Maps, Wikipedia, ChatGPT, Gemini, Bing, DuckDuckGo ở Zen: không còn con số nào hiện ra.
- **Google Sheets: gõ dở một từ trong ô, dừng tay, rồi bấm phím dấu: "cuụ" thay vì "cụ".** Dừng tay chừng một phần tư giây là Sheets lặng lẽ bỏ một ký tự vô hình ở đầu ô, và mọi vị trí lệch đi một.
- **Google Sheets, gõ thật nhanh ngay khi chọn ô: từ đầu ra "d9ẳng".** Phím thứ hai tới đúng lúc trang chuyển sang ô soạn. Nay GTV ghép lại các phím ấy.
- **Trang luyện gõ (Monkeytype) ở Chrome, Helium, Brave, Edge: mất dấu ở từ đứng sau một từ không dấu ("đợi" ra "dợi"), và mất cả chữ ở từ cuối dòng ("thầy" ra "th").** Trang ấy tự đặt lại ô sau mỗi dấu cách, và chặn lần thay chữ khi
  dòng sắp tràn. Nay gõ thật trên Monkeytype ở Helium: 180 trên 180 từ đúng.
- **HackMD, HedgeDoc, CodePen, W3Schools và các trang dùng CodeMirror 5: ⌫ giữa một từ rồi gõ tiếp thì thừa chữ** ("d9a3đả8ng", "hoàòa", "đảng ẳ"); **← rồi bấm phím dấu cũng vậy** ("lớnờn"). Trang tự làm hai phím ấy rồi lặng lẽ làm trống
  ô nhập của nó. Nay GTV tự xoá chữ trong ô, nên phần còn lại của từ vẫn ra dấu (còn lại gì thì xem "Cần biết").
- **Ace ở Zen, Firefox, LibreWolf: từ đầu mở bằng chữ hoa ra "úng rồi Đ" thay vì "Đúng rồi".**
- **CKEditor 4 ở Zen, Firefox, LibreWolf: ⌘A rồi gõ đè thì thừa một chữ** ("đẳng d").

### Cần biết
- Google Docs ở Chrome, Helium, Brave, Edge: lần đầu tiên gõ vào một tab mới ở một cỡ cửa sổ, con số của phím dấu đầu tiên có khi lóe lên chừng hai khung hình. GTV nhớ chỗ ấy, từ lần sau thì không.
- CodeMirror 5 (HackMD, HedgeDoc, CodePen, W3Schools): lần ⌫ ĐẦU TIÊN sau khi bấm vào trang, GTV chưa biết đó là loại trang nào, nên từ đang gõ dở có thể nằm nguyên con số. Một lần ⌫ gõ liền tay là đủ để nó biết, từ đó về sau thì đúng. Dời con trỏ về một từ cũ rồi bấm
  phím dấu thì dấu không vào được: con số nằm nguyên, có khi không hiện ra gì. Trang không cho bộ gõ thấy chữ ở đó.
- Monkeytype ở Chrome, Helium, Brave, Edge: gõ dồn thật nhanh hay lúc máy đang bận thì từ cuối dòng vẫn có lần mất chữ (1 trên 18 lượt gõ thử trên máy ảo). Trang chặn lần thay chữ, và GTV cần vài chục mili giây để đặt lại.
- Monkeytype ở Zen, Firefox, LibreWolf: dấu chưa vào được ("này" ra "nayày"), như các bản trước. Trang luôn kéo con trỏ về cuối ô, còn Firefox thay chữ bằng hai bước nên bước sau rơi nhầm chỗ. Các trang luyện gõ khác như 10fastfingers thì được. Đang sửa cho bản kế tiếp.
- Ô điền trong tệp PDF mở ngay trong Helium: trình duyệt không đưa phím nào cho bộ gõ của macOS, nên không gõ được dấu. Mở tệp ấy bằng Preview thì gõ được.

## 1.21.0 — 2026-12-29

**Tóm tắt.** Bấm phím số thì chỉ hiện dấu: con số không còn nhảy ra trước rồi mới thành dấu — ở Zalo, ứng dụng Claude, khung chat trong VS Code, và khi bấm chuột vào một từ có sẵn để sửa dấu ở mọi trình duyệt. Gửi tin bằng nút bấm rồi mở đầu tin sau
bằng một con số ("1 cái"): số ấy không còn bị mất. Đang gõ dở một từ mà bấm sang ô khác rồi gõ ngay: từ đầu tiên ở chỗ mới ra dấu.

### Sửa lỗi
- **Zalo, ứng dụng Claude, khung chat trong VS Code và mọi ô không cho bộ gõ biết con trỏ đứng ở đâu trên màn hình: phím số hiện ra ("cu5") rồi mới thành dấu ("cụ").** Gặp mỗi khi dừng tay chừng một giây giữa một từ, hay xoá vài chữ
  rồi gõ lại. Có từ 1.15.8: GTV sợ trang vừa tự xoá ô nên cho phím ra trước để dò. Nay GTV đặt thẳng dấu vào. Chỉ khi chuột vừa được đụng tới (có thể là để bấm nút gửi) nó mới giữ phím lại chừng hai khung hình để hỏi trang; lần nào cũng
  xem lại để chắc là dấu đã vào.
- **Ở các ô ấy, gửi tin bằng nút bấm rồi mở đầu tin sau bằng một phím vốn là dấu của chữ vừa gửi: phím ấy mất hẳn.** "ban", nút gửi, "1 cái" ra " cái"; kiểu Telex thì "sao" ra "ao". GTV sửa chữ cũ, mà chữ cũ không còn ở đó. Nay nó thấy
  lần sửa không vào thì đưa phím ấy ra. Cũng lúc ấy, phím của tin trước có khi hiện lại ở tin sau ("ả", nút gửi, "tư" ra "a3tu7"): cũng đã hết.
- **Bấm chuột vào cuối một từ, ⌫, gõ lại chữ vừa xoá, nghỉ tay hay bấm chuột lần nữa, rồi mới bấm phím dấu: "lớn2", "chàỏ" thay vì "lờn", "chảo".** Chữ gõ lại nay được ghép vào từ ngay khi trang trả lời.
- **Bấm chuột vào ngay sau một từ rồi bấm phím dấu ("lớn" thành "lờn"): con số cũng hiện ra trước.** Ở Chrome, Helium, Brave, Edge, VS Code và ứng dụng Electron. Nay ra dấu ngay.
- **Firefox, Zen, LibreWolf: bấm sang ô khác rồi gõ ngay, "cu5" nằm đó tới tận phím kế tiếp.** Nay ra "cụ" ngay.
- **Bấm sang ô khác rồi gõ ngay ở trình duyệt nhân Chromium: từ đầu tiên ở đó nằm nguyên con số ("cu5", "D9úng", "Nguyê4n").** macOS báo cú bấm chuột cho bộ gõ chậm tới nửa giây, còn khi điều khiển máy từ xa thì không báo. Mấy phím đầu
  vì thế bị tính vào từ đang gõ dở ở ô cũ. Nay GTV nhớ các phím vừa gõ, hỏi trang xem chúng đang nằm ở đâu, và gõ tiếp từ đúng chỗ đó.
- **Cũng lúc ấy có khi mất chữ cái đầu ("quả" ra "ủa"), mất cả con số vừa gõ, hay thừa chữ ("dd" ra "ysdd").** GTV từng sửa từ cũ theo chỗ của nó ở ô cũ. Nay trước khi sửa một từ đã nằm yên một lúc, GTV hỏi trang xem từ ấy còn ngay trước con
  trỏ không.
- **Từ mở đầu bằng "ư", "ơ" gõ ngay sau ⏎ lúc trang còn bận: "uức" thay vì "ức".**

Đo trên 9.000 phiên gõ mô phỏng có nghỉ tay, xoá, bấm chuột, ở 32 kiểu ô của trình duyệt: trước đây 55% số phiên có con số hiện ra và 8% có chữ cuối cùng sai, nay 0,8% và 0,1%. Trong VS Code thật: 42 trên 42 bài có nghỉ tay từng hiện
con số, nay không bài nào.

### Cần biết
Chỉ ở các ô không cho biết con trỏ (Zalo, ứng dụng Claude, khung chat trong VS Code):
- Con số có khi vẫn hiện ra chừng một khung hình trong hai trường hợp: ô mới có đúng một chữ cái, nghỉ tay hơn một giây rồi mới gõ dấu cho nó ("a", nghỉ, "1"); hay đang gõ dở một từ mà dời chuột đi, rồi quay lại gõ đúng phím dấu của từ ấy.
  Lúc ấy GTV chưa biết bạn có vừa bấm nút gửi hay không, nên phải hỏi trang.
- Khi điều khiển máy từ xa, macOS không báo cú bấm chuột cho bộ gõ. Nếu chuột nằm yên trên nút gửi, bấm gửi, trả lời bằng đúng một phím vốn là dấu của chữ vừa gửi ("1"), rồi ⏎ ngay trong một phần năm giây: phím ấy có thể mất.

## 1.20.0 — 2026-12-28

**Tóm tắt.** Ô tự viết hoa trên web ("HỌ VÀ TÊN", tên trên thẻ, ô họ tên viết hoa chữ đầu) gõ được dấu ở mọi trình duyệt. Burp Suite, Ghidra và các ứng dụng Java khác: lùi về từ vừa gõ rồi bấm phím dấu ngay thì ra dấu.

### Sửa lỗi
- **Ô tự viết hoa ở Chrome, Helium, Brave, Edge và ứng dụng Electron: "nguye64n va8n a" ra "NGUYE64N VA8N A".** Trang đặt lại chữ trong ô sau mỗi phím, nên chữ trên trang không bao giờ giống chữ vừa gõ và GTV không nhận ra nó. Nay
  nhận ra, kể cả ô chỉ viết hoa chữ đầu mỗi từ, chỉ chữ đầu câu, hay đổi hết sang chữ thường. Firefox, Zen, LibreWolf: các ô ấy trước đây sai khi trang hơi chậm ("ĐAƯNGR CÁ AP"), nay cũng đúng.
- **Ô mã giảm giá, mã đặt chỗ ở Firefox, Zen, LibreWolf: "giam20" kiểu VNI ra "GIAM", mất con số.** Các ô ấy cũng tự viết hoa. Ở ô viết hoa mọi chữ, con số dính liền từ đầu tiên nay luôn là con số: "GIAM20", "HE2026", "LE1111".
- **Java (Burp Suite, Ghidra, JMeter…): gõ "lớn", dấu cách, ←, rồi 2 liền tay ra "lớn2".** Java dời con trỏ trước khi bộ gõ thấy phím mũi tên, và GTV từng đợi 0,15 giây mới tin con trỏ. Nay không đợi nữa: ra "lờn" dù bấm nhanh cỡ nào.
- **Tern qua ssh chậm, hay lúc máy khựng: ← rồi phím dấu có khi thay nhầm chữ** ("hoan", ←, 2 ra "oànn"). Màn hình chưa kịp dời con trỏ thì GTV không tin nó nữa; không chắc thì để nguyên con số.
- **Tern: máy khựng đúng lúc bấm ← xen với ⌫ thì phím dấu có khi nằm nguyên con số** ("lờ" ra "lớ2"). Ở dấu nhắc mà GTV đã sửa được chữ cũ một lần, nó suy ra số lần bấm từ chỗ con trỏ trên màn hình.

### Cần biết
- Ở ô viết hoa mọi chữ, từ đầu tiên mà gõ đè một dấu thanh khác ngay sau dấu thanh cũ ("hoa21") thì được hiểu là mã và nằm nguyên con số. Muốn đổi dấu thì xoá chữ có dấu rồi gõ lại. Từ sau trở đi vẫn đổi dấu như thường.
- Mã gõ y hệt một chữ Việt thì vẫn thành chữ ấy, như ở mọi ô khác: "le6" ra "LÊ". Gõ mã kiểu đó thì chuyển sang E (⌘⇧).

## 1.19.0 — 2026-12-27

**Tóm tắt.** Hết cảnh từ cuối nằm nguyên con số cho tới khi gõ thêm một phím ("cu5", thêm "t" mới ra "cụt"): ứng dụng trả lời rồi mà macOS quên đánh thức bộ gõ. Ô nhập mã từng ký tự, và từ đầu tiên lúc Orca hay VS Code vừa mở cũng ra dấu.

### Sửa lỗi
- **Ứng dụng hay trang đang bận: từ cuối nằm nguyên con số tới phím kế tiếp.** Bộ gõ hỏi ứng dụng thì macOS chờ câu trả lời bằng một vòng lặp, và xử lý luôn phím tới trong lúc ấy. Câu trả lời tới đúng lúc đó thì vòng chờ không
  thoát ra, mọi việc của bộ gõ đứng theo cho tới khi có phím khác. Gặp ở mọi ứng dụng, máy càng bận càng dễ gặp. GTV nay tự đánh thức vòng chờ. Đo trên macOS 27, Google Docs với trang chậm: trước đây 7 lượt gõ có 6 lần đứng hơn
  nửa giây, nay không lần nào.
- **Ô vừa gõ đầy (giới hạn số ký tự) mà vẫn gõ tiếp, rồi ⏎ hay bấm sang ô khác: ô sau có khi lẫn ký tự xoá vô hình** ("Ha2" kèm hai ký tự lạ rồi mới tới "à"), ở trình duyệt nhân Chromium. GTV từng tưởng ô đầy
  là một terminal. Lỗi có từ trước 1.18.0.
- **Ô nhập mã từng ký tự, tự nhảy sang ô kế tiếp, ở trình duyệt nhân Chromium:** gõ kiểu Telex thì hai chữ giống nhau liền nhau ("aa", "dd") mất một.
- **Orca: từ đầu tiên trong terminal ra "d9aại"** khi một phím tới đúng lúc GTV đang hỏi trang.
- **Terminal của VS Code vừa mở, còn đang nghẽn: từ đầu tiên ra "đa5i".**
- **Terminal của VS Code: từ đầu mở bằng chữ hoa, gõ nhầm một chữ rồi ⌫, rồi phím dấu thì nằm "A2" tới phím kế tiếp.** Nay ra "À" ngay.
- **Biểu mẫu: ô đã đầy (giới hạn số ký tự), bấm sang ô kế tiếp thì từ đầu ở đó ra "d9i"**, ở trình duyệt nhân Chromium.
- **Terminal của Apple, iTerm2: máy khựng đúng lúc bấm ← rồi ⌫, phím dấu xoá nhầm một chữ đứng trước** ("lờ" ra "ờn"). Nay GTV đối chiếu với màn hình; không chắc thì để nguyên con số, không đụng tới chữ khác.
- **⌘⇧ đổi V/E bị bỏ qua khi máy đang bận.** Máy bận thì GTV có lúc không đọc kịp bàn phím; nay nó hỏi bộ đếm phím của hệ thống, và chỉ đổi khi chắc chắn không có phím nào xen vào.
- **macOS 15, 26: quay về GTV từ ABC, biểu tượng có khi hiện E gần một giây** dù chữ gõ ra vẫn có dấu.

## 1.18.0 — 2026-12-27

**Tóm tắt.** Hết cảnh biểu tượng hiện V mà gõ ra số: mở khoá máy xong, một công cụ khác chọn bộ gõ, hay ứng dụng đang bận đúng lúc bộ gõ đổi, thì macOS không nối bộ gõ vào ô đang gõ. GTV nay chọn theo cách macOS không bỏ sót được. Trang chậm hơn tay gõ thì từ có bấm ⌫ cũng ra dấu.

### Sửa lỗi
- **Biểu tượng hiện V mà gõ ra số, phải bấm sang ô khác rồi quay lại mới được.** Khi một bộ gõ được chọn từ ngoài ứng dụng, macOS đổi biểu tượng trước rồi mới nhắn cho ứng dụng; ứng dụng hoặc tưởng đã xong, hoặc
  gắn bộ gõ rồi lại gỡ ra ngay lúc dọn bảng của "các bộ gõ khác". Lỗi có sẵn của macOS 15, 26, 27, mọi bộ gõ đều dính. Gặp khi GTV tự quay về từ ABC (mở khoá máy xong, macOS 27 hay để máy ở ABC; đăng nhập; vừa cập
  nhật), khi một công cụ như `im-select` chọn GTV, và khi đổi V/E đúng lúc ứng dụng đang bận. GTV nay nhờ chính ứng dụng đổi, hoặc chọn theo cách khiến ứng dụng phải tự đổi thật. Đo trên cả ba bản macOS: chọn thẳng từ
  ABC như trước đây nối được 0 trên 74 lần; nay GTV tự quay về thì gõ được ngay từ phím đầu, công cụ khác chọn GTV hay ứng dụng bận lúc đổi V/E thì GTV tự nối lại trong chưa đầy một giây.
- **Trang chậm hơn tay gõ: từ có bấm ⌫ nằm lại chữ thô** ("vieejt", "hoaf"). Nay GTV nhớ cả phím ⌫, và khi tay vừa nghỉ, chữ trên trang khớp đúng những gì đã gõ thì sửa một lần. Chữ thô cũng được sửa sớm hơn, ngay khi
  trang rảnh lại.
- **Trang tự xoá trắng ô khi còn chữ chưa kịp sửa** (gửi tin bằng nút bấm, ở trình duyệt nhân Chromium): phần sửa muộn không còn rơi vào ô đã trống.
- **Emacs: dừng tay nửa giây giữa từ thì phím dấu kế tiếp nằm nguyên con số** ("đả8ng"). Emacs báo một con số không phải chỗ con trỏ, và GTV tưởng đó là màn hình. Lỗi có từ 1.17.0.

## 1.17.0 — 2026-12-27

**Tóm tắt.** Ứng dụng GTK, SDL 3, Tk và Emacs gõ thẳng, không còn gạch chân. Máy nghẽn, trang chậm vẫn ra dấu trong fx.sh ở Zen, Firefox, LibreWolf. Tern đổi dấu được sau ⌫ và khi lùi về từ cũ. Chữ "Đ" đầu câu trong ô chat của extension VS Code hiện ra ngay.

### Mới
- **Ứng dụng GTK (từ 3.24.24), SDL 3, Tk (từ 8.6.10) và Emacs gõ thẳng, không gạch chân**: CherryTree, GIMP 3, ô chat trong game, IDLE… Trước đây từ đang gõ phải được soạn, ứng dụng vẽ gạch chân cho nó. Mỗi bộ công cụ này
  có một cách nhận chữ sửa riêng qua InputMethodKit; GTV nhận ra bộ nào từ chính thư viện của ứng dụng. Chúng không cho đọc chữ trong ô, nên GTV chỉ sửa chữ nó vừa thấy gõ ra và đối chiếu với con trỏ trên màn hình: ứng
  dụng tự xoá ô hay đổi ô thì thôi. Đã đo với GTK 3.24.38, SDL 3 và Tk 9.1 trên macOS 27, mỗi loại 34 bài.
- **Tern: đổi dấu được ngay sau ⌫ và khi lùi về một từ cũ**, và dấu gõ muộn ở từ đầu dòng ("lam2" ra "làm"), ở fish, zsh, bash, vim, Claude Code chạy trên máy này. Tern chỉ cho thay đoạn vừa chèn, nên trước đây các phím
  dấu ấy nằm nguyên con số; qua ssh, tmux, hay ở chương trình khác thì vẫn vậy.

### Sửa lỗi
- **Máy nghẽn thì fx.sh ở Zen, Firefox, LibreWolf ra chữ thô.** Trang cần hơn 40 mili giây cho mỗi phím thì GTV không kịp nhận ra đó là terminal trước khi tay gõ tiếp. Nay nó giữ được bằng chứng qua ⏎ và qua lúc nghỉ, và tự dò
  lại khi tay vừa ngừng một nhịp.
- **Từ tiếng Anh gõ kiểu Telex rồi ⏎ trong terminal của trang, ở Firefox, Zen, LibreWolf**: "user" chạy thành "ủe". ⏎ tới trang trước mọi lần sửa, nên nay các từ ấy hiện đúng phím đã gõ ngay trong lúc gõ.
- **Ô chat của extension trong VS Code: "Đ" đầu câu hiện "D9" cho tới phím kế tiếp.** Chrome không cho biết con trỏ của khung nhúng, và một chữ hoa thì terminal của VS Code cũng giữ lại, nên GTV phải đợi. Nay nó nhận ra khung nhúng.
- **Orca:** ứng dụng khựng đúng lúc gõ từ cuối thì từ ấy nằm nguyên con số tới phím kế tiếp. Nay nó được sửa khi tay vừa nghỉ.
- **Google Docs ở Zen, Firefox, LibreWolf: gõ nhanh hơn trang thì chữ bị lặp** ("tuyệt" ra "tuyeêệt"). Trang bận thì ô nhập ẩn của nó còn đang cho thấy vùng chọn của lần sửa trước, và GTV tưởng đã
  sang ô khác nên đổi cách sửa. Nay nó biết đó vẫn là ô ấy. Đã đo với trang bận 60 mili giây mỗi phím, tay gõ 40.
- **Ô giới hạn số ký tự ở Firefox, Zen, LibreWolf:** gõ tràn rồi ⌫ và gõ lại thì phím dấu nằm nguyên con số.

### Giới hạn đã biết
- Trang chậm hơn tay gõ: chữ hiện thô, được sửa khoảng một giây sau khi ngừng tay. Ở trình duyệt nhân Chromium, từ có bấm ⌫ đúng lúc trang đang nghẽn thì có thể ở lại nguyên chữ thô (sửa ở 1.18.0).
- Safari: ô giới hạn số ký tự đã đầy mà gõ tràn rồi ⌫ thì từ gõ lại còn nguyên con số.
- Qt 5 và Qt 6.0 / 6.1, SDL 2, GTK 2, LibreOffice, Blender, Wine: bộ công cụ không cho sửa chữ đã gõ, từ đang gõ vẫn phải được soạn.

## 1.16.0 — 2026-12-26

**Tóm tắt.** Google Docs và Google Slides gõ được dấu, không gạch chân. Có thêm *Khoá ở Tiếng Việt*: bật lên thì chế độ không bao giờ sang tiếng Anh nữa, dù bấm nhầm phím tắt hay vì ứng dụng, công cụ nào.

### Mới
- **Gõ được trong Google Docs, Google Slides**, ngay từ từ đầu tiên, ở Zen, Firefox, LibreWolf, Safari và mọi trình duyệt nhân Chromium. Tới 1.15.9 phím dấu ở đó nằm nguyên con số (`d9a38ng`),
  còn ở Chromium từ đầu tiên có thể kèm ký tự xoá vô hình. Trang tự vẽ chữ, chỉ cho bộ gõ thấy một ký tự giữ chỗ trước con trỏ; nay GTV thay từng ký tự một ngay trước con trỏ của tài liệu, đúng
  cách bảng dấu lúc giữ phím của macOS làm. Vẫn là InputMethodKit thuần. Đã đo ở bảy trình duyệt trên một trang viết lại theo mã nhập liệu công khai của Google Docs.
- **Khoá ở Tiếng Việt** (menu bộ gõ, mặc định tắt). Khi bật, phím tắt ⌘⇧ không có tác dụng, công cụ hay ứng dụng nào chọn "Tiếng Anh (GTV)" cũng bị từ chối, và máy bị đẩy sang ABC thì GTV quay
  về ngay khi rời chỗ đó. Bộ gõ khác do người dùng chọn và các ứng dụng trong danh sách *không gõ tiếng Việt* thì để yên.

### Sửa lỗi
- **Ra khỏi ô mật khẩu mà máy ở lại bàn phím ABC.** macOS tự đổi sang ABC ở ô mật khẩu, thường 2–8 giây sau mới trả lại, có lúc không trả. Nay GTV tự quay về nửa giây sau khi rời ô ấy, kể cả khi
  không bật khoá. ABC do người dùng tự chọn thì để yên.
- Bộ gõ khác có mã bắt đầu y như của GTV không còn bị GTV giành lại ngay khi được chọn.

### Giới hạn đã biết
- Google Docs ở Firefox, Zen, LibreWolf, Safari: trang không cho bộ gõ đọc chữ trong tài liệu, nên click vào một từ cũ rồi gõ phím dấu thì ra con số. Chữ vừa gõ, ⌫ và ← → thì đúng.

## 1.15.9 — 2026-12-25

**Tóm tắt.** Thêm một đường làm chế độ tự nhảy sang English đã bị chặn: đi lùi trong bảng chuyển ứng dụng (BetterCmdTab…) khi máy đang được điều khiển từ xa.

### Sửa lỗi
- **Chuyển ứng dụng bằng BetterCmdTab mà chế độ nhảy sang English.** Nhật ký trên máy người dùng: ⌘ giữ sẵn gần một giây, chạm ⇧ để lùi lại một ứng dụng, thả ra. Bảng chuyển ứng dụng ấy nuốt
  luôn phím Tab nên bộ đếm của hệ thống cũng nói không có phím nào xen vào, và GTV tưởng đó là phím tắt ⌘⇧. Nay lúc đang gõ tiếng Việt mà không có cách nào biết chắc, một cú ⌘⇧ có
  ⌘ đã được giữ một mình quá 0,4 giây, hay thả ra ở một ứng dụng khác với lúc nhấn, không được tính là phím tắt (phím tắt thật: hai phím cách nhau 2–48 ms). Với bàn phím thật thì cú
  bấm chậm như vậy vẫn đổi chế độ, chỉ được đổi lại nếu chưa gõ phím nào đã sang ứng dụng khác.

## 1.15.8 — 2026-12-25

**Tóm tắt.** Chế độ Tiếng Việt không còn tự nhảy sang English: chốt chặn của 1.15.7 có thể tự tắt mà không ai biết. Bộ gõ tự nhận từ đứng ngay trước con
trỏ, dù con trỏ tới đó bằng cách nào: gõ `lớn`, dấu cách, ←, `2` ra `lờn`, ở ô thường, ô web lẫn terminal. `cụ` trong VS Code không còn nằm
`cu5`. Máy lag, CPU cao, trang web chậm vẫn ra dấu. Từ đầu tiên ở fx.sh không còn khựng. ⌫ rồi đổi dấu đúng cả trong terminal. Tern gõ được dấu.

### Mới
- **Sửa dấu cho từ đứng trước con trỏ, ở đâu cũng vậy.** Trước đây GTV chỉ sửa được từ vừa gõ liền tay: lùi con trỏ về một từ rồi gõ phím dấu là ra con số.
  Nay nó tự đọc từ đứng ngay trước con trỏ khi con trỏ được dời bằng mũi tên, ⌥← ⌘←, Home / End, chuột, hay khi quay lại từ ứng dụng khác.
  Trong terminal không đọc được chữ trên màn hình thì GTV nhớ dòng lệnh đang gõ và đi theo từng lần ← → ⌫ của nó. Chữ gõ thêm mà không hợp với từ cũ thì là
  từ mới (`chào` + `ba5n` ra `chàobạn`), từ không phải tiếng Việt thì để nguyên.
- **Tern gõ được dấu**, không gạch chân, ở terminal, ở khung soạn tệp và trong vim. Trước đây chỉ phím dấu đầu tiên ăn, các phím sau hiện nguyên con số. Tern không
  nhận kiểu "ký tự xoá kèm chữ" như các terminal khác (nó coi là dán mã lạ và bật hộp hỏi), chỉ cho thay đúng đoạn vừa được chèn. GTV có cách gõ riêng cho nó, vẫn
  là InputMethodKit thuần; lệnh vim gõ ở chế độ V không bị đụng tới. Còn một giới hạn của chính Tern: trong terminal, ngay sau ⌫ thì chữ gõ từ trước không sửa
  được nữa — xoá tới nguyên âm rồi gõ lại thì đúng.

### Sửa lỗi
- **Chế độ tự nhảy từ Tiếng Việt sang English, dù 1.15.7 đã có chốt chặn.** Nhật ký trên máy người dùng: ba lần trong một phút rưỡi, lần nào cũng là một cú ⌘⇧
  chừng 0,15 giây ở Zen rồi ⌘Tab chưa tới 0,7 giây sau — chép địa chỉ trang bằng ⌘⇧C rồi sang terminal dán. Có hai chỗ hở, đều do 1.15.7:
  - *Chốt chặn tự tắt vĩnh viễn.* Nó coi việc bấm lại phím tắt rồi gõ liền 15 phím ở tiếng Anh là "muốn tiếng Anh thật" và thôi canh từ đó. Gõ lệnh trong terminal
    sau một cú bấm hụt nữa cũng y như vậy. Nay nó không bao giờ tự tắt; máy nào đã bị tắt thì được bật lại.
  - *Phím C bị tính nhầm.* Khi điều khiển máy từ xa, GTV đếm số phím để biết có phím nào xen vào giữa ⌘⇧ không, và cho qua một phím nếu ⌘ được nhấn lại ngay sau
    đó. ⌘⇧C rồi ⌘Tab liền tay thì phím được cho qua lại chính là C. Nay chỉ phím Tab đọc thấy được mới được cho qua; còn một phím không rõ
    của lần nào thì giữ tiếng Việt. Bộ nhớ tạm vừa đổi trong lúc giữ ⌘⇧ cũng cho biết đó là một lệnh chép (GTV chỉ xem số lần đổi, không đọc
    nội dung).
- **`cụ` trong VS Code hiện `cu5` tới khi gõ thêm một phím.** Vài ô của VS Code (khung chat, bảng của tiện ích) không cho biết con trỏ ở đâu trên màn hình, giống ô
  nhập ẩn của terminal, nên phím dấu đầu tiên bị giữ nguyên văn và chỉ được xem lại ở phím sau. Nay các chữ vừa gõ nằm đúng thứ tự trong ô đã đủ để biết
  đó là ô thường, và từ đang nằm nguyên văn được xem lại ngay chứ không chờ phím kế tiếp.
- **Máy lag, CPU cao thì mất dấu.** Trang trả lời chậm bao nhiêu thì GTV chờ bấy nhiêu, không tính cả lúc chính nó làm trang phải chờ. Từ nào vẫn phải nằm nguyên văn
  thì được sửa lại ngay khi tay nghỉ và trang đã báo đủ, kể cả khi trang vừa tự xoá ô giữa chừng. Trong terminal, một lần khựng ngắn không còn làm
  bỏ từ đang gõ, và dừng tay tới một phút vẫn sửa tiếp được. Trang đứng hình cả giây ngay lúc gõ từ đầu, hay máy chủ in chữ về trễ (ssh xa): dòng lệnh vẫn được chữa
  lại đúng. fx.sh ở Firefox, Zen, LibreWolf trên máy quá tải: từ gõ sau → hay ⏎ cũng ra dấu, dù trang vẽ chậm tới mức chưa cho biết ô ấy là terminal.
- **Safari, Dorion và mọi ô gõ thẳng: máy khựng một nhịp là mất dấu cả đoạn.** Lỗi có ở mọi bản trước. Máy khựng 0,2 giây rồi các phím tới dồn một cục, GTV thấy con trỏ chưa
  nhích nên để từ đó nguyên phím, và chừng nào còn gõ liền tay thì các từ sau cũng nguyên phím theo (mô phỏng: khựng 0,2–0,8 giây từng lúc thì một phần ba tới một nửa số từ mất dấu).
  Nay GTV nhớ các phím ấy và sửa lại cả đoạn ngay khi ô cho thấy đủ mọi chữ đã gõ, thường là vài chục mili giây sau, kể cả khi có ⌫ sửa lỗi gõ nhầm xen giữa. Chỉ sửa khi chữ trước
  con trỏ đúng từng ký tự là các phím đã gõ. Bấm ⏎ ngay sau một từ như thế thì tin nhắn chờ từ ấy được sửa xong (nhiều nhất 0,08 giây) rồi mới gửi.
- **Phím tới dồn một cục ở terminal của VS Code, code-server…** (ứng dụng vừa đứng hình) làm chữ nằm nguyên phím hay lộn thứ tự: `đẳng` ra `dẳng`, `tường` ra `tuờng`. xterm.js đọc chữ bộ gõ đưa muộn
  hơn phím thường, có khi tới tận khung hình sau, nên chữ của phím kế tiếp vượt lên trước. Nay giữa một cục như vậy mọi phím đi thẳng cho đúng thứ tự, hết cục thì GTV sửa cả đoạn trong một lần, kể cả khi có
  ⌫ xen giữa. Gõ bình thường thì chữ vẫn ra dấu ngay ở phím dấu. Terminal đọc đúng thứ tự (fx.sh) không cần tới cách này.
- **Lần sửa dấu đầu tiên sau khi mở trình duyệt mất hẳn, ở terminal xterm.js trong trang web** (code-server, ttyd…): `chào` ra `chao`, chừng một phần sáu số lần mở, ở mọi bản
  trước. Đường gửi chữ của trình duyệt lúc ấy còn nguội, chữ tới trang chậm hơn thường vài mili giây, đúng lúc xterm.js đã đọc xong. Nay GTV làm nóng đường ấy ngay trong phím đó.
- **Từ đầu tiên chỉ có một chữ hoa cộng phím dấu, trong terminal của VS Code**: `À`, `Ạ`, `Đ` rồi ⏎ từng được gửi đi nguyên phím (`A2`, `A5`, `D9`), `Ở` nằm nguyên `O73`. Nay ra đúng,
  kể cả khi gõ nhầm rồi ⌫. (Bấm phím dấu xong mà dừng tay thì con số còn đó tới phím kế tiếp, ở terminal lẫn ô chat của tiện ích: hai loại ô ấy lúc đó trông y hệt nhau.)
- **Telex: từ mở đầu bằng `w` trong terminal của trang web và của VS Code.** `whoami` từng mất chữ `w`; `wget` gõ nhầm rồi ⌫ từng ra `wwggưwgget`.
- **`đẳng` ra `d9ẳng`, `ba ba` ra `bâ b`** khi gõ ngay sau ←, → hay ⌫ lúc máy khựng: ô báo con trỏ lùi lại, GTV tưởng người dùng vừa dời con trỏ và đọc lại từ ở chỗ đó.
- **Từ đầu tiên chỉ có một chữ cái cộng phím dấu** (`ừ`, `ở`, `ạ`) sau khi click vào terminal trong trang web: gõ nhanh hay chậm đều đúng. 1.15.7 ra `aạ5` ở nhịp gõ thường.
- **Gõ tiếp ngay sau ⏎ trong terminal của trang web** (fx.sh, code-server…), cả ở Firefox, Zen, LibreWolf lẫn Helium, Chrome, Brave: từ đầu của dòng mới không còn nằm nguyên phím.
- **Quay lại sửa một từ đã gõ xong.** `bàn`, ⌫, `c1` ra `bác` dù vừa nghỉ tay, vừa gõ dấu cách, vừa click hay vừa dùng mũi tên. Ở mọi ô nhiều dòng (và ô chat của
  Discord), từ đầu tiên của dòng cũng vậy: `lớn`, ⌫, ⌫, `2` trước đây ra `lớ2` ở mọi dòng trừ dòng đầu.
- **Gõ nhầm một chữ giữa `ươ` rồi ⌫ gõ tiếp** (`truwot`, ⌫, `wsc`; `ngu7oi72`), hay gõ mỗi nguyên âm một phím móc mà phím thứ hai tới muộn, từng làm cả từ hiện ra phím thô. Lỗi
  này có ở mọi ứng dụng.
- **Khung chat của VS Code đang có sẵn chữ**: click vào cuối một từ giữa câu rồi bấm phím dấu, hay ⌫ rồi bấm phím dấu, đều đổi dấu từ ấy.
- **Từ viết hoa gõ ngay sau ⏎, ⎋ hay một phím tắt trong terminal của trang web**: `Đây`, `Ở`, `Ừ` từng ra `DĐ9ây`, `OƠ7Ở3`.
- **Ô chat vừa gửi tin xong, chữ đầu của tin sau bị mất dấu, mất hẳn hoặc lặp lại chữ cũ** (`cụ`, gửi, `cu5` ra `cu5cu5`; có ở mọi bản trước). Trang tự xoá trắng ô
  mà trình duyệt nhân Chromium không báo cho bộ gõ, nên GTV sửa theo chỗ của tin cũ. Nay nó nhận ra nhờ con trỏ trên màn hình đã về đầu ô, kể cả khi từ còn đang
  gõ dở; chưa chắc thì để chữ hiện nguyên rồi sửa sau, không bao giờ nuốt phím.
- **Từ đầu tiên ở fx.sh khựng rồi mới ra chữ** (1.15.7). Phím dấu đầu tiên phải chờ trang chứng tỏ nó là terminal. Nay không phải chờ nữa: ở Helium, Chrome, Brave GTV hỏi
  được ngay trong phím ấy, ở Firefox, Zen, LibreWolf thì lần sửa đầu được gửi theo cách đúng cho cả hai khả năng.
- **⌫ rồi đổi dấu trong terminal.** `chào`, dấu cách, ⌫, `1` ra `cháo`; ⌫ lùi qua cả từ sau về từ trước rồi đổi dấu cũng đúng. iTerm2 và Terminal của Apple tự xử lý
  ⌫ / mũi tên; máy nghẽn làm GTV đếm thiếu lần nhấn thì nó theo con trỏ thật trên màn hình.
- **Terminal vẽ trong trang web.** Gõ nhầm chữ đầu, ⌫, rồi gõ lại một từ ngắn (`a1`, `d9`) từng ra `aá1`, `dđ9`. Click vào terminal đã có sẵn dòng lệnh (code-server,
  ttyd… ở Helium, Chrome, Brave) rồi gõ ngay thì từ đầu từng nằm nguyên số. Nay cả hai đều ra dấu ngay.
- Giữ phím ← hay ⌫ để lùi về một từ cũ trong iTerm2 và Terminal của Apple rồi đổi dấu: GTV theo con trỏ thật nên biết đã lùi bao nhiêu, kể cả khi máy chậm làm lỡ một lần nhấn.
- Terminal của Orca: lùi bằng ← hay ⌫ về từ trước rồi đổi dấu.
- **Firefox, Zen, LibreWolf lúc máy bận: `đại` ra `đa5i`, `đẳng` ra `đa38ng`.** Lỗi có ở mọi bản trước. Trình duyệt báo chữ trước, vị trí con trỏ sau; GTV thấy con trỏ còn đứng
  giữa chữ vừa gõ thì tưởng người dùng click lùi vào đó và bỏ từ. Các trình duyệt này đưa mọi cú click cho bộ gõ, nên không có click nào thì đó chỉ là con trỏ báo trễ.
- Ô thường của Firefox, Zen, LibreWolf trên trang cực chậm: ký tự xoá của một lần sửa đi nhầm chỗ luôn được dọn, dù trang mấy giây sau mới xử lý tới.
- Cũng ở đó, trang đứng hình ngay lúc mở: gõ mà không thấy gì, ⌫ hết, gõ lại thì ô từng giữ cả ký tự xoá. GTV từng coi "ô rỗng lại" là bằng chứng của terminal; nay chỉ tin khi thứ tự
  các phím không cho phép cách hiểu nào khác.
- Xoá dấu cách rồi gõ dính một từ khác: `chào`, ⌫, `ba5n` ra `chàobạn` ở mọi ô (ô thường trước đây ra `chaòba5n`).
- Discord trong Firefox, Zen, LibreWolf: từ đầu của tin nhắn đúng cả khi trang chậm vài phím; gõ dồn phím dấu rồi ⌫ không còn ra thừa chữ.

### Giới hạn đã biết
- fx.sh ở Firefox, Zen, LibreWolf khi CPU kịch trần: các dòng sau ⏎ có thể nằm nguyên phím tới khi máy rảnh lại. Terminal xterm.js trong trang ở các trình duyệt này mà
  trang đứng hình gần một giây đúng lúc gõ từ đầu: dòng ấy có thể sai (trong mô phỏng: 1 trên 86 lần, bản trước 2 trên 3 lần).
- Tern: trong terminal, ngay sau ⌫ thì không sửa được dấu của chữ gõ từ trước.
- Terminal vẽ trong trang web ở Safari: chữ tới terminal theo từng từ. Google Docs và các trình soạn tự vẽ chữ: chưa gõ thẳng được.
- Telex, ô mã tự nhảy ô sau mỗi ký tự ở Helium, Chrome, Brave: hai chữ giống nhau liền nhau (`aa`, `dd`) mất một chữ — có từ trước 1.15.4.

## 1.15.7 — 2026-12-23

**Tóm tắt.** Gõ được dấu, không gạch chân, ở terminal của VS Code / Cursor và mọi terminal trong trang web, trên mọi trình duyệt nhân
Chromium và Gecko; chế độ không còn tự nhảy sang English khi chuyển ứng dụng; hết cảnh `d9ẳng` ở Dorion; gõ được trong trò chơi SDL, IDLE,
AB Download Manager, DBeaver, 010 Editor; mật khẩu gõ ở màn hình khoá không bị đổi; RustCord khựng lúc bấm ⌫ không còn mất chữ; và một lỗi
có thể làm GTV sập giữa chừng đã được sửa tận gốc. Phần còn lại là chi tiết.

### Mới
- **Terminal của VS Code và các ứng dụng cùng họ (Cursor, Windsurf, VSCodium…), và terminal trong trang web (code-server, ttyd, JupyterLab, trang quản trị máy
  chủ) gõ được dấu, không gạch chân.** Trước đây `teen` ra `teêen`, `đẳng cấp` ra `dđaảẳng caâ1ấ`, phải bật *Soạn từng từ* bằng tay. Các
  terminal này đều là xterm.js: một ô nhập ẩn chuyển thẳng từng phím xuống shell. Bản 1.14.2 từng nhận ra nó bằng một dấu hiệu phỏng đoán,
  ô chat của ZCode cũng có đúng dấu hiệu ấy nên nhận ký tự rác, và 1.14.4 phải bỏ. Lần này dựa vào bằng chứng: ô ấy chỉ giữ lại dấu cách,
  chữ hoa và chuỗi bộ gõ đưa, còn chữ thường gõ vào thì không bao giờ có trong đó — ô nào giữ chữ thì phải có. Chưa thấy đúng như vậy
  thì không ký tự xoá nào được gửi đi. Áp dụng cho mọi ứng dụng Electron có kèm xterm.js và mọi trình duyệt nhân Chromium, Gecko.

### Sửa lỗi
- **GTV có thể sập giữa chừng, và hai chữ có thể đổi chỗ (`xin` ra `ixn`) khi gõ nhanh ở ô web** (tự tìm ra trên máy lab; có từ 1.15.6). Lúc GTV
  hỏi trình duyệt một câu, macOS có thể đưa cho nó phím kế tiếp và bắt xử lý xong ngay giữa câu hỏi đang chờ. Hẹn giờ đang hỏi dở mà không
  biết chuyện đó thì làm tiếp trên trạng thái cũ: chữ đang chờ chốt đứng sau chữ của phím mới, một lần sửa đi hai lượt — và nếu lúc ấy nó
  đang giữ chính biến mà phím cần, cả tiến trình bị dừng: mọi phím đi thẳng, không dấu, tới khi đổi sang ứng dụng khác. Nay mọi hẹn giờ
  xem lại sau từng câu hỏi có phím nào chen vào không, có thì thôi; không biến nào bị giữ trong lúc chờ. IME Lab đếm số lần GTV khởi động
  lại và trượt nếu có dù chỉ một lần.

- **Trang web chậm hơn nhịp gõ: chữ bị đảo, mất dấu, và — ở 1.15.5, 1.15.6 — ô thường nhận ký tự rác** (tự tìm ra). Trang mất 220 ms cho
  mỗi phím thì `Việt Nam đại học` ra `Vẹtet Nạmạiai hoc`. Hai nguyên nhân: GTV hỏi trang "đã xử lý hết chưa" và tin câu trả lời, trong khi
  trang trả lời ngay sau phím nó đang xử lý, còn cả chục phím xếp hàng phía sau; và bộ gõ chỉ chờ trang tụt lại vài phím. Nay câu trả lời
  chỉ được tin khi chắc trang không còn phím nào chờ (chưa chắc thì hỏi thêm vài câu ngay sau đó), GTV theo được trang tụt lại 40 phím, và
  còn xem lại tới 10 giây sau phím cuối. Mô hình thử, 750 lượt trang quá tải: 1.15.4 sai 436, bản này sai 4.

- **Chế độ tự nhảy từ Tiếng Việt sang English lúc chuyển ứng dụng** (phải cài thêm LockIME mới giữ được). Sổ của LockIME và
  nhật ký GTV trên máy người dùng cho thấy macOS không tự đổi lần nào: lần nào cũng bắt đầu bằng chính phím tắt ⌘⇧ của GTV,
  chưa tới một giây trước khi sang ứng dụng khác. Ba nguyên nhân, đều đã sửa:
  - *⌘⇧ + một phím bị tưởng là ⌘⇧ trơn* khi điều khiển máy từ xa (Chrome Remote Desktop, UU Remote…) trên macOS 27 — vd. ⌘⇧C
    chép địa chỉ trang ở Zen rồi sang ứng dụng khác dán. Bộ gõ không thấy phím C (trình duyệt bắt nó trước), nên GTV hỏi đồng
    hồ sự kiện bàn phím của macOS xem có phím nào xen vào không. Phím gửi từ xa không đi qua bàn phím thật nên đồng hồ đó
    không ghi chúng (đo trên máy người dùng: chỉ nhích khoảng 5 giây một lần) — "không có gì xen vào" lúc nào cũng đúng. Nay
    GTV kiểm xem đồng hồ có ghi lần nhấn này không; không thì đối chiếu số phím hệ thống đếm được với số phím bộ gõ nhận. Phím
    tắt vẫn có tác dụng ngay từ phím gõ kế tiếp; biểu tượng và âm báo lúc đó có thể tới chậm nhất nửa giây. Gõ trên bàn phím
    thật thì như trước: tức thì.
  - *⌘Tab bấm hụt thành ⌘⇧* (⇧ nằm ngay dưới Tab), rồi bấm lại ⌘Tab: đổi sang tiếng Anh mà chưa gõ phím nào đã chuyển ứng dụng
    bằng chính phím ⌘ thì coi là bấm hụt, giữ tiếng Việt. Người thật sự muốn tiếng Anh bấm lại phím tắt rồi gõ: GTV nhớ và
    thôi dùng quy tắc này. Bấm ⌘Tab, chạm ⇧ rồi mới nhả ⌘ cũng không còn bị tính là phím tắt.
  - *GTV giành chế độ với công cụ giữ bộ gõ* (LockIME, Input Source Pro…): hai bên chọn qua chọn lại ba lần mỗi giây tới khi
    công cụ kia bỏ cuộc, máy kẹt ở English dù đã khoá Tiếng Việt. Nay lần thứ ba thì GTV nhường.

- **Mật khẩu ở màn hình khoá và hộp thoại xin quyền của macOS 27 đi qua bộ gõ.** Các bản macOS trước chuyển sang ABC ở đó,
  macOS 27 thì không. GTV giữ phím chữ lại rồi chèn sau trong khi phím số đi thẳng — gõ nhanh là đảo thứ tự ký tự; kiểu Telex còn
  đổi `w` thành `ư`: nhập đúng mật khẩu mà macOS báo sai. Nay ở màn hình khoá, hộp thoại quản trị và hộp thoại Touch ID mọi phím
  đi thẳng, và nhật ký chẩn đoán không ghi gì về phím gõ ở đó (trước ghi loại phím: chữ / số).

- **Terminal vẽ trong trang web (fx.sh) gõ được dấu ở MỌI trình duyệt**, không còn chỉ Helium và Zen. LibreWolf ra
  `d99a38ng cap11 tuye665t d99oi16` vì 1.15.6 chỉ bật phần này cho đúng hai ứng dụng. Nay ứng dụng nào khai nhận liên kết
  `http` / `https` trong `Info.plist` (tức là một trình duyệt) đều được: nhân Chromium (Chrome, Brave, Edge, Arc, Vivaldi,
  Helium…) dùng bằng chứng của Helium, nhân Gecko (Firefox, LibreWolf, Zen, Floorp, Waterfox…) dùng cách dò mới bên dưới.
  GTV vẫn chỉ gõ kiểu terminal khi có bằng chứng ô NUỐT phím.

- **Helium: từ đầu tiên sau khi bấm vào terminal ra `dđ9a3ảẳ8ng`** (máy người dùng, 1.15.6). Việc "xem lại rồi sửa từ"
  của 1.15.6 chỉ chạy khi trang trả lời rào đồng bộ trong 10 ms; Helium trên máy thật trả lời sau 17–21 ms nên rác ở lại.
  Nay có thêm một dấu hiệu đọc được ngay ở phím dấu đầu tiên: con trỏ TRÊN MÀN HÌNH của ô không dời sau ký tự vừa gõ dù
  trang đã xử lý xong phím đó từ lâu (ô thường thì con trỏ đi theo chữ — IME Lab 49489984585: ô thường 37 → 47 → 58…, ô của
  terminal đứng yên). Gặp vậy thì phím dấu đi nguyên văn (không gửi chữ thay kiểu ô web), và ngay sau câu trả lời của rào
  kế tiếp — bất kể nó tới sau bao lâu — cả từ được sửa lại trong một lần chèn. Trên màn hình thấy `d9` chừng 15–29 ms. Đúng cả
  khi chạm trackpad để bấm rồi gõ ngay: macOS 27 công bố cú chạm mỗi nửa giây một lần, bộ gõ biết muộn, tới phím thứ hai của từ.

- **Dorion: bấm vào server, chọn kênh rồi gõ `đẳng` ra `d9ẳng`.** Khác nguyên nhân với lỗi Slate đã sửa ở 1.15.2: khi
  trang TỰ focus ô soạn tin (đổi kênh), WebKit chưa gắn bộ gõ vào ô — nó chỉ gắn ở phím kế tiếp. Ký tự đầu người dùng gõ
  đi thẳng vào trang, bộ gõ không hề thấy; nó thấy `9` là phím đầu tiên. Nay phím đầu tiên bộ gõ nhận ở một ô WebKit vừa
  được gắn trong 0,1 giây (và không phải gắn vì một cú bấm chuột) gõ tiếp vào 1–3 chữ cái đứng một mình ngay trước con
  trỏ. Dựng lại được trên IME Lab bằng Safari: bản đối chứng ra đúng `d9ẳng cấp` / `ddẳng cấp` / `to6i đi`, bản này ra
  `đẳng cấp` / `tôi đi`. Ô có sẵn chữ dài, hay phím đầu là dấu cách, không bị đụng tới.

- **Firefox / Zen / LibreWolf: đang gõ mà bấm lại vào ô, hay dùng phím mũi tên, rồi gõ tiếp ngay: từ đầu tiên hiện thô (`d9i`) tới hết từ mới
  được sửa, ⏎ liền sau nó thì gửi đi chữ thô** (tự tìm ra, có từ lâu). Trong vòng một giây sau phím cuối, bộ gõ không dám chắc trang đã xử lý
  xong cú click chưa nên giữ chữ thô lại chờ. Thật ra trang đã báo hết mọi phím gõ trước đó: chữ cái đầu tiên hiện đúng chỗ là đủ biết. Nay
  phím dấu sửa ngay như mọi từ khác. Mô hình thử, 8.000 câu có click và mũi tên: đúng 6.889 → 8.000.

- **Firefox / Zen / LibreWolf: từ đầu tiên của tin nhắn ở trình soạn kiểu Slate (Discord trên web) ra `dđẳng`.** Ô Slate
  rỗng của Gecko báo con trỏ đứng SAU một ký tự giữ chỗ không bề rộng; chữ cái đầu thay chỗ ký tự đó nên vị trí bộ gõ nhớ
  lệch một ký tự. Nay GTV nhận ra ký tự giữ chỗ ngay trước con trỏ ở đầu mỗi từ và chờ trang báo chữ cái đầu rồi mới sửa.

- **Firefox / Zen / LibreWolf: bỏ hẳn "dấu mốc" vô hình của 1.15.6 — nó có thể nằm lại trong ô thành chữ thật.** 1.15.6
  (chỉ ở Zen) nhận ra terminal vẽ trong trang bằng cách soạn một ký tự không bề rộng (U+200B) 20 ms rồi huỷ. Lượt lab của
  chính bản này bắt được hai chỗ hỏng ở ô thường: ô có gợi ý tự điền, `a1 ` ra `á xyz` (IME Lab 49998100221); và — nặng hơn
  — ô nhập mã từng ký tự tự nhảy sang ô kế tiếp nhận `h|e|<U+200B>|l|l|o` (IME Lab 50069135202): ký tự vô hình ở lại trong
  một ô. Cơ chế, đối chiếu với mã nguồn Firefox: trang tự kết thúc lần soạn (chuyển focus hay viết lại `value` trong trình
  xử lý `input`) đúng lúc trình duyệt đã nhận lệnh huỷ của bộ gõ mà trang chưa xử lý tới, thì tiến trình trang chốt luôn
  chuỗi nó đang có (`TextComposition::RequestToCommit` khi `ContentCacheInParent::RequestIMEToCommitComposition` trả lời
  "đã chốt rồi"). Không có cách nào từ phía bộ gõ để đóng kẽ hở đó, nên cách dò được thiết kế lại:
  - *Không bao giờ đưa vào trang một ký tự người dùng không gõ.* Bằng chứng nay lấy bằng CHÍNH chữ cái vừa gõ: bộ gõ soạn
    đúng chữ cái đó (thay vì trả phím cho trình duyệt), 20 ms sau chốt lại đúng nó. Terminal vẽ trong trang nhận chữ lúc
    chốt rồi tự xoá trắng ô nhập ẩn của nó; ô thường giữ chữ. Dù bộ gõ chốt, trình duyệt tự chốt hay trang tự kết thúc lần
    soạn thì ô cũng nhận đúng chữ ấy, một lần (đo trên Firefox / Zen / LibreWolf thật ở trang kiểu wterm, fx.sh thật, ô
    thường và ô nhập mã tự nhảy ô: IME Lab 50101320351).
  - *Thấy bằng chứng theo hai cách, không phải "đọc cho kịp".* Cách thứ nhất: đọc được chữ của mình đứng một mình trong ô
    rồi ô rỗng lại. Riêng cách này hụt cứ ba lần một lần trên Firefox / Zen / LibreWolf thật (IME Lab 50205313078: 161 /
    492 lần dò — cả dòng ra `d9a38ng ca61p`): trang chỉ báo về trình duyệt theo nhịp vẽ màn hình (16,7 ms một lần), nên
    lần báo "đã xoá trắng ô" có khi tới trước cả lần đọc đầu tiên của bộ gõ. Cách thứ hai lấp chỗ đó: ngay lúc bộ gõ chốt,
    Gecko tự đặt con trỏ ra SAU chữ vừa chốt và trả lời bằng số đó cho tới khi trang báo vùng chọn đổi (có trong mọi bản từ
    Firefox 52 tới nay — đã đọc mã của 52, 60, 78, 91, 102, ESR 115 / 128 / 140 và bản hiện tại). Sau lần chốt mà ô rỗng
    và con trỏ ở đầu ô thì chỉ có thể do trang báo: con trỏ của trang đã rời đầu ô (nó nhận chữ) rồi quay về (nó bỏ chữ
    đi). Dấu vết này ở lại, đọc lúc nào cũng thấy. Ô thường mà trang chưa báo gì thì con trỏ vẫn đứng sau đầu ô — đúng
    như đo được ở ô thường thật (khoảng 600 lần dò: không lần nào "ô rỗng, con trỏ ở đầu ô" sau khi chốt). Không dùng
    cách này trong nửa giây sau một phím có thể làm rỗng ô thường (⌫, ⏎, phím tắt, click).
  - *Ô thường đang chạy bình thường không bị đụng tới.* Chỉ chữ cái mới được soạn hộ — chữ số, dấu câu thì không bao giờ
    (ô nhập mã xác nhận gõ y như khi không có phần này); và chỉ khi ô rỗng mà: vừa có bằng chứng nó là terminal (sau ⏎,
    sau một lúc nghỉ, sau click); hoặc con trỏ nằm ở chỗ một terminal đã biết; hoặc một chữ gõ trước đó đã 40 ms mà trang
    vẫn chưa báo gì về. Ô đã cho thấy chữ thì thôi hẳn. "Chỗ đã biết" (nhớ ba ngày, theo từng trình duyệt): chỗ con trỏ lúc
    có bằng chứng, chỗ con trỏ đang đứng lúc rời terminal (sang ứng dụng khác rồi quay lại là gõ đúng ngay), và mọi hàng
    cùng cột với các chỗ đó (dấu nhắc lệnh xuống hàng sau mỗi lệnh). Một ô thường nằm trùng chỗ chỉ bị soạn hộ một chữ cái
    đúng một lần: nó cho thấy chữ là chỗ đó bị gạch.
  - *Giữ độ mượt ở fx.sh.* Mỗi lần focus sang ô khác Gecko luôn rời rồi gắn lại bộ gõ
    (`IMEInputHandler::NotifyIMEOfFocusChangeInGecko`), nên click, rê chuột, mũi tên, ⇥ mà bộ gõ không bị gắn lại nghĩa
    là vẫn ô cũ: bằng chứng chỉ bị hạ xuống "nhiều phần vẫn là terminal" và chữ cái kế tiếp lấy lại ngay, trước phím dấu.
  - *Lần sửa chờ bộ đệm yên.* Chữ cái còn đang soạn, hay vừa được chốt ngay trong phím đang xử lý, thì lần thay chữ theo
    vị trí được GIỮ lại (xem lại sau 6 / 14 / 30 / 70 ms) và gửi khi trang đã báo xong, kèm vùng bôi đen trang vừa báo;
    phím kế tiếp tới mà trang vẫn chưa báo thì lần sửa đi đúng như khi không theo dõi. Trong một nhịp vẽ giữa lúc terminal
    nhận chữ cái và lúc nó xoá trắng ô nhập, bộ đệm cho thấy đúng chữ cái ấy một mình: bộ gõ coi đó là "trang đang chậm",
    không đọc lại từ trên nó (bản thử đầu ra `to6ôô`).
  - *Phím dấu tới trước kết luận không còn để lại rác.* Lần sửa đầu của từ vẫn đi đường ô web như ở ô thường; nếu ô hoá
    ra là terminal thì GTV biết đúng dòng lệnh đang có gì và sửa lại mọi từ đã gõ ở phím kế tiếp sau khi có kết luận —
    1.15.6 để nguyên rác của từ đó. "Biết đúng" là theo cách terminal trong trang nhận từng thứ, đo trên Firefox / Zen /
    LibreWolf thật ở lượt tắt theo dõi (IME Lab 50205357959) và mô hình thử dựng lại đúng từng hàng: ký tự đơn bộ gõ gửi
    đầu tiên trong một phím được in ngay ở keydown và phím đó bị chặn — lần thay có vùng còn tới thêm một lần nữa
    (`dđđaảảẳẳng`), ký tự của chính phím thì mất (`vie65t` ra `vie66t`); phím bộ gõ giữ lại vẫn được in (`cha22o`).
  - *Nhẹ hơn ở mỗi phím.* Phần theo dõi của 1.15.6 hỏi trình duyệt bốn câu ở MỌI phím gõ vào ô web của Zen (đo trên lab:
    phím đi thẳng 1,05 → 2,9 ms). Nay ô đang có chữ trước con trỏ chỉ tốn một câu.

- **Ô chat tự xoá khi ⏎ (mọi trình duyệt), trang chậm: từ đầu của tin kế tiếp có thể nằm nguyên văn (`d9a6u`) mãi.** Tự
  tìm ra bằng bài thử nhịp gõ ngẫu nhiên viết cho bản này, chưa ai báo. Khi vị trí của từ chưa chắc (trang báo chậm hơn
  nhịp gõ), GTV để từ đi nguyên văn rồi sửa lại lúc trang cho thấy nó nằm ở đâu — nhưng sau ⏎ nó đòi phải thấy ký tự
  xuống dòng đứng trước từ, mà ô đã bị trang xoá trắng thì từ nằm ở ĐẦU ô, không có gì đứng trước: bằng chứng không bao
  giờ tới. Nay đầu ô cũng được tính là đầu dòng. Trong mô hình thử (trang báo chậm 4–120 ms, mọi nhịp gõ), số trường hợp
  ra sai chữ ở ô thường từ khoảng 5 % xuống 0, có hay không có phần theo dõi terminal.

- **Terminal vẽ trong trang, kiểu Telex: từ mà phím ĐẦU đã phải sửa (`w` → `ư`: `ư`, `ưu`, `ừ`…) ra sai** (`xin w tuw` ra
  `xin w tư`, có từ 1.15.5). Ô đã có bằng chứng là terminal và bằng chứng còn hiệu lực ở đúng phím đó thì nay gõ kiểu terminal
  ngay từ phím đầu; chưa có bằng chứng (từ đầu tiên sau khi bấm vào) thì từ được sửa lại sau một hai phím.

- **Phím tới dồn cục (máy khựng một nhịp, điều khiển từ xa) ở terminal trong trang của trình duyệt nhân Chromium: mất dấu cách,
  thừa chữ** — `d9a38ng ca61p` ra `đẳngcấp`. Hai phím tới sát nhau thì trang chưa kịp trả lời gì giữa chúng, GTV đi đường ô web
  và tính là terminal đã nhận chữ thay; thật ra Chromium bỏ cả lần thay khi vùng thay nằm ngoài chữ của ô nhập ẩn (đo ở fx.sh
  thật và đọc mã Blink: `InputMethodController::ReplaceTextAndKeepSelection`) — lần sửa sau đó xoá dư một ký tự. Nay GTV giữ một
  cuốn sổ ghi đúng những gì dòng lệnh đã nhận, theo từng trường hợp Chromium phát phím, và sửa cả dòng trong một lần chèn khi có
  bằng chứng. Bài lab dựng lại cảnh này (ứng dụng bị treo 1,2 giây rồi nhận phím cùng lúc): bản trước đỗ 0 / 24.

- **Ô thường trong trình duyệt bị nhận nhầm là terminal thì giữ luôn ký tự xoá thành chữ rác** (tự tìm ra, có từ 1.15.5; ô có
  giới hạn độ dài đã đầy, ô chỉ nhận chữ số, ô tự xoá chữ). Bốn lớp chặn: ô đã từng cho thấy hai chữ gõ liền nhau nằm đúng thứ
  tự thì không bao giờ bị coi là terminal; đang gõ kiểu terminal mà trang báo chữ thường về thì thôi ngay ở phím đó; ô tự lọc
  chữ có dấu chỉ khiến phím đi nguyên văn, không bao giờ thành bằng chứng; và nếu vẫn lọt thì GTV tự dọn đúng những ký tự nó đã
  đưa vào. Mô hình thử: 108 lượt để lại ký tự rác nay còn 0.

- **Gõ thừa một chữ rồi ⌫ ngay: từ mất dấu ở terminal và ứng dụng winit** (`tie61nj⌫g` để lại `tie61ng`). Chữ thừa làm từ hết là
  tiếng Việt nên về phím thô; trước đây bộ gõ thôi theo dõi từ ở phím ⌫ đó. Nay từ có dấu lại như ở ô thường. (Riêng Terminal của Apple vẫn
  như cũ: nó tự xử lý ⌫, không đưa phím đó cho bộ gõ.)

- **RustCord, Serein (ứng dụng winit có quyền gửi phím): ứng dụng khựng đúng lúc bấm ⌫ thì mất chữ gõ sau đó** — `đẳng` còn `đng` (tự tìm ra
  trên máy lab chậm; có từ 1.15). Ở đây GTV sửa chữ bằng phím ⌫ nó tự gửi, và nhận lại phím của mình theo thứ tự; ⌫ của người gõ tới lúc đó
  bị nhận nhầm, rồi ⌫ thừa ra xoá một chữ gõ sau. Nay phím của GTV mang một dấu riêng nên không còn nhầm. Mô hình thử, 1.500 nhịp gõ có ⌫ lúc
  ứng dụng khựng liên tục: cách cũ sai 1.180, cách mới sai 0.

- **Ứng dụng tự vẽ ô chữ không gõ được dấu, hay cứ một từ có dấu lại một từ không:**
  - trò chơi và công cụ dùng SDL 2 / SDL 3 (ô chat trong game, Jump Desktop), Tk (IDLE, ứng dụng Python), Blender, ứng dụng
    Windows chạy bằng Wine / CrossOver, GTK 2: nhận ra ngay từ đầu và soạn từng từ — cách duy nhất các bộ công cụ này cho sửa chữ;
  - ứng dụng Compose Desktop (AB Download Manager…): `đẳng` ra `dđa38ng`, vì ô chữ của Compose bỏ qua vùng cần thay;
  - DBeaver, JabRef và các ứng dụng SWT / JavaFX: trợ thủ Java của GTV tưởng "không có ô chữ nào" nên mọi phím đi thẳng
    (ứng dụng đang mở phải mở lại một lần để nhận trợ thủ mới);
  - 010 Editor và ứng dụng Qt đặt thư viện rời: nhận ra được, `[[` `]]` `ww` đúng;
  - trang đăng nhập nhúng trong RustCord / Serein và ô chuẩn của macOS nằm trong ứng dụng Qt / GTK / winit: gõ như ô thường.

- **Ô mật khẩu trong ứng dụng và trong Safari** (macOS 27 không còn chuyển sang ABC): Telex `password` thành `passưord`, VNI
  `Hoa123` thành `Hỏa` mà chỉ thấy các dấu chấm. Nay phím ở ô mật khẩu đi thẳng.

- **Bộ máy bỏ dấu:**
  - từ tiếng Anh được trả lại đúng: `uses`, `lists`, `tests`, `hosts`, `things`, `disc`, `basis`, `misc`, `Wi-Fi`, `wow`, `Qwen`, `www.google.com`
    (trước ra `ues`, `lits`, `tets`, `hots`, `thíng`…). Muốn bỏ dấu cố ý thì vẫn gõ lặp liền nhau: `ass` → `as`;
  - bấm nhầm phím dấu cạnh bên rồi bấm luôn phím đúng: `nhieu762` → `nhiều`, `chua67` → `chưa`;
  - xoá chữ cuối của từ mang huyền / hỏi / ngã rồi gõ tiếp: `hoi3⌫c5` → `học`;
  - Caps Lock kiểu Telex: `NG][IF` → `NGƯỜI` (trước `NGườI`);
  - terminal bật *Soạn từng từ*: `VNĐ`, `TGĐ`, `HĐND` gõ được.
  Đối chiếu với bản trước trên mọi âm tiết ở mọi thứ tự phím (hơn 119 nghìn chuỗi mỗi kiểu gõ): không từ tiếng Việt nào đang đúng thành sai.

- **Các lỗi nhỏ của phiên gõ** (rà lại toàn bộ, chưa ai báo): ⌘Z / ⌘A bằng chuột rồi gõ tiếp làm cả câu đi nguyên văn; tin nhắn sau một
  tin rất dài không ra dấu; phím đang giữ chờ ô trả lời bị mất khi ứng dụng gắn lại bộ gõ; bảng mã TCVN3 đặt dấu sai chỗ khi gõ tiếp vào
  từ cũ; lần đầu mở một ứng dụng rất lớn, GTV chiếm tạm vài trăm MB bộ nhớ để nhận ra bộ công cụ của nó (nay khoảng 20 MB).

- **Cài đặt và cập nhật** (rà lại toàn bộ mã nguồn, chưa ai báo):
  - Bản mới tìm thấy lúc bộ gõ vừa khởi động không bao giờ được hiện (máy bật mỗi ngày thì lần kiểm tra nào cũng rơi vào lúc đó),
    và từ đó tới khi tắt máy không còn lần kiểm tra nào nữa.
  - Gỡ "English (GTV)" khỏi danh sách nguồn đầu vào thì lần đăng nhập sau GTV không tự thêm lại nữa.
  - "Thoát GTV" lúc đang ở bộ gõ khác (tiếng Nhật…) không còn chuyển nó sang ABC.
  - Mở GTV thẳng từ file .dmg rồi mới kéo vào Applications: tự cập nhật chạy được ngay, không phải đợi khởi động lại.
  - GTV.app cũ còn trong Applications không hỏi "có cài bản cũ không" ở mỗi lần đăng nhập.
  - Dấu tích "Chọn GTV khi đăng nhập" đúng cả khi mục đó bị gỡ trong Cài đặt hệ thống.
  - Cập nhật đúng lúc máy đang khoá: mở khoá xong vẫn về GTV. Gõ mật khẩu lâu hơn 3 giây rồi khoá máy cũng vậy.
  - Bản phát hành không còn quyền `get-task-allow` (cho tiến trình khác gắn trình gỡ lỗi vào bộ gõ).
  - `uninstall.sh` xoá nốt nhật ký và bộ đệm web; các script cài đặt chép xong bản mới rồi mới bỏ bản cũ.

### Giới hạn đã biết
- Google Docs, Slides và các trình soạn tự vẽ chữ khác trong trang: chưa gõ được dấu, như mọi bản trước. Trang nhận chữ qua một ô ẩn luôn
  rỗng nên bộ gõ không sửa được chữ đã vào tài liệu; cách duy nhất còn lại là soạn từng từ, có gạch chân.
- Terminal xterm.js vừa mở mà từ đầu tiên chỉ có hai phím (`a1`, `o6`): hiện `aá1` cho tới khi gõ sang từ sau.
- LibreWolf, terminal xterm.js, kiểu Telex: dòng bắt đầu bằng một từ gõ từ phím `w` (`ư`, `ừ`…) thì các phím `w` sau đó trên dòng ấy có thể
  mất — LibreWolf che mã phím nên ô nhập trông y như ô thường.
- Terminal xterm.js: VS Code bật chế độ hỗ trợ đọc màn hình (*Accessibility Support*) thì ô nhập giữ hết chữ, không nhận ra được. Phím ⎋ ngay
  trước một từ (vim) thì từ đó có thể đi nguyên văn.
- Terminal xterm.js thỉnh thoảng tự bỏ mất một lần sửa (`chao` thay vì `chào`): nó đọc ô nhập ẩn ngay sau khi nhận phím, mà chữ của bộ gõ có
  khi tới muộn hơn một nhịp — chỗ đua này nằm trong chính xterm.js, bộ gõ nào cũng gặp. Trên máy lab chậm: khoảng 3 trong 1.000 lần sửa.
- Terminal xterm.js ở nhân Chromium: ứng dụng khựng rồi nhận dồn một cụm phím có cả ⌫ thì từ đó có thể nằm nguyên văn.
- Safari và ứng dụng WKWebView: trang khựng hơn một giây rồi nhận dồn phím thì từ gõ trong lúc đó có thể nằm nguyên văn. Có từ trước, nay ít hơn.
- Trang tự xoá trắng ô bằng script (không phải do ⏎) rồi khựng ngay lúc người dùng gõ tiếp: từ đầu tiên có thể mất phím dấu — trình duyệt nhân
  Chromium không báo cho bộ gõ biết ô đã trống. Có từ trước.
- Firefox, Zen, LibreWolf, terminal trong trang: từ tiếng Anh bị bỏ dấu nhầm mà bấm ⏎ ngay (`user⏎` kiểu Telex) thì đi luôn với dấu — trình
  duyệt không cho sửa gì ở phím ⏎. Gõ một dấu cách trước ⏎ thì đúng.
- Terminal vẽ trong trang ở trình duyệt nhân Chromium: dòng ĐẦU TIÊN sau khi bấm vào terminal mà chỉ có một từ hai ba phím gõ dồn thật
  nhanh (dưới khoảng 45 ms một phím) rồi ⏎ luôn thì có thể đi với chữ thô — chưa đủ hai ký tự để biết ô là terminal.
- Safari: sau khi gõ ở một ô mật khẩu của trang, macOS chuyển sang bàn phím U.S. và chỉ trả GTV lại khi rời trang (bấm thanh địa chỉ
  hay ứng dụng khác) — macOS làm vậy với mọi bộ gõ cài trong thư mục người dùng.
- Ô chỉ nhận chữ số mà gõ chữ có dấu vào: chữ không vào được, và ở một ô rỗng có thể còn ký tự không nhìn thấy nếu không gõ tiếp gì.
- Gecko, lần ĐẦU gõ ở một terminal trong trang mà chỗ con trỏ chưa được nhớ (vừa cài bản này, vừa dời / đổi cỡ cửa sổ):
  từ mà phím thứ hai đã là phím dấu (`d9…`, `dd…`, `a1`) hiện rác kiểu `dđđ` trên dòng lệnh trong một hai nhịp phím rồi
  được sửa lại; từ đó về sau thì đúng ngay. Không có cách nào biết một ô là terminal trước khi gõ chữ cái đầu tiên vào nó
  mà không soạn hộ chữ cái đó — và soạn hộ ở MỌI ô rỗng là một nháy gạch chân 20 ms ở ô thường, nên GTV không làm.
- Gecko: phím tới trong lúc chữ cái còn đang được soạn hộ (trong vòng 20 ms) không mất — bộ gõ chốt chữ cái ngay trong
  phím đó, ⏎ / ⌫ / mũi tên vẫn tới trang — nhưng nếu nó là phím dấu thì không gõ kiểu terminal được ngay trong phím đó: nó
  đi đường ô web rồi được sửa lại ở phím sau. GTV không soạn hộ khi đang gõ lăn (phím tới cách phím trước dưới 45 ms) và
  không để chữ cái nằm quá 60 % nhịp gõ vừa rồi.
- Gecko: trang xử lý mỗi phím lâu hơn 40 ms thì không lấy được bằng chứng ở đó — gõ như khi không theo dõi.
- Ô không phải terminal mà cũng nhận chữ rồi tự xoá trắng ô nhập của nó (trình soạn tự vẽ có ô nhận chữ ẩn, không giữ
  chữ) được coi như terminal và nhận ký tự xoá; ở các ô đó đường ô web vốn cũng không gõ được dấu. Trình soạn Monaco
  (VS Code web, LeetCode…) không thuộc loại này: ô nhận chữ của nó giữ từ đứng trước con trỏ, và có bài lab riêng.
- Safari: terminal vẽ trong trang được soạn từng từ — chữ tới terminal khi hết từ.

### Kiểm thử
- Mô hình thử của Gecko (`GeckoPage`) nay làm đúng những gì đo được trên máy thật: trang báo về theo nhịp vẽ, con trỏ
  trình duyệt tự đặt lúc chốt, lần đọc của bộ gõ tới chậm, terminal in phím ở keydown. Bài `testModelMatchesTheRealControlArm`
  buộc mô hình ra đúng từng ký tự như Firefox / Zen / LibreWolf thật ở lượt tắt theo dõi. Hai bài nhịp gõ ngẫu nhiên: ở
  terminal, dòng lệnh phải đúng trọn sau khi có kết luận, mọi nhịp gõ 6–160 ms; ở ô thường, có phần theo dõi không bao giờ
  được ra chữ tệ hơn khi không có. Mỗi quy tắc mới có lượt đối chứng (bật lại cách cũ thì bài phải hỏng).
- `tools/lab/guard.py`: chốt chặn "lỗi cũ không tái lại" — mỗi lỗi đã báo có một nhóm hàng lab phải đỗ và phải có mặt
  (thiếu hàng cũng là trượt); chạy trên các lượt lab của đúng cây mã sắp phát hành trước mỗi lần phát hành. Có thêm mục
  "ký tự vô hình nằm lại trong ô", "chế độ tự nhảy sang English", "rời terminal rồi quay lại".
- Chế độ Việt / Anh: mô hình thử của macOS 27 lúc điều khiển từ xa (đồng hồ bàn phím đứng yên, bộ đếm công bố mỗi nửa giây) và bài lab dựng lại
  đúng thao tác của người dùng (⌘⇧+chữ, ⌘⇧ hụt rồi chuyển ứng dụng, một công cụ kiểu LockIME chạy song song); bản 1.15.6 trượt
  các bài đó. Khi bật `trace`, mọi lần đổi chế độ kèm lý do được ghi thêm vào `GTV-modes.log`, giữ được nhiều tuần.
- IME Lab: thêm Brave và LibreWolf; bài `{LATE}` (trang tự focus ô — cảnh của Dorion), `{COLD}` (bộ gõ vừa được gắn lại,
  chỗ chưa được nhớ), `{BACK}` (rời terminal rồi quay lại: từ đầu tiên phải đúng ngay, không được có rác rồi mới sửa),
  công tắc `GECKO_PROOF`, `ATTACH_RESUME`; trang kiểu wterm nay dời ô nhập ẩn theo con trỏ; trang trình
  soạn Monaco thật; trang ô nhập mã tự nhảy ô nay được CHẤM (trước chỉ ghi), thêm bản chậm của nó và trang ô tự viết hoa;
  bài nào trong trình duyệt có một phím bị soạn từng từ (gạch chân) thì trượt dù chữ cuối đúng; ở nhân Chromium, bài {COLD} và {BACK} nay
  gắn lại bộ gõ thật như ở Gecko;
  bài nào bị hộp thoại hệ thống của máy lab chen ngang, hay trượt lúc trình duyệt đứng hình rồi nhận phím dồn cục, thì
  được gõ lại (lần hỏng vẫn nằm trong kết quả).
- Rà độc lập trước khi phát hành: một người rà không tham gia viết dựng lại trình duyệt thành mô hình chạy đúng mã điều khiển thật của GTV trong
  thời gian giả lập, và tìm ra tám lỗi trong chính bản này — nặng nhất là ô thường nhận ký tự xoá ở vài dãy phím hiếm. Tất cả đã sửa, mỗi lỗi
  có bài thử.
- Đo trên mô hình đó, cây phát hành:
  - ô thường, gõ ngẫu nhiên (chữ, dấu, ⌫, mũi tên, click), 10 triệu lượt: nhân Chromium không lượt nào có ký tự xoá lọt vào ô; nhân Gecko 3 lượt,
    đều ở trang mất tới 200 ms cho mỗi phím, và GTV tự dọn ở chữ kế tiếp;
  - ô thường nhân Chromium, 3 triệu lượt: không lần nào bị soạn gạch chân;
  - 10.000 câu ở trang Chromium mất tới 200 ms cho mỗi phím: 1.15.6 đúng 9.461 câu, bản này 9.903;
  - mỗi phím hỏi trình duyệt ít câu hơn 1.15.6: 3,7 → 2,5 (nhân Chromium), 7,7 → 4,8 (nhân Gecko).
- 501 bài thử tự động, 188.135 phép kiểm.
- IME Lab trên cây phát hành: `tools/lab/guard.py` đỗ đủ 20/20 mục. Số bài đỗ trên số bài được chấm, không kể các giới hạn đã ghi ở trên:
  - terminal trong trang (fx.sh thật và trang kiểu wterm): Helium, Chrome, Brave 263/263; Zen, LibreWolf, Firefox 222/222;
  - terminal xterm.js: nhân Chromium 237/240 (3 bài xterm.js tự bỏ một lần sửa), nhân Gecko 107/107; terminal của VS Code 24/25;
  - Terminal, Ghostty, iTerm2 92/92; Orca 95/95; RustCord 124/124; trình soạn kiểu Slate 312/315;
  - chế độ Việt / Anh 130/130; ô mật khẩu 52/52; ô biểu mẫu 76/76.
  Chạy trên máy ảo macOS 26 và macOS 15 của GitHub; chưa có macOS 27 nên đồng hồ và bộ đếm phím của nó được giả lập. Bài nào trượt trên máy
  Intel (chậm, không GPU) thì chấm lại trên máy Apple Silicon.

## 1.15.6 — 2026-12-16

### Sửa lỗi
- **Zen: terminal vẽ trong trang web (fx.sh) không gõ được dấu** — `cha2o` ra `cha22o`, `d9a38ng` ra `d99a38ng`. Nay Zen gõ
  được như Helium: GTV tự nhận ra ô NUỐT phím và gõ kiểu terminal (ký tự xoá + chữ mới trong một lần chèn của
  InputMethodKit) — không gạch chân, không phím giả, không phải bật chế độ nào.

  Gecko không trả lời được câu hỏi đồng bộ nào và bộ đệm của nó chỉ đổi khi trang báo về, nên cách lấy bằng chứng của
  Helium không dùng được. Ở Zen bằng chứng là một DẤU MỐC (`GeckoSwallowWatch`): sau ký tự thường đầu tiên gõ vào một ô
  mà 16 ms sau bộ đệm vẫn rỗng, GTV soạn một ký tự không bề rộng (U+200B — không thấy gì trên màn hình), 20 ms sau huỷ
  nó, rồi đọc ký tự đầu ô. Trang xử lý mọi thứ theo đúng thứ tự gửi; thấy đúng ký tự ấy đứng ĐẦU ô nghĩa là trang đã xử
  lý tới nó mà không giữ lại ký tự gõ trước — ô nuốt phím. Thấy chữ khác: ô giữ chữ. Không thấy gì: chưa kết luận, không
  đoán. Kết luận có sau phím đầu chừng 36 ms, trước phím dấu kế tiếp, nên cả từ đầu tiên sau khi click cũng đúng ngay.

  Phải đọc SAU khi huỷ: lúc dấu mốc còn đang soạn, Gecko trả lời câu hỏi "ký tự đầu ô" bằng chuỗi nó tự nhớ — có ngay, dù
  trang chưa xử lý gì (`IMEInputHandler::GetAttributedSubstringFromRange`; đo ở IME Lab 49576467503). Bản nháp đầu đọc lúc
  đang soạn và ở trang chậm đã kết luận nhầm một ô thường là ô nuốt phím (IME Lab 49492805182) — bản đó chưa từng phát hành.

  Bằng chứng hết hiệu lực khi bộ đệm có chữ, khi có ⏎ / ⇥ / ⎋ / mũi tên / phím tắt ⌘ / click / chuột dời chỗ, hay ngừng gõ
  quá 3 giây; ký tự thường kế tiếp lấy bằng chứng mới. Sau ⏎ (gửi tin) hay sau lúc ngừng gõ ở một terminal vừa có bằng chứng,
  dấu mốc mới được đặt ngay sau ký tự đầu (4 ms) thay vì chờ 16 ms; nếu phím dấu vẫn tới trước kết luận thì phím đó đi
  nguyên văn và cả từ được sửa lại ở phím kế tiếp — không có chữ thay kiểu ô web nào bị gửi lên dòng lệnh.

  Đo trên IME Lab bằng Zen thật:
  - chính trang fx.sh: 11 / 11 bài đúng ở cả hai chế độ đếm phím (đối chứng tắt phần mới: 1 / 11), gồm bài nghiệm thu —
    vừa click vào terminal, gõ `d9a38ng ca61p` làm từ đầu tiên;
  - trang thử chép lớp nhận chữ của fx.sh: 13 / 13 ở cả hai chế độ (đối chứng 1 / 13), gồm ba bài có ⏎;
  - 61 dấu mốc trong lượt đó: 60 có kết luận, 1 lần trang chưa kịp báo — lần thử kế tiếp, ở ký tự sau, có kết luận, và
    phím dấu tới giữa hai lần ấy (dòng sau ⏎) đi nguyên văn rồi được sửa lại: bài vẫn đúng;
  - trang thường của Zen, sáu kiểu (ô nhập, contenteditable, ô có gợi ý tự điền, Slate, trang chậm, dãy ô tự chuyển
    focus), 242 hàng ở hai chế độ đếm phím: giống lượt đối chứng từng hàng, kể cả số lần chữ thô loé lên; không phím nào
    đi đường terminal. Dấu mốc chỉ được đặt ở trang chậm (4 lần trong cả lượt), không lần nào kết luận "nuốt phím";
  - Firefox (cùng mã nhập liệu; bật bằng công tắc của lab): fx.sh 11 / 11, trang thử 13 / 13, trang thường 242 hàng không
    khác hàng nào.

- **Helium: từ đầu tiên sau khi click vào terminal trong trang** (`d9a38ng` gõ ngay sau khi click ra `d9a38ng` — giới hạn
  ghi ở 1.15.5). Bằng chứng của Chromium cần hai lần chèn, nên lần sửa đầu của từ ấy vẫn đi đường ô web; nay khi có bằng
  chứng ngay sau đó, GTV xoá phần từ đã để lại trên dòng lệnh và gõ lại đúng chữ trong một lần chèn kiểu terminal
  (`Session.repairWebWord`). Trên màn hình thấy `dđ9` loé lên chừng một nhịp phím rồi thành `đả`. Ô thường của Helium
  không đổi gì: việc xem lại chỉ chạy khi trang trả lời nhanh và chưa báo chữ nào về sau lần sửa.

  Đo trên IME Lab bằng Helium 0.23 thật, bản này:
  - chính trang fx.sh: 11 / 11 ở cả hai chế độ đếm phím (1.15.5: 10 / 11); trang thử: 13 / 13 (1.15.5: 12 / 13) — bài
    còn trượt ở 1.15.5 chính là "từ đầu tiên sau khi click";
  - trang thường của Helium, bảy kiểu, 300 hàng: giống lượt đối chứng tắt phần mới từng hàng. Lượt chạy lại trên bản cuối
    khác 1 hàng — `vni-fast3` (3 ms mỗi phím) ở ô EditContext, nơi lab làm rơi 6 / 29 phím giả trước khi tới bộ gõ (hiện
    tượng đã ghi ở 1.15.5); chạy lại hai kiểu trang đó: 136 hàng không khác hàng nào. Không phím nào ở trang thường đi
    đường terminal.

  Hồi quy của cả bản này, so từng hàng với 1.15.4: ứng dụng thường và Java 196 hàng, web (Chrome, VS Code) 278 hàng — không
  khác hàng nào; terminal (Terminal, Ghostty, iTerm2) 90 hàng và Orca 58 hàng — không khác hàng nào ở lượt chạy lại (lượt
  đầu: Terminal.app của máy lab mất kết nối với bộ gõ ngay sau lần đổi chế độ Anh / Việt đầu tiên, 30 hàng "GTV không thấy
  phím nào"; và một bài giả lập ứng dụng treo của Orca vốn dao động). Thử đơn vị: 158 556 kiểm tra, không lỗi.

### Giới hạn
- Zen: phím dấu tới trước khi có kết luận — hai phím đầu của từ đầu tiên sau khi click gõ lăn cách nhau dưới ~40 ms, hay
  trang đứng hình đúng lúc đó (máy lab: 1 / 60 lần thử đầu) — thì từ ấy đi đường ô web như trước (rác trên dòng lệnh), từ
  sau đúng.
- Zen, trang thường mà CHẬM (chưa báo ký tự vừa gõ sau 16 ms): ô rỗng nhận dấu mốc một đến ba lần ở mấy ký tự đầu rồi
  thôi. Trong 20–45 ms dấu mốc còn đó, phím không ra chữ (⏎, ⌫, mũi tên) bị Gecko coi là của bộ gõ và mất; ký tự thường
  thì GTV tự đưa vào ô (lab có gặp: chữ vẫn giống lượt đối chứng). IME Lab chưa có bài nào bấm ⏎ / ⌫ đúng trong khoảng
  đó: chưa đo.
- Ô không phải terminal nhưng cũng tự bắt phím ở keydown và không giữ chữ (ứng dụng vẽ trên canvas) được coi như terminal
  và nhận ký tự xoá U+007F. Ở các ô đó đường ô web vốn cũng không gõ được dấu.
- Terminal xterm.js trong trình duyệt (ô nhập ẩn chạy theo con trỏ): chưa thử, nhiều phần không được nhận ra.
- Chỉ Helium và Zen. Chrome, trình duyệt Chromium khác và Firefox chạy được cùng cách nhưng chưa bật: chưa ai báo cần.

### Thay đổi
- IME Lab: bài trên chính trang fx.sh cho Firefox / Zen (`zenfx`, `firefoxfx` — đọc dòng đang gõ qua WebDriver BiDi);
  trang ghi lại mọi sự kiện nó nhận (`…ev`, `…wtermev`), dãy ô một ký tự tự chuyển focus (`…adv`); công tắc `LAB_PROBE`
  (`digits`: mỗi phím số chạy một thí nghiệm với bộ đệm của trình duyệt, `term`: mọi ô web gõ kiểu terminal).
- README: mục terminal trong trang web viết lại cho Helium và Zen, kèm giới hạn.

## 1.15.5 — 2026-12-11

### Sửa lỗi
- **Helium: terminal vẽ trong trang web (bản demo ở fx.sh) không gõ được dấu** — `cha2o` ra `cha2o` / `cha2ào`,
  `d9a38ng ca61p` ra `d9a38ng caâ6ấ1p`. Trang kiểu này (thư viện wterm) bắt phím ngay ở keydown rồi tự gửi ký tự cho ứng dụng
  trong terminal; ô nhập ẩn của nó không bao giờ có chữ, nên lần "thay chữ" của GTV rơi vào chỗ không có gì để thay. Nay, ở
  Helium, GTV tự nhận ra ô như vậy và gõ kiểu terminal — ký tự xoá + chữ mới trong một lần chèn của InputMethodKit, như ở
  terminal của Orca: không gạch chân, không phím giả, không phải bật chế độ nào.

  GTV chỉ gõ kiểu terminal khi có bằng chứng ô NUỐT phím (`SwallowedKeysWatch`): sau khi trang đã trả lời một câu hỏi đồng
  bộ (tức đã xử lý xong các phím trước), bộ đệm của Chromium vẫn cho thấy hai ký tự vừa gõ nằm ngược thứ tự quanh con trỏ.
  Ô giữ chữ thì ký tự gõ trước luôn đứng sát trước ký tự gõ sau. Có bằng chứng rồi thì nó còn hiệu lực chừng nào bộ đệm ở
  mỗi phím vẫn đúng bằng "bộ đệm của phím trước cộng thứ vừa gõ" — trang báo chữ về một lần là hết; click, chuột dời chỗ,
  phím tắt ⌘, ⇥ / ⎋ / mũi tên cũng làm nó hết. Nhờ vậy từ đầu của dòng kế tiếp (sau ⏎) hay từ gõ lại sau ⌫ có dấu ngay.
  Không có bằng chứng thì phiên gõ không nhận gì mới: ô web thường của Helium đi đúng đường ô web như 1.15.4.

  Đo trên IME Lab bằng Helium 0.23.1.1 thật (Chromium 159 — đúng bản người dùng báo lỗi):
  - chính trang fx.sh: 10 / 11 bài đúng ở cả hai chế độ đếm phím (đối chứng 1.15.4: 1 / 11) — `chào`, câu dài, gõ nhanh
    30 ms mỗi phím, Telex, ⌫ rồi gõ lại; tiếng Anh không dấu không phím nào đi đường terminal;
  - trang thử chép lớp nhận chữ của fx.sh: 12 / 13 (đối chứng 1 / 13), gồm hai bài có ⏎;
  - bài trượt ở cả hai nơi là giới hạn ghi dưới đây;
  - trang thường của Helium, sáu kiểu (ô nhập, contenteditable, EditContext, Slate, ô có gợi ý tự điền, trang chậm), 292
    hàng: giống lượt đối chứng tắt phần mới từng hàng ở ba vòng; ở vòng cuối khác 2 hàng — một bài lab làm rơi 3 phím giả
    trước khi tới bộ gõ (GTV chỉ nhận 26 / 29 phím), và một hàng "chỉ ghi" ở trang chậm vốn dao động (Chrome, nơi phần mới
    không chạy, cũng ra y hệt trong cùng vòng). Chạy lặp riêng ô nhập + trang chậm ba lượt: 264 / 264 hàng chấm điểm đỗ
    (ba lượt đối chứng: 263 / 264). Không phím nào ở trang thường đi đường terminal.
  - hồi quy so từng hàng với 1.15.4: ứng dụng thường và Java 196 hàng, terminal 90 hàng — không khác hàng nào; web (Chrome,
    VS Code) 278 hàng và Orca 58 hàng — không khác hàng nào ở vòng trước, vòng cuối khác 2 hàng "chỉ ghi" ở trang chậm và
    một bài giả lập ứng dụng treo của Orca (chạy lại: 58 / 58 giống gốc; bài này từng trượt y hệt trên mã cũ).

  Giới hạn:
  - từ ĐẦU TIÊN gõ ngay sau khi click vào terminal mà lần sửa đầu rơi vào hai phím đầu (`d9…`, `a1`) chưa có bằng chứng: từ
    đó ra nguyên văn, từ kế tiếp trở đi đúng (`cha2o`, `to6i` — lần sửa đầu ở phím thứ ba trở đi — thì đúng ngay);
  - chỉ Helium. Chrome và trình duyệt Chromium khác chạy được cùng cách (đã thử trên lab) nhưng chưa bật; Firefox / Zen
    (Gecko) không trả lời được câu hỏi đồng bộ nào nên chưa có cách chắc chắn để phân biệt ô nuốt phím với trang chưa kịp
    báo — ở đó vẫn như cũ;
  - nếu trong tab đó Chromium đang chèn chữ đoán ở đúng chỗ con trỏ (sau một lần soạn có gạch chân bị huỷ), bộ đệm trông như
    ô giữ chữ và GTV không nhận ra — gõ như 1.15.4.

### Thay đổi
- IME Lab: Helium thật (`helium…`, cask `helium-browser`); bài trên chính trang fx.sh (`heliumfx`: đọc dòng đang gõ của
  ứng dụng qua Chrome DevTools Protocol, không bao giờ bấm ⏎ nên không gửi gì cho mô hình của trang); công tắc `SWALLOW`
  (`all`: bật cho mọi ô web Chromium, `off`: lượt đối chứng).
- README: bỏ lời khuyên bật *Soạn từng từ* cho terminal trong trang web.

## 1.15.4 — 2026-12-09

### Sửa lỗi
- **Ứng dụng winit có quyền gửi phím (Serein, RustCord): xoá con số / dấu cách vừa gõ sau một từ rồi gõ phím dấu thì dấu
  không vào từ đó** — gõ `cấp2`, ⌫, rồi `5` ra `cấp5` thay vì `cập`; gõ `tiếng `, ⌫, rồi `2` ra `tiếng2`. Ở ô đọc được, GTV
  đọc lại từ đứng trước con trỏ sau khi xoá; ô winit không cho đọc, và phiên gõ đã thôi theo dõi từ ngay khi từ kết thúc.
  Nay trên đường phím GTV dùng chính phần chữ nó đang theo dõi (`KeyField`) để gõ tiếp vào từ nằm sát trước con trỏ. Không
  áp dụng khi GTV không còn biết chữ trước con trỏ (vừa click, vừa dời con trỏ).

  Không phải lỗi: `cấp` + phím thanh huyền / hỏi / ngã (`2`, `3`, `4`) ra `cấp2`… — âm tiết kết thúc bằng c, ch, p, t chỉ
  nhận thanh sắc và nặng, nên lõi bỏ dấu coi phím đó là một con số (nhờ vậy `top2`, `ep3` không bị nuốt số); `cấp` + `5` ra
  `cập`. Từ kết thúc bằng âm khác (`đẳng`) đổi được mọi thanh. Luật này có từ bản đầu và giống nhau ở mọi ứng dụng.

### Thay đổi
- IME Lab (RustCord): thêm bài ghi lại luật thanh với âm tiết kết thúc bằng c / ch / p / t, và các bài gõ lại dấu sau khi
  xoá con số / dấu cách.

## 1.15.3 — 2026-12-09

### Sửa lỗi
- **RustCord: ⌥⌫ sau một từ có dấu chỉ xoá phần đuôi không dấu** — gõ `đẳng` rồi ⌥⌫ còn `đẳ`, `xin chào` còn `xin ch`.
  Đây là luật "một từ" của chính ứng dụng (egui 0.29.1: chỉ chữ ASCII là chữ của từ; chữ có dấu, `đ`, `ư` bị coi như dấu
  câu), không phải lỗi phát sinh từ các bản 1.15.x: bản 1.14.5 và 1.15.2 chạy cùng bài thử trên IME Lab ra y hệt (`đẳok`),
  và chữ DÁN vào ô — không qua bộ gõ — cũng còn `đẳ`. Nay, trên đường phím (ứng dụng winit có quyền gửi phím), khi biết chữ
  đứng trước con trỏ GTV tự xoá cả từ: giữ phím ⌥⌫ lại như mọi phím phải sửa chữ rồi gửi đủ số phím ⌫ thường — từ có dấu
  được xoá đúng như một từ không dấu ở chính ứng dụng đó (cùng luật của egui, chỉ khác là chữ có dấu cũng là chữ; dấu cách
  ngay sau từ đi theo từ, như `hello ` ở RustCord). Từ không dấu vẫn do ứng dụng tự xoá như trước; GTV chỉ ghi lại phần nó
  xoá để lần ⌥⌫ kế tiếp vẫn biết chữ đứng trước.
- **RustCord trên macOS 27: gõ xong, ngừng tay hơn 5 giây rồi mới ⌥⌫ thì GTV đã thôi theo dõi chữ vừa gõ.**
  macOS 27 chỉ công bố bộ đếm click mỗi 0,5 giây, nên GTV phải tự đọc trạng thái nút chuột liên tục mới biết chắc không có
  click nào dời con trỏ; việc đọc đó dừng 5 giây sau phím cuối. Nay, ở RustCord, khi ô còn chữ GTV đang theo dõi thì nó đọc
  tiếp tới 30 giây sau phím cuối (đo trên máy thật: một lần đọc khoảng 30 µs, mỗi 8 ms — 0,6 % một nhân trong lúc đọc; ô
  rỗng hay rời ứng dụng thì dừng như cũ). Click trong lúc đó vẫn làm GTV bỏ phần chữ đang theo dõi như trước.

  Giới hạn: GTV chỉ biết chữ gõ liền từ lần click / dời con trỏ / phím tắt gần nhất, và trên macOS 27 là trong vòng 30 giây
  sau phím cuối. Chữ có sẵn trong ô, chữ dán vào, ngay sau khi dời con trỏ, hay lúc ứng dụng đang xử lý phím chậm hơn 25 ms
  thì ⌥⌫ vẫn theo luật của ứng dụng (từ có dấu còn sót phần đầu); không cấp quyền gửi phím (đang soạn từng từ) cũng vậy —
  InputMethodKit không có cách nào xoá chữ đã nằm trong ô winit. Chỉ áp dụng cho RustCord: egui bản mới (Serein, 0.37)
  tính chữ có dấu là chữ, ⌥⌫ ở đó đúng sẵn.

- **Ứng dụng winit có quyền gửi phím (Serein, RustCord): có lúc mất chữ, hoặc dấu của từ đang gõ ra số** — ba lỗi của
  đường phím, tìm từ nhật ký máy báo lỗi (Serein, `cần` ra `2n` / `ca62`):
  - *Bỏ theo dõi đúng lúc lần sửa còn trên đường.* Khi có dấu hiệu "con trỏ có thể đã ở chỗ khác" (bộ đếm click của macOS
    27 công bố muộn tới 0,5 giây) GTV bỏ ngay phần chữ đang theo dõi. Nếu lần sửa của phím dấu vừa gửi chưa về tới thì phím
    ⌫ cuối của nó — phím lẽ ra mang chữ mới — tới như một phím ⌫ thường: ứng dụng xoá thêm một ký tự và chữ mới không bao
    giờ được chốt. Gõ `ca`, phím `6`, rồi `2n` còn lại đúng `2n`. Nay lần sửa đã gửi được để tới trọn vẹn (ô về đúng đích)
    rồi GTV mới bỏ theo dõi: ra `câ2n` — từ bị bỏ giữa chừng nhưng không chữ nào mất.
  - *Chồng lần sửa không giới hạn lúc ứng dụng khựng.* Phím gõ tiếp lúc các phím GTV gửi chưa về được giữ lại và sửa chồng
    lên các lần chưa tới; mỗi lần phải làm lại cả phần chữ từ lần sửa đầu còn dang dở, nên dài hơn lần trước một ký tự.
    Nhật ký máy báo lỗi: 5 phím liền trong 0,36 giây, 20 phím ⌫ cùng trên đường, 2 phím không bao giờ tới — cả từ biến
    mất. Nay chỉ chồng một lần (hai phím dấu gõ liền tay vẫn không nháy); từ phím kế tiếp trở đi phím đi thẳng vào ô như
    phím thường, và khi các phím đã gửi tới hết GTV gửi MỘT lần sửa cho tất cả (mô hình: số phím ⌫ còn dưới một phần ba).
  - *macOS 27: tiến trình bộ gõ bị hệ thống làm khựng giữa hai phím thì từ đang gõ bị bỏ.* GTV đọc trạng thái nút chuột mỗi
    8 ms để biết không có click nào dời con trỏ; hai lần đọc cách nhau quá 50 ms bị coi là "không biết có click không" và
    từ đang gõ bị bỏ — các phím dấu sau đó đi nguyên văn (`cần` ra `ca62`, gõ lại dấu vẫn vậy cho tới khi gõ lại cả từ).
    Đo trên máy báo lỗi: timer 8 ms có lúc tới muộn 30 – 100 ms. Nay, ở ứng dụng mà mọi phím đều qua bộ gõ (đường phím),
    khoảng hở như vậy giữa hai phím cách nhau dưới 0,35 giây không còn là lý do bỏ từ; click thật vẫn được thấy qua lần
    đọc kế tiếp hoặc bộ đếm click của hệ thống như trước. Terminal không đổi (ở đó phím mũi tên đi vòng bộ gõ).
    Chưa chắc chắn: nhật ký bản 1.15.2 không ghi lý do bỏ từ, nên lần `ca62` trên máy báo lỗi có thể do khựng như trên
    hoặc do một cú click hệ thống đếm được. Từ bản này nhật ký ghi rõ lý do mỗi lần đường phím bỏ phần chữ đang theo dõi
    ("đường phím: bỏ phần chữ đang theo dõi — …") và mỗi lần bộ gõ bị khựng mà không bỏ từ.

### Thay đổi
- IME Lab (RustCord): thêm các bài ⌥⌫ sau từ có dấu (⌥ giữ trước / sau phím như tay người, hai lần liền nhau, xen từ không
  dấu, sau 7 giây ngừng tay, sau một click dời con trỏ), hai bài đối chứng dán chữ, và bài dừng tiến trình bộ gõ 100 ms
  giữa hai phím của một từ.

## 1.15.2 — 2026-12-08

### Sửa lỗi
- **Dorion (Discord trong WebKit) và các ô soạn thảo Slate khác trong WebKit: từ đầu tiên của mỗi tin đi nguyên văn** —
  `đẳng` ra `d9ẳng` khi gõ thong thả, ra `d9a38ng` khi gõ nhanh; gõ `đẳng`, ⌘⌫ rồi gõ lại cũng vậy. Ô soạn thảo Slate lúc
  rỗng giữ một ký tự không hiện gì trong trang và báo con trỏ ở SAU ký tự đó; chữ đầu tiên gõ vào thay chỗ nó, nên con trỏ
  vẫn báo đúng vị trí cũ. GTV đọc mốc đầu từ theo vị trí đó, tới phím thứ hai thấy con trỏ "chưa nhích" thì cho là ô báo
  chậm (hoặc chữ vừa gõ đã bị xoá) và thôi sửa từ đó. Không phải lỗi phát sinh từ 1.15 / 1.15.1: phần mã này không đổi từ
  các bản 1.14, và bản 1.14 chạy cùng bài thử ra y hệt. Nay, giữa một từ, khi con trỏ ô báo không khớp mốc đã đọc nhưng
  chữ ngay trước con trỏ đúng là từ đang gõ (và từ đứng trọn ở đó), GTV lấy lại mốc theo con trỏ rồi sửa như thường. GTV
  vẫn không bao giờ sửa ở chỗ nó chưa đọc thấy đúng từ đang gõ.

- Gõ trực tiếp: từ bắt đầu bằng một lần đọc lại ô (ô tự xoá chữ lúc bộ gõ còn nhớ một từ) giữ kiểu gõ của từ trước nó —
  vừa đổi VNI ↔ Telex thì từ đó đi nguyên văn. Nay từ đọc lại luôn gõ theo cài đặt hiện tại.

### Thay đổi
- IME Lab: thêm Safari (WebKit) và trang thử dùng ô soạn thảo Slate thật (thư viện của ô soạn tin Discord), chạy ở cả Safari
  lẫn Chrome.

## 1.15.1 — 2026-12-08

### Sửa lỗi
- **Ứng dụng winit có quyền gửi phím (RustCord, Serein): chữ giật ở mọi phím dấu.** Bản 1.15 để phím dấu đi nguyên văn vào ô
  rồi mới gửi lần sửa. Lần sửa chỉ tới ứng dụng sau khi nó xử lý xong phím vừa gõ, nên khi các phím GTV gửi chưa kịp tới
  hàng đợi của ứng dụng thì nó vẽ một khung hình với phím nguyên văn — `viêt5` nháy lên rồi mới thành `việt` (trên máy lab:
  84 / 192 lần sửa). Nay GTV **giữ phím dấu lại**: ngay trong phím đó nó chốt một ký tự không hiện gì (U+200B) thay cho
  phím — winit chỉ không chuyển phím cho ứng dụng khi bộ gõ vừa chốt chữ — rồi gửi lần sửa xoá ký tự đó cùng phần chữ khác
  và chốt chữ mới. Khung hình ứng dụng vẽ ở giữa (nếu có) trông y như trước khi gõ phím; khung kế tiếp là chữ đã sửa xong.
  Chữ thường vẫn đi thẳng vào ô, không qua bước nào.
- **Đường phím: các phím ⌫ của một lần sửa tới ứng dụng rời rạc, chữ co lại từng nấc rồi mới hiện chữ mới.** 1.15 đưa phím
  vào đầu luồng sự kiện của hệ thống (tầng HID), nên từng phím phải đi qua mọi event tap của các ứng dụng khác — mỗi cái là
  một lượt hỏi sang tiến trình của nó. Trên máy có nhiều ứng dụng đặt event tap (bộ gõ khác, trình quản lý cửa sổ, trình
  chạy lệnh…; máy báo lỗi có 21 cái, khoảng 10 cái chặn phím) các phím tới ứng dụng cách nhau đủ lâu để nó vẽ một khung
  hình giữa chừng. Nay GTV đưa phím vào điểm cuối cùng trước khi sự kiện tới ứng dụng (sau các event tap đó): loạt phím tới
  liền một mạch, và các ứng dụng kia không còn thấy phím ⌫ của GTV. Phím gửi ở điểm đó mà không tới thì GTV tự lùi về tầng
  phiên, rồi tầng HID.
- Đường phím: sau khi gửi lần sửa GTV nán 2,5 ms (trước 1,5 ms) cho cả loạt phím kịp vào hàng đợi của ứng dụng trước khi nó
  chạy tiếp, và tự nán lâu hơn (tối đa 6 ms) khi đo thấy loạt phím tới rời rạc.

### Thay đổi
- Nhật ký (`~/Library/Logs/GTV-trace.log`) ghi số đo của từng lần sửa trên đường phím — phím đầu của lần sửa quay lại sau
  bao lâu, khoảng hở lớn nhất giữa hai phím liền nhau — không kèm chữ nào.

### Lưu ý
- Máy lab chỉ quay được màn hình 8 khung hình mỗi giây, không soi được một khung hình nháy. Việc "không còn khung hình nào
  hiện phím nguyên văn" được bảo đảm bằng cách làm (phím dấu không còn tới ứng dụng) và bằng bài kiểm tra đơn vị mô phỏng
  từng khung hình; chưa có số đo trên máy thật.
- Ô lọc theo chữ đang gõ (bảng chuyển nhanh ⌘K…): trong khung hình ở giữa, chuỗi tìm có thêm ký tự không hiện gì ở cuối.

## 1.15 — 2026-12-08

### Mới
- **Ứng dụng viết bằng winit (RustCord, Serein và các ứng dụng egui / iced khác): gõ không gạch chân, không bôi nền** — khi
  bạn cấp cho GTV quyền gửi phím. Các ứng dụng này bỏ lệnh "thay n chữ cuối" của bộ gõ (winit ghi là việc chưa làm), nên
  trước giờ GTV phải soạn từng từ, và ứng dụng tự vẽ từ đang soạn: RustCord (egui 0.29) bôi nền, Serein (egui 0.37) gạch
  chân. InputMethodKit không có lệnh nào khác để sửa chữ đã vào ô. Với quyền gửi phím, GTV gõ ở đó như ở ứng dụng thường:
  chữ đi thẳng vào ô; khi phải sửa (phím dấu, trả lại từ không phải tiếng Việt), GTV gửi vài phím ⌫ qua hệ thống cho ứng
  dụng xoá phần khác đi (`viêt` + `5`: xoá `5`, `t`, `ê`), và chốt phần chữ mới (`ệt`) bằng InputMethodKit ngay ở phím ⌫ cuối
  của lần gửi — chữ vẫn chỉ tới ứng dụng qua InputMethodKit, GTV chỉ gửi phím ⌫. Không còn các luật riêng của kiểu soạn
  (chốt sau 1 giây, chốt khi nhấn ⌘ / ⌃ / ⌥), và hai giới hạn của kiểu soạn ở RustCord cũng hết: mũi tên bấm ngay sau chữ
  cuối của một từ, ⌫ xoá tới chữ cuối.
  - **Bật:** menu GTV → "Ứng dụng winit: gõ không gạch chân — cấp quyền gửi phím…", rồi tự bật công tắc GTV trong Cài đặt
    hệ thống → Quyền riêng tư & Bảo mật → Trợ năng. Chưa cấp quyền (hoặc bỏ dấu tích ở mục menu đó) thì mọi thứ như 1.14.5.
  - **Phạm vi:** chỉ ứng dụng winit không phải terminal. Mọi ứng dụng khác vẫn chỉ dùng InputMethodKit. GTV không đặt event
    tap, không đọc màn hình hay nội dung của ứng dụng nào; quyền chỉ dùng để gửi phím ⌫ (và ⏎, xem dưới) vào ứng dụng đang gõ.
  - **Thứ tự phím:** bộ gõ thấy từng phím (của bạn và ⌫ của chính nó) đúng lúc ứng dụng xử lý và tự quyết định phím đó làm
    gì, nên nó luôn biết đúng chữ đang có trước con trỏ và tính lần sửa kế tiếp từ đó — kể cả khi phím của bạn tới trước hay
    xen giữa các phím nó gửi. Khi ứng dụng đang xử lý phím chậm hơn tay gõ (phím tới muộn hơn 25 ms), lần sửa được hoãn tới
    lúc ngừng tay 40 ms: chữ đi nguyên văn trong lúc đó rồi được sửa một lần.
  - **⏎ ngay sau một từ phải trả lại phím đã gõ** (`user` gõ bằng Telex): GTV giữ ⏎ lại, sửa từ, rồi gửi lại ⏎ — tin gửi đi
    đúng chữ.

### Lưu ý
- Đường gõ này chỉ mới chạy trên RustCord 0.4.45 thật (IME Lab). Serein và các ứng dụng winit khác dùng chung đường đó nhưng
  chưa được chạy thử: bản phát hành của Serein không có chế độ thử không cần tài khoản.
- Click sang chỗ khác giữa một từ rồi gõ dấu ngay: GTV thấy click qua trạng thái nút chuột (đọc liên tục trong 5 giây sau
  mỗi phím) và bỏ từ đang gõ; click mà lần đọc không thấy (chạm rất nhanh trên trackpad) thì trên macOS 27 chỉ được hệ thống
  báo sau tối đa 0,5 giây — gõ dấu trong khoảng đó có thể xoá nhầm chữ ở chỗ mới.

## 1.14.5 — 2026-12-07

### Sửa lỗi
- **Ứng dụng viết bằng winit (RustCord — egui; các ứng dụng egui / iced khác): mọi từ có dấu ra chữ rác** — ở ô soạn tin của
  RustCord `đẳng cấp` ra `938 c`: chữ cái mất, phím dấu ra số. Lỗi có từ 1.12, bản đầu tiên nhận ra winit — không phải từ các
  bản 1.14.x (bản 1.14 chạy cùng bài thử ra y hệt). Ở các ứng dụng này GTV soạn từ bằng marked text và, từ 1.12, tin câu trả
  lời "ô còn marked text không" của chúng. View của winit không cho biết con trỏ, và InputMethodKit trả lời vùng marked text
  của nó là `{NSNotFound, độ dài}`; GTV đọc thành "không còn" — nên ở phím thứ hai của **mọi** từ nó bỏ từ đang soạn rồi cho
  phím đi nguyên văn, đè lên chữ vừa soạn. Nay GTV không suy gì từ câu trả lời đó ở ứng dụng winit.
- Ứng dụng winit: **phím tắt bấm ngay sau một từ đang soạn (⌘A, ⌘V, ⌘⌫, ⌥⌫…) bị ứng dụng nuốt** — view coi mọi phím tới
  lúc đang soạn là của bộ gõ. Nay từ đang soạn được chốt ngay khi ⌘ / ⌃ / ⌥ được nhấn, phím tắt tới ứng dụng như thường.
- Ứng dụng winit: sau lần chốt ngoài lúc xử lý phím (đổi chế độ Anh / Việt bằng phím tắt, bộ gõ bị gỡ khỏi ô…), phím kế
  tiếp bị nuốt — GTV nay gỡ marked text sau mọi lần chốt, không chỉ lần chốt bằng phím.
- Ứng dụng winit: **click sang chỗ khác lúc đang soạn dở một từ rồi gõ tiếp thì từ cũ bị chèn lại ở chỗ mới** (`xin chao`,
  click về đầu ô, `đi` → `chaod9i xin chao`) — click ở các ứng dụng này không tới bộ gõ. Nay khi sổ phím báo có click (hay
  phím bộ gõ không thấy) từ phím trước, GTV chốt từ đang soạn trước khi xử lý phím mới.
- Ứng dụng winit: chữ của phím không thuộc từ nào (dấu cách, dấu câu, số) nay cũng vào ô bằng một lần chốt của bộ gõ,
  không để phím đi thẳng. egui xử lý các sự kiện của bộ gõ trước chữ của phím đi thẳng trong cùng một khung hình: gõ nhanh
  `Nam, đại` đúng lúc ứng dụng khựng một nhịp thì dấu cách bị xếp sau phần đang soạn của từ kế tiếp và cả từ đó mất
  (`Việt Nam, đại học` ra `Việt Nam, học`).

### Thay đổi
- Ứng dụng winit: từ đang soạn được **chốt sau 1 giây không gõ** (như ở ô Java soạn từng từ). Mũi tên, ⌫ bấm sau đó tới ứng
  dụng như thường. Đổi lại, dấu gõ sau khi đã dừng hơn 1 giây giữa một từ không còn thêm được vào từ đó.

### Lưu ý
- RustCord (egui 0.29) hiện từ đang soạn như một **vùng chọn (bôi nền)** cho tới khi từ được chốt — bằng dấu cách, dấu câu,
  ⏎, phím tắt, hay 1 giây không gõ. Đó là cách egui vẽ phần đang soạn; winit bỏ mọi lần thay chữ trực tiếp của bộ gõ, nên
  không có cách gõ nào khác ở đó.
- RustCord: mũi tên bấm **ngay** sau chữ cuối của một từ đang soạn (chưa gõ dấu cách, chưa quá 1 giây) bị egui bỏ một lần —
  từ vẫn được chốt đúng, bấm lại là được. ⌫ xoá tới chữ cuối cùng của từ đang soạn thì chữ đó còn bôi nền: gõ tiếp, dấu
  cách hay ⌫ lần nữa thay / xoá đúng nó; bấm mũi tên hay ⏎ lúc đó thì chữ ấy nằm lại.
- Mới kiểm chứng trên RustCord 0.4.45 (winit 0.30.13, egui 0.29.1), chạy `--demo` trong IME Lab. Các ứng dụng winit khác
  (egui bản khác, iced…) đi cùng đường đã sửa nhưng chưa được thử trên ứng dụng thật.

## 1.14.4 — 2026-12-07

### Sửa lỗi
- **Ô chat của ZCode (và có thể của mọi ứng dụng Electron có kèm xterm.js: VS Code, Cursor, Claude desktop, T3 Code…) nhận
  kiểu gõ terminal** — `lỗi này` ra `loi6␡␡ôi4␡␡ỗi na2␡␡ày`. Lỗi có từ 1.14.2: ở các ứng dụng đó GTV coi ô web "không có con
  trỏ trên màn hình" là terminal xterm.js. Ô chat của ZCode — một ô thường — cũng trả lời y như vậy. Dấu hiệu đó không đủ để
  gửi ký tự xoá vào một ô, và ở terminal xterm.js nguyên bản không có bằng chứng nào khác (bộ đệm của Chromium ở đó chỉ là
  chữ nó tự đoán), nên **GTV thôi nhận terminal xterm.js nguyên bản**. Ở mọi ứng dụng trừ Orca, ô web lại chỉ đi đường ô web
  như 1.14.1 — không ô nào có thể nhận ký tự xoá nữa. GTV cũng thôi dò xterm.js trong gói ứng dụng (đọc file `.asar` lần
  đầu gõ ở mỗi ứng dụng Electron).
- **Terminal mới của Orca (⌘T) ngay sau khi gõ ở ô chat: từ đầu tiên ra chữ đôi** (`đẳng cấp` → `dđaảng cấp`) — lỗi của
  1.14.3. Bản đó nhớ kết luận "ô này giữ chữ" của ô chat, và ⌘T chỉ bỏ kết luận "là terminal" chứ không bỏ kết luận ấy; Orca
  lại không gắn lại bộ gõ khi mở tab mới, nên từ đầu ở terminal mới đi đường ô thường. Cũng vậy khi focus về terminal bằng
  ⏎ / ⎋ đóng một hộp nhập. Nay ở Orca GTV **không dựa vào kết luận có từ trước nữa**: mỗi lần phải quyết định, nó xem thứ
  trang báo về chính ô đang gõ, sau ký tự vừa gõ vào ô đó.
  - Nội dung có sẵn trong bộ đệm của Chromium không còn được coi là bằng chứng: focus sang một ô rỗng thì bộ đệm còn nguyên
    nội dung của ô trước.
  - Kết luận cũ chỉ còn dùng khi trang chưa kịp trả lời về ký tự vừa gõ (gõ nhanh hơn một nhịp hỏi) — hai ký tự gõ liền
    nhau thì focus không đổi được ở giữa.
  - Phím tắt ⌘, click bộ gõ không thấy, chuột dời chỗ, ⏎ / ⇥ / ⎋ / mũi tên: từ kế tiếp xem lại ô từ đầu.

### Thay đổi
- **Terminal trong VS Code, Cursor, ZCode và các ứng dụng Electron khác (xterm.js nguyên bản) trở lại như trước 1.14.2**:
  GTV không gõ kiểu terminal ở đó nữa, nên gõ tiếng Việt trong các terminal ấy lại ra chữ đôi (`dđ`). Chỉ terminal của Orca
  còn được hỗ trợ: ở đó trang báo từng lần nhận, có bằng chứng thật rằng ô không giữ chữ.

### Lưu ý
- Terminal Orca, từ đầu tiên sau khi focus đổi (terminal vừa nhận focus, mở tab mới, phím tắt ⌘, click, ⏎ / ⎋ đóng một hộp
  nhập) mà phím thứ hai đã là phím dấu (`d9…`, `a1…`): phím dấu ấy hiện nguyên văn tới phím kế tiếp rồi cả từ được sửa lại.
  Chưa có cách nào biết một ô vừa nhận focus là terminal trước khi gõ hai ký tự vào nó mà không đoán — và đoán sai là ký tự
  xoá nằm trong một ô thường (1.14.2), hay chữ đôi ở terminal (1.14.3).
- Ô `textarea` / `input` thường của Orca đang rỗng cũng vậy sau các phím đó: phím dấu đầu hiện nguyên văn một nhịp rồi được
  sửa. Ô chat và ghi chú của Orca (TipTap) thì không — trang báo ngay rằng ô đang giữ nội dung.
- Telex ở Orca: từ mà phím ĐẦU đã phải sửa (`w` → `ư`) gõ ngay sau một phím không ra chữ hiện `w` tới phím kế tiếp.
- Ở các ô của Orca, sau mỗi phím ra chữ GTV hỏi trang một câu đồng bộ (vài mili giây, sau khi phím đã xong). Ứng dụng khác
  không có gì thêm so với 1.14.1.

## 1.14.3 — 2026-11-30

### Sửa lỗi
- **Ô chat của Orca đang rỗng: từ đầu tiên ra chữ kèm ký tự rác** (`đẳng` → `d9 đa3 ả8 ẳn`; ⌘⌫ rồi gõ lại thì đúng) — lỗi
  của 1.14.2. Bản đó coi mọi ô web của Orca chưa từng cho thấy nó giữ chữ là terminal; ô chat đang rỗng, sau ký tự đầu tiên,
  trông y hệt terminal nên nhận kiểu gõ terminal (ký tự xoá + chữ mới). Cũng vậy khi vừa gõ ở terminal rồi sang ô chat: bộ gõ
  không được gắn lại, và ô rỗng không làm Chromium báo gì mới. Nay kiểu gõ terminal (thứ duy nhất gửi ký tự xoá) chỉ được dùng
  ở **lần sửa đầu của một từ**, khi đủ cả bốn điều:
  - đã có bằng chứng ô không giữ chữ: hai ký tự gõ liền nhau, và sau khi trang xử lý xong cả hai, ô vẫn chỉ còn ký tự sau;
  - thứ ô đang báo đúng là ký tự vừa gõ của chính từ đó;
  - trang đã xử lý xong ký tự ấy (không phải chữ Chromium tự đoán cho phím vừa gõ);
  - ô không báo có nội dung sau con trỏ — ô chat và ghi chú của Orca (trình soạn TipTap) luôn có, ngay từ ký tự đầu tiên.

  Thiếu một điều thì phím đi nguyên văn và được sửa lại khi đã rõ ô là gì — không đoán nữa. Bằng chứng cũ bị bỏ khi ô rỗng,
  khi có phím tắt ⌘, khi có click bộ gõ không thấy, hay khi con trỏ chuột đã dời chỗ từ phím trước.

### Lưu ý
- Terminal Orca, từ đầu tiên sau khi terminal vừa nhận focus, sau một phím tắt ⌘, hay sau khi click / dời chuột: nếu phím thứ
  hai của từ đã là phím dấu (`d9…`, `a1…`) thì phím dấu ấy hiện nguyên văn (`d9`) tới phím kế tiếp rồi cả từ được sửa lại
  (`đa…`). Từ có hai ký tự trước phím dấu (`to6i`, `tie61ng`) và các từ sau đó ra dấu ngay.
- Telex, terminal Orca: từ mà phím ĐẦU đã phải sửa (`w` → `ư`) hiện `w` tới phím kế tiếp rồi mới được sửa — lúc đó chưa có
  ký tự nào của từ trong ô để kiểm tra. (1.14.2 sửa ngay, bằng cách đoán; chính phỏng đoán đó gửi ký tự xoá vào ô thường.)
- Ô `textarea` / `input` thường của Orca đang rỗng thì không có gì sau con trỏ: ở đó GTV chỉ còn dựa vào việc biết focus đã
  đổi (phím tắt ⌘, click, chuột dời). Vừa gõ ở terminal, chạm trackpad sang một ô như vậy mà không dời chuột rồi gõ ngay
  trong nửa giây một từ có phím dấu ở vị trí thứ hai: từ đó vẫn có thể nhận ký tự xoá. Ô chat và ghi chú không bị.
- Terminal của VS Code (xterm.js nguyên bản) với bộ đếm sự kiện kiểu macOS 27: ứng dụng treo giữa một từ rồi chạy lại, các
  phím dồn ra có thể làm từ đó sai dấu (`Việt` → `Vieệ`). Lỗi này có từ 1.14.2 (IME Lab 46421258183), bản này chưa sửa.

## 1.14.2 — 2026-11-30

### Sửa lỗi
- **Terminal trong ứng dụng Electron (Orca, VS Code, Cursor…) gõ không ra dấu — "đẳng cấp" thành `dđaẳng caáp`.** Terminal
  ở các ứng dụng này là xterm.js chạy trong Chromium: ô nhập liệu là một textarea ẩn, chữ gõ vào đi thẳng xuống shell chứ
  không nằm lại trong ô. GTV coi nó là ô web thường và "thay `d` bằng `đ`" — xterm.js chỉ thấy có chữ `đ` mới nên gửi thêm
  xuống shell, chữ cũ còn nguyên. Nay GTV nhận ra gói Electron có xterm.js; ở đó, đầu mỗi từ nó xem ô đang gõ có phải
  terminal không, phải thì gõ kiểu terminal như với Terminal / Ghostty / iTerm2 (ký tự xoá + chữ mới trong một lần gửi) —
  không gạch chân, shell nhận đúng chữ. Ô web thường của cùng ứng dụng (ô chat, ô soạn thảo, ô tìm) vẫn đi đường ô web như
  trước; ứng dụng không có xterm.js không đổi gì.
  - xterm.js nguyên bản (VS Code và họ hàng): nhận ra ô terminal vì nó không có con trỏ trên màn hình.
  - Orca (xterm.js có lớp nhận chữ riêng, ô nằm ngay con trỏ terminal và bị xoá trắng sau mỗi lần nhận chữ): nhận ra vì ô
    không bao giờ giữ nhiều hơn lần nhận gần nhất.

### Lưu ý
- Orca: ô thường đang RỖNG, từ đầu tiên mà phím thứ hai đã là phím dấu (`d9…`, `a1…`) ra sai, kèm ký tự xoá — sửa ở 1.14.3.
- Telex, terminal Orca vừa nhận focus: từ đầu tiên mà phím ĐẦU đã phải sửa (`w` → `ư`) có thể ra sai; từ sau thì đúng.
- Ứng dụng trong terminal bật kitty keyboard protocol ở mức "mọi phím thành mã escape" (hiếm) nhận chữ bộ gõ đưa dưới dạng
  khác: ký tự xoá có thể không được hiểu là xoá.

## 1.14.1 — 2026-11-27

### Sửa lỗi
- **Burp Suite (và mọi ứng dụng Java chạy JDK gốc) quay lại soạn từng từ — gạch chân, con trỏ ở đầu từ — sau khi ứng dụng
  cập nhật.** Gõ thẳng ở các ứng dụng này cần trợ thủ Java của GTV trong máy ảo của ứng dụng, và ở 1.14 đường duy nhất đưa nó
  vào là dòng `-javaagent` trong file tham số JVM của ứng dụng. File đó nằm trong gói ứng dụng: Burp Suite cập nhật (thay cả
  gói) hay một công cụ ghi lại `user.vmoptions` là dòng mất, lần mở sau máy ảo không còn trợ thủ — không có gì báo cho người
  dùng. Nay **GTV tự nạp trợ thủ vào máy ảo đang chạy**: khi ô nhập liệu của một ứng dụng Java (JDK gốc, chưa có trợ thủ)
  nhận focus, GTV nạp `gtv-java-helper.jar` qua cổng attach của chính máy ảo — cổng mà `jcmd`, VisualVM và các profiler dùng
  (`VirtualMachine.loadAgent`). Mất vài chục mili giây, không cần mở lại ứng dụng, không cần dòng cấu hình nào, nên không
  còn gì để mất khi ứng dụng cập nhật. Dòng `-javaagent` cũ vẫn dùng được (máy ảo có trợ thủ từ lúc khởi động thì GTV không
  nạp gì nữa).
  - Một từ đang soạn dở kiểu cũ lúc trợ thủ vừa vào được soạn nốt; từ kế tiếp gõ thẳng.
  - Máy ảo mở cổng attach khi nhận SIGQUIT (cách của JDK). GTV chỉ gửi tín hiệu đó cho tiến trình của chính người dùng, đúng
    tiến trình vừa nhận ra là Java, và chỉ khi nó đang bắt SIGQUIT; máy ảo chạy với `-Xrs` (không bắt) mở sẵn cổng từ lúc khởi
    động nên không cần tín hiệu.
  - Máy ảo đang bận (vừa khởi động, đang dọn bộ nhớ) chưa trả lời thì GTV thử lại ở các phím sau, tối đa ba lần, cách nhau
    ít nhất 10 giây; máy ảo đã trả lời "không" thì không hỏi lại. Không nạp được thì ứng dụng soạn từng từ như trước, và mục
    menu *Gõ thẳng trong … (Java)…* nêu lý do kèm dòng cấu hình để thêm tay.
  - Tắt được: menu GTV → *Tự nạp trợ thủ vào ứng dụng Java* (mục hiện khi đang ở một ứng dụng Java chạy JDK gốc).
  - IME Lab (Swing trên Temurin 25.0.5, cùng bản Java Burp Suite đang kèm; ứng dụng không có dòng cấu hình nào): 28/28 bài ở
    cả hai chế độ bộ đếm, mọi phím đi đường thay chữ qua trợ thủ, không một sự kiện soạn nào; trợ thủ vào máy ảo sau 25–33 ms.
    Lượt đối chứng tắt việc tự nạp: cả 19 bài đều có gạch chân. Bài thử của trợ thủ chạy chính đoạn mã nạp đó với máy ảo thật
    (Java 21 và 25): máy ảo thường, `-Xrs`, tắt cơ chế attach, không cho nạp agent lúc chạy — máy ảo nào cũng còn chạy sau khi thử.

### Lưu ý
- Java 21 trở lên in một cảnh báo ra stderr của ứng dụng khi agent được nạp lúc đang chạy, và báo trước rằng một bản Java sau
  này sẽ mặc định từ chối việc đó. Khi ấy (hoặc với máy ảo chạy `-XX:-EnableDynamicAgentLoading`) GTV không tự nạp được: thêm
  dòng `-javaagent` như ở 1.14, hoặc `-XX:+EnableDynamicAgentLoading`, vào tham số JVM của ứng dụng.
- Máy ảo đã tắt cơ chế attach (`-XX:+DisableAttachMechanism`) hay ứng dụng Java chạy trong sandbox: GTV không tự nạp được;
  mỗi lần thử (tối đa ba) làm máy ảo in danh sách luồng ra stdout của nó.

## 1.14 — 2026-11-26

### Thay đổi
- **Bộ gõ InputMethodKit thuần — bỏ hẳn phím ⌫ giả.** Từ 1.13, ở Java / Qt 5 / GTK / winit / LibreOffice và các ô tự vẽ, GTV
  để phím đi thẳng rồi gửi phím ⌫ + chữ mới bằng `CGEventPost` (cần quyền Trợ năng). Cách đó phải đoán thứ tự giữa phím thật và
  phím giả; đoán sai là hoãn mãi lần sửa — `d9a38ng` ra nguyên văn (Burp Suite). Nay GTV không gửi một sự kiện phím nào: mọi
  chữ tới ứng dụng qua đúng giao tiếp của bộ gõ (`insertText`, `setMarkedText`). Không còn mục xin quyền Trợ năng trong menu;
  quyền đã cấp cho GTV có thể gỡ (Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Trợ năng).
- Các ứng dụng đó (Java chạy JDK gốc như Burp Suite / Ghidra khi chưa nạp trợ thủ Java — xem dưới —, Qt 5, GTK, winit, LibreOffice, Emacs, MacVim, ô tự vẽ không cho
  biết con trỏ) trở lại cách của 1.12: soạn từ đang gõ bằng marked text của InputMethodKit — cách duy nhất các bộ công cụ
  này cho bộ gõ sửa chữ đã gõ. Trong lúc gõ một từ, ứng dụng tự vẽ gạch chân cho phần đang soạn (bộ gõ không tắt được: macOS
  chuyển phần đang soạn cho ô kèm kiểu tô sáng của hệ thống, không phải thuộc tính bộ gõ đưa — đo ở IME Lab).
- **Java chạy JDK gốc: gõ thẳng qua trợ thủ Java.** Soạn từng từ trong Burp Suite rất khó chịu: ô đổi tên tab gạch chân từ
  đang soạn, ô soạn request để con trỏ ở đầu từ, và AWT bỏ qua phím tắt / mũi tên / ⌥⌫ bấm ngay sau từ. GTV nay kèm
  `gtv-java-helper.jar` (mã nguồn: `JavaHelper/`): nạp nó vào máy ảo của ứng dụng bằng một dòng
  `-javaagent:/Users/<tên>/Library/GTV/gtv-java-helper.jar` trong tham số JVM (đường dẫn đầy đủ — Java không hiểu `~`; menu GTV
  chép sẵn đúng dòng này. Burp Suite: `user.vmoptions`; Ghidra: `VMARGS` trong `support/launch.properties`; cần Java 11 trở
  lên, máy ảo cũ hơn bỏ qua trợ thủ) thì AWT nhận vùng cần thay của bộ gõ như JetBrains Runtime — GTV thay chữ trực tiếp, không còn
  gì "đang soạn". Trợ thủ chỉ đọc vùng cần thay GTV ghi ở đầu chuỗi gửi, chọn đúng vùng đó trong ô văn bản rồi cho ô chèn
  chữ; chữ của bộ gõ khác đi qua nguyên vẹn. Trợ thủ cũng báo cho GTV ô nào đang giữ focus trong cửa sổ Java: sang ô khác
  thì GTV bắt đầu từ mới, và ở ô không nhận chữ (bảng, cây, nút, ô chỉ đọc) phím đi thẳng tới ứng dụng. Menu GTV có mục *Gõ thẳng trong … (Java)…* khi đang ở ứng dụng Java chưa có trợ
  thủ (chép sẵn dòng cấu hình). IME Lab (JDK 25, Swing): 21/21 bài, kể cả gõ cách nhau 3 ms, ⌥⌫ rồi gõ tiếp, mũi tên / ⌘A
  ngay sau từ, và đổi sang ô khác trong cùng cửa sổ — không một sự kiện soạn nào.
- Menu: *Dùng gạch chân cho …* / *Gạch chân khi gõ trong …* / *Luôn dùng gạch chân* đổi tên thành *Soạn từng từ trong …* /
  *Luôn soạn từng từ* (cài đặt cũ giữ nguyên).
- Java chạy JetBrains Runtime (IntelliJ, Android Studio, ứng dụng Compose Desktop…): gõ thẳng như ô thường, không soạn,
  không gạch chân — AWT của JetBrains Runtime chọn đúng vùng cần thay trước khi chèn (`CInputMethod.selectRange`). GTV nhận ra
  bằng tên hàm đó trong `libawt_lwawt.dylib` của bộ Java mà ứng dụng đang chạy.

### Lưu ý
- Lần ra lỗi chỉ gặp trên máy thật: `defaults write com.gtv.inputmethod.GTV trace -bool true` bật nhật ký sự kiện
  `~/Library/Logs/GTV-trace.log` (tối đa 1 MB) — gắn / rời ô, đường gõ của từng phím (chỉ ghi loại phím: chữ / số / cách…,
  không bao giờ ghi chữ đã gõ), mỗi lần đổi chế độ kèm lý do. Tắt: `defaults delete com.gtv.inputmethod.GTV trace`.
- Java chạy JDK gốc không có trợ thủ: đổi sang ô khác bằng chương trình (không click) trong lúc một từ còn đang soạn thì Java
  không báo cho bộ gõ — từ đó có thể bị chép sang ô mới.
- Gỡ GTV (`uninstall.sh`) không xoá `~/Library/GTV/gtv-java-helper.jar`: ứng dụng Java còn dòng `-javaagent` trỏ tới nó sẽ
  không khởi động được nếu file mất. Xoá dòng đó trước rồi mới xoá file.
- Ô tự vẽ không cho biết con trỏ mà GTV chưa biết (không còn phím ⌫ giả để sửa): từ đầu tiên sau khi ô nhận focus / sau
  click ra nguyên văn, các từ sau được soạn bằng marked text.
- Firefox / Zen không cho bộ gõ hỏi đồng bộ sang trang (Chromium thì được): sau ba phím xoá / phím tắt liền nhau mà con trỏ
  không đổi, từ đầu gõ lại có thể hiện nguyên văn một thoáng rồi mới thành chữ có dấu. Trang đang rất chậm mà bấm ⌘-phím tắt
  ngay sau phím dấu thì phím tắt đó có thể bị bỏ qua một lần.

### Sửa lỗi
- **Gõ ra số / chữ không dấu như đang ở tiếng Anh** sau ⌘Tab, ⌥⌫ hay lúc gõ nhanh, tới lần đổi ứng dụng kế tiếp mới hết
  (macOS 27, Burp Suite): máy đã thật sự nhảy sang English (GTV). Ngay sau khi bộ gõ được gắn vào một ô, macOS có thể chọn
  lại chế độ nó nhớ cho ô / cửa sổ đó; GTV giữ chế độ của mình trừ khi người dùng "có thao tác" — mà thao tác tính cả ⌘ ⌥ ⇧,
  Tab, ⌫, mũi tên và click, đúng những thứ người dùng bấm quanh lúc đổi ứng dụng. Nay chỉ phím macOS dùng để đổi bộ gõ mới
  tính (⌃ của ⌃Space, 🌐 / fn, Caps Lock); click chỉ tính ở chỗ không phải vừa kích hoạt. Lời báo chế độ đầu tiên sau mỗi lần
  gắn không bao giờ là người dùng chọn, kể cả khi ứng dụng bận và nó tới muộn hơn 0,6 s.
- Java chạy JetBrains Runtime: focus sang một ô trống khác trong cùng cửa sổ mà không click (bộ gõ không được gắn lại) thì từ
  đầu tiên ở ô mới ra nguyên văn (`d9a38ng`), các từ sau bị soạn từng từ — GTV tưởng ô không cho biết con trỏ. Ô Java gõ trực
  tiếp luôn báo đúng con trỏ: nay GTV đọc lại từ ở chỗ mới.
- Chế độ V/E có lúc lệch với biểu tượng rồi "tự nhảy" ở lần đổi ứng dụng kế tiếp, sau khi đổi chế độ bằng menu bộ gõ,
  ⌃Space / 🌐 hay công cụ chọn bộ gõ (không phải phím tắt ⌘⇧ của GTV): thông báo đổi bộ gõ của hệ thống có lúc tới khi GTV
  đọc bộ gõ hiện tại vẫn còn ra chế độ cũ, và GTV coi đó là người dùng vừa chọn lại chế độ cũ. Nay GTV chờ một nhịp (80 ms)
  sau thông báo rồi mới đọc, một lần cho cả loạt thông báo của cùng một lần đổi.
- Bộ gõ khởi động lại lúc một ô nhập liệu đang mở (vd. sau khi cập nhật): ô đó chưa áp dụng cài đặt riêng của ứng dụng (loại
  trừ, soạn từng từ, terminal) cho tới khi đổi sang ứng dụng khác. (Từ bản gốc 1.11.2.)
- **Xoá từ vừa gõ (⌥⌫) hay cả dòng (⌘⌫) rồi gõ lại ngay thì ra số / chữ không dấu** (VNI lẫn Telex; Claude, Zalo, VS Code và
  mọi ô web của Chrome / Electron): sau phím xoá hay click, bộ gõ chưa có bằng chứng từ mới nằm ở đâu trong bản sao văn bản
  của Chromium nên bỏ hẳn việc thêm dấu cho từ đó — và cho mọi từ sau, tới khi ngừng gõ hơn 1 s. Nay từ đó tạm đi nguyên văn
  rồi được thay bằng chữ có dấu ngay khi trang cho thấy nó nằm ở đâu (thường ở phím thứ hai, thứ ba), các từ sau gõ như
  thường. Chữ chèn trong một phím chưa tới trang thì không thay theo vị trí ngay trong phím đó (IME Lab: "đ9ẳng").
- **VS Code (và mọi ô web dùng EditContext): gõ dở một từ, xoá bằng ⌥⌫ / ⌘⌫ rồi gõ lại thì ra số, các từ sau cũng vậy tới khi
  ⏎ / ⌘Tab.** Ô EditContext chỉ báo lại chữ cho phía trình duyệt khi con trỏ đổi chỗ; phím dấu thay một chữ bằng chữ cùng độ
  dài (ê → ế) nên bộ gõ đọc thấy chữ cũ hơn một lần sửa. Bấm phím xoá đúng lúc đó thì bản trước kết luận "không biết trang đã
  báo gì" và mọi từ sau đi nguyên văn — không còn đường nào lấy lại bằng chứng vị trí khi gõ liền tay. Nay:
  - bộ gõ nhận ra bộ đệm đang ở một trạng thái cũ của chính chuỗi vừa gõ (chậm vài phím / lần sửa cũng được) và biết chắc
    khi nào trang đã báo tác dụng của phím xoá — từ gõ lại được sửa dấu ngay như thường;
  - đầu chuỗi chưa đáng tin (có click / phím tắt bộ gõ không thấy ngay trước) thì bộ gõ lấy bằng chứng từ chính nội dung:
    bộ đệm cho thấy trọn chữ đang gõ ở cùng một chỗ qua hai phím liền (hoặc sau khi ngừng gõ 1 s) là đủ;
  - từ lỡ đi nguyên văn trong lúc chờ bằng chứng không bị bỏ nữa: có bằng chứng thì nó và các từ sau nó được thay lại bằng
    chữ có dấu trong một lần sửa;
  - phím dấu đầu tiên của một chuỗi chưa đáng tin chỉ bị giữ tối đa 70 ms (trước: 250 ms).
  Bằng chứng kiểu cũ "bộ đệm khớp một trạng thái cũ của chuỗi, dài từ hai ký tự" bị siết thành "khớp trọn chuỗi": dạng cũ có
  thể trùng hợp với đuôi của từ vừa gõ lại và sửa nhầm chỗ.
- **Ô web (VS Code, Claude, Zalo, Chrome…): gõ lại sau ⌘⌫ / ⌥⌫ / click thì thấy chữ thô ("d9…") hiện ra rồi mới nhảy thành chữ
  có dấu.** Sau một phím bộ gõ không biết tác dụng mà con trỏ của bộ đệm không đổi (⌘⌫ bấm hai lần — lần sau không còn gì để
  xoá, nhiều phím tắt liền nhau, click) thì không có gì cho biết trang đã xử lý nó chưa; bản trước cho phím dấu đi nguyên
  văn rồi sửa lại khi có bằng chứng — đúng chữ nhưng thấy nhảy. Nay ngay sau phím ĐẦU của một chuỗi chưa có bằng chứng, bộ
  gõ hỏi ô một câu mà Chromium phải hỏi sang trang rồi chờ trả lời ("ký tự ở điểm này trên màn hình" — câu bộ gõ có cửa sổ
  gợi ý vẫn hỏi; không gửi phím, không đổi gì trong trang). Có trả lời nghĩa là trang đã xử lý xong mọi phím / click trước
  đó; một nhịp sau, con trỏ của bộ đệm là con trỏ thật. Việc này nằm gọn giữa hai phím (chừng 15 ms), nên phím dấu kế tiếp
  sửa đúng chỗ ngay — không chữ thô nào ra trang. Cũng nhờ vậy phím dấu là phím thứ hai của từ ("đ", "á") sau một lúc nghỉ
  ra dấu ngay, không còn bị giữ tới phím kế tiếp. Trang treo không trả lời thì bộ gõ về cách cũ (không bao giờ sửa nhầm chỗ).
- **Telegram (và mọi ô chat tự xử lý ⏎ trước bộ gõ): từ đầu của tin kế tiếp ra nguyên văn, gõ lại ở đầu ô thì bị gạch chân.**
  ⏎ gửi tin không tới bộ gõ; ô bị xoá trắng, bộ gõ còn giữ từ cuối của tin vừa gửi mà con trỏ đã về 0 — và kết luận nhầm "ô
  không cho biết con trỏ" (ô mù): phần còn lại của từ đi nguyên văn, từ sau gõ ở đầu ô được soạn bằng marked text. Nay ô đã
  từng báo con trỏ ở vị trí khác 0 thì không bao giờ bị coi là ô mù: con trỏ về đầu ô là chữ đã bị xoá thật, phím kế tiếp bắt
  đầu từ mới ở đó. (IME Lab, ô chat thử: bản trước ra `tiếng việt⏎d9a38ng cấp`.)
- **Firefox, Zen và các trình duyệt Gecko: gõ nhanh — nhất là ngay sau khi chuyển ứng dụng — hay trang chậm thì có từ không
  nhận dấu.** Gecko trả lời bộ gõ từ một bộ đệm ở tiến trình cha, chỉ cập nhật khi trang báo về; phím sau tới trước lúc đó thì
  bộ gõ thấy con trỏ "chưa nhích" và cho phần còn lại của từ đi nguyên văn (IME Lab, Firefox thật: `đo61i` khi gõ 3 ms / phím,
  `d9a38ng` / `ho5c` khi trang bận). Nay ô web của Gecko đi cùng đường với Chromium — bộ gõ tự giữ vị trí chuỗi đang gõ, bộ đệm
  chỉ để đối chiếu — với các khác biệt của Gecko: bộ đệm không tự đoán (thấy một ký tự của chuỗi là trang đã báo), không hỏi
  đồng bộ sang trang được, và bước "đặt vùng chọn" của một lần thay bị bỏ qua khi vùng thay trùng vùng chọn trình duyệt đang
  nhớ (bộ gõ nới vùng thay một ký tự để nó không trùng).
- Firefox / Zen: gõ dở một từ rồi bấm ⌘⌫ thì ⌘⌫ không xoá gì — bộ gõ khôi phục từ gõ dở ngay trong keyDown của ⌘⌫ làm Gecko
  nuốt chính phím tắt đó. Ở Gecko bộ gõ không sửa chữ trong keyDown của phím không ra chữ.
- **Ô web có gợi ý tự điền bôi đen sau con trỏ** (thanh địa chỉ, ô tìm kiếm có gợi ý — Chrome, Electron, Firefox): phím dấu
  mất hẳn (`tie61ng` ra "tieng") hay gợi ý dính lại thành chữ thật. Nay phím dấu thay luôn cả phần gợi ý đang bôi đen, như
  khi gõ đè lên nó.
- Gõ ngay lúc ô vừa được gắn (vừa mở Raycast, vừa chuyển ứng dụng): ô còn trả lời tạm "con trỏ ở 0" làm từ đầu tiên mất dấu
  và bị coi là ô mù. Nay phím được giữ lại tối đa 70 ms chờ ô trả lời thật rồi mới sửa; ô mù thật thì như trước.
- Ô thường báo chậm hơn phím (bộ đệm phía ứng dụng): bộ gõ có thể đọc lại từ theo bản chụp cũ rồi sửa lệch một ký tự
  (`ca61p` ra "cáp" và thừa "6"). Nay không bắt đầu từ ở vị trí mà dấu cách vừa gõ chưa hiện trước con trỏ, không đọc lại từ
  khi ô đang cho thấy một trạng thái cũ của chính từ đó, và trong một đợt ô báo chậm thì các từ gõ liền tay đi nguyên văn.
- Bật nhật ký (`trace`): ghi thêm quyết định của bộ gõ ở ô web (chuỗi mới đáng tin hay chưa, phím đi nguyên văn chờ trang, sửa
  lại khi có bằng chứng) và ở ô thường (ô báo chậm, giữ phím chờ ô trả lời, ô mù) — vẫn không ghi chữ đã gõ. File nhật ký có
  sẵn mà không mở được thì bỏ dòng đó, không ghi đè cả file.
- Ô thường (gõ trực tiếp): mất dấu từ đang gõ đúng ở phím kết thúc từ (ô chat tự xoá sau khi bấm Gửi rồi tin sau mở đầu bằng
  dấu ngoặc / nháy; ô báo chậm lúc bấm dấu cách liền tay) không còn làm cả từ SAU đi nguyên văn. Từ đang đi nguyên văn bị
  ⌫ hết rồi gõ lại thì gõ như thường.
- Ô thường: chữ tổ hợp (NFD — tên file của Finder) ngay trước con trỏ làm phím dấu ra thô ("ngươi2"); ⌫ vào giữa một từ
  tiếng Anh dài (hơn 12 chữ) hay có chữ lạ rồi gõ tiếp bị thêm dấu như bắt đầu từ mới ("responsibilitié").
- Ghostty: ⏎ / ⇥ bấm liền tay sau phím cuối (lần sửa còn chờ gửi) chạy lệnh chưa được khôi phục — `user` ⏎ chạy "ủe".
- Phím tắt ba phím bổ trợ (⌥⌘⇧V, ⌃⌘⇧4…) làm V/E tự đổi khi nhả phím thừa trước rồi mới nhả ⌘⇧: lần nhả đó trông như nhấn
  tổ hợp đổi Anh/Việt "trơn".
- Từ viết tắt có đ: `d9c` / `ddc` ra "đc" (không bị trả về phím gõ), `D9H` "ĐH"; đ không đứng đầu gõ được — `HD9` "HĐ",
  `QD9` "QĐ", `ND9-CP` "NĐ-CP", `SD9T` "SĐT" (Telex: `HDD`, `QDD`…; gõ lặp `HDDD` ra "HDD").
- Gõ được "Kạn" (Bắc Kạn), "Kông" (Kông Chro), "Kô", "Kơ" (Kơ nia) và vần "oao" (ngoáo ộp).
- VNI: số không áp dụng được gõ ngay sau số vừa thành dấu nghĩa là đang gõ một con số — `i18n`, `e19`, `to19` ra nguyên văn
  (trước: "í8n"). Số áp dụng được vẫn là dấu như mọi bộ gõ VNI (`a10` ra "a", `u23` ra "ủ": gõ lặp số đầu — `u223` — để ra
  "u23").
- Telex: `keeper`, `deeper`, `downward`… ra "keper", "donward" (phím lặp không liền nhau huỷ mũ / móc rồi không khôi phục).
- Từ có sẵn đặt dấu thanh theo kiểu kia (hoà / hòa, thuý / thúy) hay đặt lệch (qúa) không nạp lại được để gõ tiếp.
- Bật nhật ký (`trace`) rồi đĩa đầy: mỗi lần ghi lỗi ném NSException làm bộ gõ chết ở mỗi phím. Nay ghi ở luồng nền, lỗi ghi
  bị bỏ qua.
- Thêm / bỏ một ứng dụng KHÁC khỏi danh sách loại trừ lúc đang tự chọn tiếng Anh thì bị bật tiếng Việt; bộ gõ khởi động lại
  (cập nhật) lúc đang ở ứng dụng loại trừ thì kẹt tiếng Anh ở mọi ứng dụng.
- Màn hình khoá hiện quá 2 phút mà thông báo mở khoá không tới (macOS 27): mở khoá xong máy ở lại ABC. Nay GTV tự dò tới khi
  hết khoá.
- **Java gõ trực tiếp (IntelliJ / Android Studio và các ứng dụng JetBrains Runtime; Burp Suite / Ghidra có trợ thủ): từ được
  sửa lúc hết từ bị mất chữ.** Telex gõ từ tiếng Anh rồi dấu cách (`keeper ` ra "ke ", `user ` ra "u "), `thuwor ` / VNI
  `thu7o3 ` ("thuở" ra "th "), ⌫ làm dời dấu (`hoafn` ⌫ ra "hòan"). JetBrains Runtime chỉ giữ chữ của lần chèn cuối trong mỗi
  phím — dấu cách đè mất chữ bộ gõ vừa đưa và xoá luôn vùng đã chọn; AWT gốc thì bỏ phím ⌫ / ⏎ bấm cùng lần sửa. Nay ở các ô
  này lần sửa cuối từ đi chung với chữ của phím kết thúc từ trong một lần thay, ⌫ dời dấu do bộ gõ tự xoá. Phím kết thúc từ
  không ra chữ (⏎, ⇥, mũi tên) thì không sửa gì trong phím đó: chữ để nguyên như đang hiện.
- Trợ thủ Java: máy ảo Java 8–10 có dòng `-javaagent` không còn chết lúc khởi động (trợ thủ tự thôi ở đó); ô từ chối chữ có
  dấu (ô chỉ nhận số / hex) không còn bị bôi đen vùng vừa định thay — phím sau không xoá mất chữ; ô đang giữ focus chuyển
  từ chỉ đọc sang sửa được thì gõ có dấu ngay, không phải click sang ô khác rồi quay lại.
- Cập nhật ngầm lúc đang ở English (GTV) có thể chọn lại Tiếng Việt (GTV); cập nhật bằng rsync (ổ HFS+) hỏng giữa chừng bị coi
  là đã xong. Phát hành: bài thử trợ thủ Java hỏng không làm đỏ CI; chạy lại lượt Release của commit cũ phát hành mã cũ với số
  build mới nhất.

### Đồng bộ với bản gốc
- Ghép bản gốc S0nnyHoang/gtv 1.11.2. Chế độ terminal của bản gốc (gửi DEL + chữ mới) đã có ở đây từ 1.12 với phần nhận biết
  phím / click đi vòng bộ gõ, nên giữ cách của bản này.

## 1.13.1 — 2026-11-08

### Sửa lỗi
- Burp / Java / Qt 5 / GTK (gõ bằng phím ⌫ giả): có máy gõ dấu không ra ("d9a38ng" ra nguyên văn, "đẳng" ra "đ"). Hệ thống
  báo một phím (Return) kẹt ở trạng thái "đang nhấn" — do ứng dụng khác gửi phím nhấn mà không gửi phím nhả — và GTV coi đó là
  phím người dùng chưa tới ứng dụng nên hoãn mọi lần sửa dấu. Giờ phím kẹt không còn được tính; lần hoãn (khi có phím thật
  của người dùng chưa tới) cũng không bao giờ kéo dài quá 1,5 s dù người dùng gõ liền.
- Phím tắt đổi Anh/Việt (⌘⇧…) không ăn khi hệ thống báo một phím kẹt như trên: GTV tưởng đang giữ phím khác lúc nhấn tổ hợp.
  Giờ phím "đang giữ" quá 2 s mà không lặp (nút chuột: quá 10 s) không còn tính.

## 1.13 — 2026-11-06

### Thay đổi
- Java (Burp Suite, IntelliJ không chạy JBR, Ghidra…), Qt 5, GTK, winit, LibreOffice: gõ không gạch chân, con trỏ luôn ở
  sau chữ. GTV gõ thẳng như ở ô thường rồi sửa dấu bằng phím ⌫ + chữ mới gửi vào ô. Cần quyền Trợ năng: menu bộ gõ →
  *Gõ không gạch chân trong Java, Qt 5, GTK…: cấp quyền Trợ năng…* (cấp một lần — bản phát hành giờ ký bằng chứng chỉ cố
  định nên quyền giữ qua các lần cập nhật). Chưa cấp thì gõ bằng gạch chân như trước.
  - Ứng dụng chậm (phím thật tới trước phím sửa), gõ nhanh, ⌫ ngay sau phím dấu: GTV dựng lại chữ thật trong ô theo đúng
    thứ tự ứng dụng xử lý rồi sửa đúng phần lệch.
  - Người dùng đã bấm ⌫ / mũi tên / ⏎ / click / ⌘… mà phím đó chưa tới ứng dụng: GTV hoãn phím sửa (không bao giờ xoá lố
    vào chữ có sẵn hay xoá ở chỗ con trỏ mới); không chắc thì để chữ nguyên văn.
- Ô tự vẽ không cho biết con trỏ (GPUI, terminal nhúng…): nhận ra ở phím sửa đầu tiên rồi gõ bằng phím ⌫ giả (không gạch
  chân); chưa có quyền Trợ năng thì từ sau gạch chân thay vì ra nguyên văn. Đổi ô / click thì nhận lại từ đầu.
- Bỏ mọi chỗ làm một ứng dụng lúc gạch chân lúc không (một lần đọc con trỏ {0,0} không còn bật gạch chân cho cả cửa sổ về
  sau). Danh sách gạch chân mặc định cũ (Alacritty, Warp, các terminal) đã bị lưu vào cài đặt được gỡ một lần.

### Sửa lỗi
- Chrome / Electron (VS Code, Slack, Discord, Claude, Zalo…): gõ nhanh hay trang chậm ra "đa38ng", "đả8ng", mất dấu lúc
  được lúc không. Chromium chỉ cho bộ gõ thấy bản sao văn bản cập nhật sau khi trang xử lý xong; GTV giờ tự giữ vị trí của
  cả chuỗi gõ liền (kể cả mọi ⌫) và chỉ dùng bản sao để nhận ra trang chậm / chữ bị đổi / con trỏ đã dời.
- Chrome / Electron: trang xoá ô sau khi gửi tin, trang tự đổi chữ (Notion "->" → "→", dấu đầu dòng), click lùi vào giữa
  văn bản, gõ chèn trước chữ có sẵn (VS Code tự đóng ngoặc / nháy), ⌫ lùi về từ trước rồi gõ dấu, gõ ngay sau ⏎ / mũi tên:
  không sửa nhầm chỗ, chữ đã xoá không sống lại. Lúc không chắc vị trí (trang rất chậm ngay sau click / ⏎), phím dấu đi
  nguyên văn thay vì đoán.

## 1.12 — 2026-11-06

### Thay đổi
- Terminal (Ghostty, iTerm2, Terminal.app, Rex, Muxy, kitty, WezTerm): gõ thẳng, không còn gạch chân. Phím tới shell
  ngay khi gõ nên gợi ý lệnh của fish / zsh hiện đúng và Ctrl+E nhận cả gợi ý (trước đây chỉ hoàn thành phần chữ đang
  gạch chân). Khi thêm dấu, GTV gửi một lần "xoá + chữ mới" xuống shell, không nháy chữ. Muốn gõ có gạch chân như
  trước: menu bộ gõ → *Gạch chân khi gõ trong …*.
- Terminal: GTV tự biết khi có phím hay click không qua bộ gõ (⌘V, mũi tên và Ctrl+A ở iTerm2, Tab ở Muxy, ⌫ / Tab /
  mũi tên ở Terminal.app, click dời con trỏ ở Ghostty…) nên không xoá nhầm chữ không phải do nó gõ (vd. dán giữa một từ
  rồi gõ dấu). Không event tap, không cần quyền: trong lúc gõ, GTV đọc trạng thái phím đặc biệt và nút chuột của hệ
  thống. iTerm2, Terminal.app: sau ⌫ / click thì đọc lại từ trên màn hình để gõ tiếp.
- Thanh Find, command palette… trong app terminal gõ như ô văn bản thường.
- Herdr: gõ thẳng xuống shell như Ghostty / Muxy (không gạch chân); thanh Find và ô prompt gõ như ô văn bản thường.
- Ứng dụng chưa kiểm chứng có ô tự vẽ không cho biết con trỏ (GPUI, terminal nhúng, ứng dụng Rust…): không còn từ nào ra
  nguyên văn (`d9a82ng`) — từ bắt đầu khi ô báo con trỏ ở đầu được gõ bằng gạch chân, cách đúng ở mọi ô; ô có con trỏ giả
  (ô chat trong game SDL) cũng vậy từ từ thứ hai.
- Kaku (bản fork của WezTerm) và Iruka (SwiftTerm): gõ thẳng xuống shell như các terminal khác.
- Ứng dụng GTK (CherryTree, GIMP, Inkscape…) và winit (egui, iced, Alacritty…): gõ được dấu (gạch chân trong lúc gõ một từ).
  Trước đây GTK mất cả từ khi gõ dấu cách, winit nuốt dấu cách / ⏎ ngay sau từ.
- Terminal SwiftTerm nhúng trong ứng dụng khác (SSH client, agent…): gõ bằng gạch chân thay vì ra chữ rác.
- Ứng dụng Flutter (LocalSend, RustDesk, Reqable…): ô văn bản gõ trực tiếp như trước; terminal xterm.dart gõ bằng gạch chân.
- Chế độ V/E giữ cố định: đổi ứng dụng, quay lại sau ô mật khẩu / màn hình khoá không làm nhảy chế độ. Người dùng tự
  đổi (⌘⇧, ⌃Space, 🌐, menu bộ gõ, kể cả khi đang ở bộ gõ khác) thì theo.

### Sửa lỗi
- macOS 27: ⌘⇧Z, ⌘⇧4, ⌘⇧← / → (chọn chữ), ⌘⇧ + click bị hiểu nhầm là phím tắt đổi chế độ, và có lúc lựa chọn chế độ của
  người dùng bị đảo lại sau khi đổi ứng dụng (macOS 27 chỉ cập nhật thời điểm sự kiện mỗi 0,5 s cho ứng dụng khác, GTV
  không còn dựa vào đó).
- Đang ở bộ gõ khác (ABC…) chọn "Tiếng Việt (GTV)" / "English (GTV)" trong menu bộ gõ có lúc lại ra chế độ cũ: lời báo cho
  lần GTV tự chọn lại chế độ cũ tới sau lựa chọn của người dùng và bị coi là người dùng chọn; GTV khởi động theo lựa chọn
  đó, hay vừa rời ứng dụng loại trừ, cũng chọn đè. Đổi chế độ hai lần liền tay (⌘⇧ rồi ⌃Space…) không còn bị đảo lại.
- Ứng dụng loại trừ được macOS chọn lại tiếng Việt (nhớ theo ứng dụng) không còn làm chế độ tiếng Anh thành tiếng Việt khi
  rời ứng dụng đó.
- Gạch chân (ứng dụng chọn gạch chân, *Luôn dùng gạch chân*): xoá lùi rồi gõ tiếp trong một từ ra sai (`anht⌫f`).
- Gõ ngay khi ô nhập liệu vừa hiện (TinyCast, Spotlight-style: ⌘Space rồi gõ liền `d9a38ng`) có lúc ra `d9ẳng`: lời báo
  chế độ mà macOS gửi sau mỗi lần gắn bộ gõ, tới sau phím đầu tiên, làm GTV quên chữ vừa gõ.
- Ứng dụng Java (Burp Suite, IntelliJ, Ghidra… — AWT / Swing / JavaFX / Compose Desktop) không gõ được dấu: Java bỏ qua
  cách thay chữ trực tiếp, GTV tự nhận ra và gõ bằng marked text (có gạch chân trong lúc gõ một từ, như bộ gõ tiếng
  Nhật / Trung — cách duy nhất Java hỗ trợ). Từ đang gạch chân được chốt sau 1 giây không gõ: Java nuốt phím ←, ⌘A, ⌘S,
  Esc… nếu bộ gõ chốt từ ngay lúc phím đó tới.
- Qt 5 (VLC 3, KeePassXC, Wireshark, VirtualBox 6…), LibreOffice, Emacs, MacVim: không ra dấu, có lúc chèn "ư" vào giữa từ
  ("awesome" → "aưesome"). Các ứng dụng này bỏ qua cách thay chữ trực tiếp: GTV tự nhận ra và gõ bằng marked text.
- Chrome, Electron (VS Code, Slack, Claude…): ⌫ làm dời dấu thanh xoá mất hai ký tự (kiểu dấu cũ: `hoafn⌫` ra `hò`
  thay vì `hòa`).
- Gõ rất nhanh khi trang web xử lý chậm: không bao giờ sửa sai chỗ (đảo thứ tự `nhw` → `nưh`, xoá chữ sau từ) — GTV thấy
  ô chưa cập nhật thì để các chữ còn lại của từ đi nguyên văn.
- Chọn một mục trong menu bộ gõ khi đang có chữ gạch chân làm mất chữ đó.
- Spotlight / Raycast / Alfred mở trên một ứng dụng bị loại trừ: không bật được tiếng Việt.
- Hiếm: ứng dụng tự chốt phần gạch chân (đổi ô, click mà bộ gõ không thấy) rồi gõ tiếp thì chữ bị nhân đôi.
- Terminal: ⏎ / ⇥ ngay sau ← / ↑ / click có thể chạy một lệnh đã bị sửa sai (`echo àa`, xoá chữ của lệnh lấy từ lịch sử).
  Từ không phải tiếng Việt kết thúc bằng ⏎ / ⇥ nay cũng được khôi phục (`nvm use⏎` chạy `nvm use`, không phải `nvm úe`).
- Terminal qua ssh chậm (in lại 200–300 ms), ứng dụng toàn màn hình (Claude Code…): không còn mất dấu khi gõ liền tay.
- Ghostty: ⏎ / ⌫ / ⇥ ngay sau ⌘V hay click không còn bị nuốt. ⇧⇥ tới shell.
- macOS 27: ⌘⇧ + phím bấm nhanh (⌘⇧Z…) không đổi chế độ nhầm; dừng tay giữa từ quá 5 giây trong iTerm2 / Terminal.app
  không mất từ.
- Gõ nhầm rồi ⌫ giữa từ tiếng Việt ra lại đúng chữ (`tieengd⌫s` → `tiếng`, không còn `tieengs`); ⌫ trong từ tiếng Anh
  không tắt tự khôi phục (`sr⌫erver` → `server`).
- Telex: từ tiếng Anh có chữ cái gõ lặp được khôi phục đúng (`sorry`, `password`, `message`, `coffee`, `worry`, `cheese`…);
  gõ được `ngoèo`, `khoèo`, `thuở` (`thuwor`), `Đắk Lắk`, `Krông Pắk`, `goòng`, `moóc`.
- Unicode tổ hợp: ⌫ rồi gõ tiếp dấu vào từ có dấu đã gõ xong hoạt động như với Unicode dựng sẵn.

### Cài đặt / cập nhật
- Cập nhật bộ gõ nguyên khối: chép và kiểm bản mới trước, rồi mới thay và tắt bản cũ — lỗi giữa chừng (vd. đĩa đầy) thì
  bộ gõ cũ vẫn chạy. Không bao giờ cài đè bằng bản cũ hơn (mở một GTV.app cũ thì hỏi trước).
- Bộ gõ tự chạy GTV.app ngầm (vd. sau khi Sparkle cài bản mới) không còn giành bộ gõ khác người dùng đang dùng.
- Tự cập nhật đọc bản phát hành của repo này (meichengg/gtv), ký bằng khoá riêng.
- "Chọn GTV khi đăng nhập" hiện đúng trạng thái thật; mục đăng nhập người dùng đã gỡ không bị thêm lại.

### Lưu ý
- vim / nvim, vi-mode của shell: ở normal mode các phím là lệnh — chuyển sang tiếng Anh (⌘⇧) khi gõ lệnh, hoặc dùng
  plugin tự đổi bộ gõ (vd. im-select.nvim với `com.gtv.inputmethod.GTV.en` / `com.gtv.inputmethod.GTV.vi`).
- macOS 27, phím do chương trình gõ hoặc điều khiển từ xa (Chrome Remote Desktop…): GTV chưa phân biệt được ⌘⇧ + phím chữ
  với ⌘⇧ trơn; bàn phím thật thì được.

## 1.11.2 — 2026-11-11 (bản gốc)

### Thay đổi
- Terminal (Terminal, iTerm2, Ghostty, kitty, Alacritty, WezTerm, Warp…): gõ tiếng Việt không còn gạch
  chân. Chữ được gửi xuống shell ngay nên gợi ý tự động (zsh-autosuggestions, fish…) hiện bình thường,
  không phải bấm Tab.
- Menu GTV: thêm "Chế độ terminal cho <ứng dụng>" để bật cho terminal chưa có trong danh sách. Nếu một
  terminal gõ bị lỗi, bật "Dùng gạch chân cho <ứng dụng>" để quay lại cách cũ.

### Sửa lỗi
- Sau khi GTV cập nhật hoặc khởi động lại, cửa sổ đang mở chưa áp dụng cài đặt riêng của ứng dụng
  (loại trừ, gạch chân) cho tới khi chuyển sang ứng dụng khác.

## 1.11.1 — 2026-10-12

### Sửa lỗi
- Xoá lùi vào một từ đã gõ xong rồi gõ tiếp dấu không có tác dụng (vd. `hoir ` → xoá còn `hoi` → gõ `r`
  ra `hoir` thay vì `hỏi`).

## 1.11 — 2026-10-09

### Tính năng mới
- Tự động cập nhật: GTV tự kiểm tra bản mới khi khởi động và mỗi 24 giờ. Khi có bản mới, hiện thông
  báo kèm nội dung cập nhật, có thể cài ngay, bỏ qua phiên bản đó hoặc nhắc sau.
- Menu GTV: thêm "Kiểm tra cập nhật…" và tuỳ chọn "Tự động kiểm tra cập nhật".

## 1.10.5 — 2026-10-06

### Sửa lỗi
- Telex: gõ `ww`, `[[`, `]]` trong ô nhập liệu của trang web (Chrome, ô "Ask Google"…) và các ứng dụng
  Electron như Claude desktop ra `ưw`, `ơ[`, `ư]` thay vì `w`, `[`, `]`.

## 1.10.4 — 2026-10-05

### Sửa lỗi
- Telegram Desktop: gõ `[[`, `]]`, `ww` ra `ơ[`, `ư]`, `ưw`.

## 1.10.3 — 2026-10-05

### Thay đổi
- Telex: gõ `[` hai lần ra dấu `[` (thay vì `ơơ`), tương tự `]` → `]`, `{` → `{`, `}` → `}`.

## 1.10.2 — 2026-10-03

### Sửa lỗi
- Sau khi gập máy (hoặc máy ngủ) rồi mở lại, bộ gõ ở lại ABC thay vì quay về GTV.

## 1.10.1 — 2026-10-03

### Thay đổi
- Kiểu viết thân mật luôn bật, bỏ tuỳ chọn trong menu.

## 1.10 — 2026-10-03

### Tính năng mới
- Hỗ trợ kiểu viết thân mật: `zậy`, `zị`, `dzô`, `qá` (phụ âm đầu `z`, `dz`, `q` không cần `u`).

## 1.9.3 — 2026-10-02

### Sửa lỗi
- Khoá màn hình rồi mở khoá, bộ gõ ở lại ABC thay vì quay về GTV.

## 1.9.2 — 2026-10-02

### Tính năng mới
- Hiện phiên bản trong menu GTV.

## 1.9 — 2026-10-02

### Thay đổi
- Icon bộ gõ cùng kích thước với icon ABC; icon ứng dụng trong danh sách loại trừ.
- Lần cài đầu: nếu không bật được bộ gõ, hiện hướng dẫn thêm bằng tay.

## 1.8 — 2026-10-02

### Tính năng mới
- Tự chọn GTV khi đăng nhập (tắt được trong menu).

## 1.7 — 2026-10-02

### Thay đổi
- Tiếng Anh là một chế độ của GTV ("English (GTV)"): chuyển Anh/Việt không còn nháy cửa sổ.
- Âm báo của hệ thống khi chuyển Anh/Việt (tắt được trong menu).

## 1.6 — 2026-10-02

### Thay đổi
- Phím chuyển Anh/Việt mặc định là ⌘⇧ (Command + Shift); thêm lựa chọn ⌥⇧.
- Mặc định đặt dấu kiểu cũ (`hòa`, `thúy`).
- Danh sách ứng dụng loại trừ hiện dạng menu con.

## 1.5 — 2026-10-02

### Thay đổi
- Mọi cài đặt nằm trong menu bộ gõ của macOS; biểu tượng V/E riêng thành tuỳ chọn.
- Ứng dụng loại trừ không bao giờ gõ tiếng Việt.

## 1.4 — 2026-10-02

### Tính năng mới
- Ứng dụng không gõ tiếng Việt (vd. IDE): tự chuyển sang tiếng Anh khi dùng ứng dụng đó.

## 1.0 – 1.3 — 2026-10-02

### Tính năng mới
- Bộ gõ tiếng Việt cho macOS: Telex, VNI, Telex đơn giản; Unicode dựng sẵn, Unicode tổ hợp, TCVN3.
- Không gạch chân chữ đang gõ; không lỗi "dđ" ở thanh địa chỉ trình duyệt.
- Tự khôi phục từ tiếng Anh, bỏ dấu tự do, gõ lặp để huỷ dấu.
- App riêng: mở GTV là tự cài và chọn bộ gõ; phím tắt chuyển Anh/Việt.
