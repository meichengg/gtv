// Ô chữ của một ứng dụng GTK 3, dựng trên bộ GTK mà CherryTree trên máy này mang theo (không cần cài Homebrew gtk+3 như `tools/lab/gtk_field.py`; hành vi như tệp đó).
//   gtk_field <file> [entry]: ghi nội dung ô ra <file> mỗi khi đổi; <file>.ready khi ô đã nhận phím; có <file>.clear thì ứng dụng tự xoá ô. "entry": GtkEntry thay cho GtkTextView.
// CherryTree không kèm tệp khai báo: các hàm dùng tới được khai ngay ở đây.
#include <stdio.h>
#include <string.h>
#include <unistd.h>

typedef void *P;
extern void gtk_init(int *, char ***); extern void gtk_main(void);
extern P gtk_window_new(int), gtk_entry_new(void), gtk_text_view_new(void), gtk_text_view_get_buffer(P);
extern void gtk_window_set_title(P, const char *), gtk_window_set_default_size(P, int, int), gtk_window_move(P, int, int), gtk_window_present(P);
extern void gtk_container_add(P, P), gtk_widget_show_all(P), gtk_widget_grab_focus(P), gtk_widget_override_font(P, P);
extern P pango_font_description_from_string(const char *);
extern void gtk_text_buffer_get_bounds(P, P, P), gtk_text_buffer_set_text(P, const char *, int), gtk_entry_set_text(P, const char *), g_free(P);
extern char *gtk_text_buffer_get_text(P, P, P, int);
extern const char *gtk_entry_get_text(P);
extern unsigned long g_signal_connect_data(P, const char *, void (*)(void), P, P, int);
extern unsigned g_timeout_add(unsigned, int (*)(P), P);

static P win, box, buffer;
static const char *out;
static int entry;

static void write_file(const char *suffix, const char *text) {
    char tmp[1200], path[1200];
    snprintf(path, sizeof path, "%s%s", out, suffix);
    snprintf(tmp, sizeof tmp, "%s.tmp", path);
    FILE *f = fopen(tmp, "w");
    if (!f) return;
    fputs(text, f);
    fclose(f);
    rename(tmp, path);
}
static void save(void) {
    if (entry) { write_file("", gtk_entry_get_text(box)); return; }
    _Alignas(16) char a[256], b[256];            // (GtkTextIter: 80 byte)
    gtk_text_buffer_get_bounds(buffer, a, b);
    char *t = gtk_text_buffer_get_text(buffer, a, b, 1);
    write_file("", t);
    g_free(t);
}
static int poll(P _) {
    char path[1200];
    snprintf(path, sizeof path, "%s.clear", out);
    if (access(path, F_OK) == 0) {
        if (entry) gtk_entry_set_text(box, ""); else gtk_text_buffer_set_text(buffer, "", 0);
        save();
        unlink(path);
    }
    return 1;
}
static int told(P _) { write_file(".ready", "ready"); return 0; }
static int ready(P _) { gtk_window_present(win); gtk_widget_grab_focus(box); save(); g_timeout_add(900, told, 0); return 0; }

int main(int argc, char **argv) {
    if (argc < 2) return 2;
    out = argv[1];
    entry = argc > 2 && !strcmp(argv[2], "entry");
    gtk_init(&argc, &argv);
    win = gtk_window_new(0);
    gtk_window_set_title(win, "GTV Lab GTK");
    gtk_window_set_default_size(win, 680, 200);
    gtk_window_move(win, 200, 200);
    box = entry ? gtk_entry_new() : gtk_text_view_new();
    gtk_widget_override_font(box, pango_font_description_from_string("Helvetica 18"));
    gtk_container_add(win, box);
    if (!entry) buffer = gtk_text_view_get_buffer(box);
    g_signal_connect_data(entry ? box : buffer, "changed", save, 0, 0, 0);
    gtk_widget_show_all(win);
    g_timeout_add(400, ready, 0);
    g_timeout_add(20, poll, 0);
    gtk_main();
    return 0;
}
