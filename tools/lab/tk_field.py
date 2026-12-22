# Ô chữ của một ứng dụng Tk (tkinter — IDLE, ứng dụng Python), cho IME Lab.
#   tk_field.py <file>: ghi nội dung ô ra <file> mỗi khi đổi; <file>.ready khi ô đã nhận phím; có <file>.clear thì xoá ô.
# TKContentView bỏ qua vùng cần thay của insertText và luôn báo con trỏ ở {0, 0}: chỉ gõ được bằng cách soạn từ.
import os
import sys
import tkinter as tk

out = sys.argv[1]
root = tk.Tk()
root.title("GTV Lab Tk")
root.geometry("680x200+200+200")
box = tk.Text(root, font=("Menlo", 18), height=5, undo=False)
box.pack(fill="both", expand=True)


def save(*_):
    with open(out + ".tmp", "w", encoding="utf-8") as f:
        f.write(box.get("1.0", "end-1c"))
    os.replace(out + ".tmp", out)
    box.edit_modified(False)


def poll():
    if os.path.exists(out + ".clear"):
        box.delete("1.0", "end")
        save()
        os.unlink(out + ".clear")
    root.after(20, poll)


def ready():
    root.lift()
    root.focus_force()
    box.focus_set()
    save()
    root.after(1200, lambda: open(out + ".ready", "w").write("ready"))


box.bind("<<Modified>>", save)
root.after(300, ready)
poll()
root.mainloop()
