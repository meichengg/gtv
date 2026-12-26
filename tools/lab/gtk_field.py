# Ô chữ của một ứng dụng GTK 3 (CherryTree, GIMP…), cho IME Lab. Cần Homebrew gtk+3 và pygobject3.
#   gtk_field.py <file> [entry]: ghi nội dung ô ra <file> mỗi khi đổi; <file>.ready khi ô đã nhận phím; có <file>.clear thì xoá ô. "entry": ô một dòng (GtkEntry) thay cho GtkTextView.
# GdkQuartzView không cho bộ gõ đọc gì, con trỏ nó báo là giả; vùng thay thì chỉ dùng ĐỘ DÀI: xoá bấy nhiêu ký tự trước con trỏ (`delete-surrounding`) rồi chèn.
import os
import subprocess
import sys

# Ứng dụng GTK thật (CherryTree, GIMP) mang theo mô-đun "quartz" và danh sách của nó. Bản Homebrew để GTK tự chọn, và trên máy lab nó không chọn mô-đun nào: phím không bao giờ tới bộ gõ.
os.environ.setdefault("GTK_IM_MODULE", "quartz")
print("immodules:", subprocess.run("gtk-query-immodules-3.0 | grep -i -A1 quartz; ls $(brew --prefix)/lib/gtk-3.0/3.0.0/", shell=True, capture_output=True, text=True).stdout.strip().replace("\n", " | "), flush=True)

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import GLib, Gtk, Pango  # noqa: E402

out, entry = sys.argv[1], "entry" in sys.argv[2:]
win = Gtk.Window(title="GTV Lab GTK")
win.set_default_size(680, 200)
win.move(200, 200)
box = Gtk.Entry() if entry else Gtk.TextView()
box.override_font(Pango.FontDescription("Menlo 18"))
win.add(box)
held = box if entry else box.get_buffer()


def text():
    return held.get_text() if entry else held.get_text(held.get_start_iter(), held.get_end_iter(), True)


def save(*_):
    with open(out + ".tmp", "w", encoding="utf-8") as f:
        f.write(text())
    os.replace(out + ".tmp", out)


def poll():
    if os.path.exists(out + ".clear"):
        held.set_text("")
        save()
        os.unlink(out + ".clear")
    return True


def ready():
    win.present()
    box.grab_focus()
    save()
    GLib.timeout_add(1200, lambda: open(out + ".ready", "w").write("ready") and False)
    return False


held.connect("changed", save)
win.connect("destroy", Gtk.main_quit)
win.show_all()
print("GTK", Gtk.get_major_version(), Gtk.get_minor_version(), Gtk.get_micro_version(), "entry" if entry else "textview", flush=True)
GLib.timeout_add(500, ready)
GLib.timeout_add(20, poll)
Gtk.main()
