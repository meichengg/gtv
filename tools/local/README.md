# Thử ngay trên máy này

`tools/lab` chạy trên máy ảo của GitHub. Ở đây là bản thử trên máy thật của người phát triển (macOS 27, app thật), tách hẳn khỏi GTV đang dùng:

- `ime.sh` dựng một bộ gõ riêng "GTV Lab" (`com.gtv.inputmethod.GTVLab`, cài đặt riêng) từ cây đang làm; `ime.sh remove` gỡ nó.
- `thu.py` mở trình duyệt với hồ sơ tạm, chọn GTV Lab, gõ, đọc kết quả, rồi trả lại bộ gõ và ứng dụng cũ.
- Chỉ chạy khi không ai đang dùng máy; chạm phím hay chuột là dừng ngay (`DRIVER_GUARD=1`).
- `thu.py <trình duyệt,…> <loại trang,…> [mẫu bài…]` (như `zen,librewolf forms`), hay `thu.py app tk,sdl3,gtk,gtkentry,cherrytree [mẫu bài…]` cho ứng dụng tự vẽ. Ô GTK (`gtk_field.c`) chạy bằng bộ GTK mà
  CherryTree trên máy mang theo. `CHUP=1`: chụp cửa sổ thử sau mỗi bài.
- `webkitapp.sh` dựng một ứng dụng nhúng WKWebView; `thu.py webkitapp xterm,wterm,slate,-,ce` gõ trong nó. `xtermfar`: máy chủ ở xa, chữ in lại chậm; `xtermtui`, `xtermstream`: chương trình chiếm cả màn hình.
- Lượt thử chết giữa chừng thì một tiến trình canh riêng chọn lại bộ gõ cũ và đóng các cửa sổ thử. Hai lượt không bao giờ chạy cùng lúc.
