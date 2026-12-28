// Ô nhập liệu Compose Desktop cho IME Lab và thử tại máy (chỉ để thử bộ gõ).
//   java -cp <thư viện Compose> ComposeField.java <file> [old|new]: ghi nội dung ô đang thử ra <file> mỗi khi đổi; <file>.ready khi ô đã nhận chữ được.
//   Dòng có "(từ 1.7)" bị bỏ khi dịch với bản Compose cũ hơn (`run.py`, `compose_app`).
//   old: BasicTextField(value, onValueChange) — ô đời cũ, trạng thái đi vòng qua lần vẽ kế tiếp; new: BasicTextField(TextFieldState).
//   Phía trên có một ô thứ hai cùng kiểu: nội dung ghi ra <file>.title. Ghi "title" / "area" / "none" vào <file>.focus để chuyển (hay bỏ) focus bằng chương trình:
//   cả cửa sổ Compose chỉ là một thành phần AWT, nên AWT không hề báo focus đổi.
import androidx.compose.foundation.FocusableKt;
import androidx.compose.foundation.layout.BoxKt;
import androidx.compose.foundation.layout.ColumnKt;
import androidx.compose.foundation.layout.SizeKt;
import androidx.compose.foundation.text.BasicTextFieldKt;
import androidx.compose.foundation.text.input.TextFieldState;                  // (từ 1.7)
import androidx.compose.runtime.Composer;
import androidx.compose.runtime.MutableState;
import androidx.compose.runtime.SnapshotStateKt;
import androidx.compose.ui.Modifier;
import androidx.compose.ui.awt.ComposeWindow;
import androidx.compose.ui.focus.FocusRequester;
import androidx.compose.ui.focus.FocusRequesterModifierKt;
import java.awt.Desktop;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import javax.swing.SwingUtilities;
import kotlin.Unit;
import kotlin.jvm.functions.Function1;

public class ComposeField {
    static void write(Path p, String s) {
        try { Files.write(p, s.getBytes(StandardCharsets.UTF_8)); } catch (Exception e) { e.printStackTrace(); }
    }

    /** Những chỗ Kotlin không cho mã Java gọi thẳng (tên hàm có gạch nối, hàm dựng có tham số mặc định). */
    static TextFieldState newState() {                                          // (từ 1.7) {
        try {
            for (java.lang.reflect.Constructor<?> c : TextFieldState.class.getDeclaredConstructors()) {
                Class<?>[] t = c.getParameterTypes();
                if (t.length == 4 && t[2] == int.class) { c.setAccessible(true); return (TextFieldState) c.newInstance("", 0L, 2, null); }
            }
        } catch (ReflectiveOperationException e) { throw new IllegalStateException(e); }
        throw new IllegalStateException("không có hàm dựng TextFieldState");
    }                                                                           // (từ 1.7) }

    static void take(FocusRequester focus) {
        try {
            for (java.lang.reflect.Method m : FocusRequester.class.getMethods()) {
                if (m.getName().equals("requestFocus") && m.getParameterCount() == 0) { m.invoke(focus); return; }
            }
        } catch (ReflectiveOperationException e) { throw new IllegalStateException(e); }
    }

    /** Một ô chữ, kiểu cũ hay kiểu mới. */
    static final class Field {
        final boolean old;
        final FocusRequester focus = new FocusRequester();
        final MutableState<String> value = SnapshotStateKt.mutableStateOf("", SnapshotStateKt.structuralEqualityPolicy());
        final TextFieldState state = newState();                                // (từ 1.7)
        final Path out;
        String shown = "";

        Field(boolean old, Path out) { this.old = old; this.out = out; }

        String text() {
            if (!old) return state.getText().toString();                        // (từ 1.7)
            return value.getValue();
        }

        /** Mọi tham số khác để mặc định (mặt nạ bit: tham số nào ta không đưa). */
        void draw(Composer c, int slot) {
            Modifier m = FocusRequesterModifierKt.focusRequester(SizeKt.fillMaxWidth(Modifier.Companion, 1f), focus);
            c.startReplaceableGroup(slot);
            if (!old) {                                                         // (từ 1.7) {
                BasicTextFieldKt.BasicTextField(state, m, false, false, null, null, null, null, null, null, null, null, null, null, null, c, 0, 0, 0x7fff & ~0b11);
            }                                                                   // (từ 1.7) }
            if (old) {
                Function1<String, Unit> changed = now -> { value.setValue(now); return Unit.INSTANCE; };
                BasicTextFieldKt.BasicTextField(value.getValue(), changed, m, false, false, null, null, null, false, 0, 0, null, null, null, null, null, c, 0, 0, 0xffff & ~0b111);
            }
            c.endReplaceableGroup();
        }

        void take() { ComposeField.take(focus); }

        void clear() {
            value.setValue("");
            state.edit(b -> { b.replace(0, b.getLength(), ""); return Unit.INSTANCE; });        // (từ 1.7)
        }

        void dump() {
            String now = text();
            if (!now.equals(shown)) { shown = now; write(out, now); }
        }
    }

    /** Luồng sự kiện của Java đứng quá 60 ms: ghi nó đang ở đâu (<file>.khung) — máy chậm hay bộ gõ làm chậm? */
    static void watch(Path log) {
        Thread edt[] = {null};
        SwingUtilities.invokeLater(() -> edt[0] = Thread.currentThread());
        Thread t = new Thread(() -> {
            StringBuilder b = new StringBuilder();
            while (true) {
                long asked = System.nanoTime();
                boolean[] back = {false};
                SwingUtilities.invokeLater(() -> back[0] = true);
                String where = null;
                while (!back[0]) {
                    try { Thread.sleep(4); } catch (InterruptedException e) { return; }
                    long ms = (System.nanoTime() - asked) / 1_000_000;
                    if (where == null && ms > 60 && edt[0] != null) {
                        StringBuilder w = new StringBuilder();
                        int n = 0;
                        for (StackTraceElement e : edt[0].getStackTrace()) if (n++ < 14) w.append("\n      ").append(e);
                        where = w.toString();
                    }
                }
                long ms = (System.nanoTime() - asked) / 1_000_000;
                if (where != null) { b.append(System.currentTimeMillis()).append(" đứng ").append(ms).append(" ms").append(where).append("\n"); write(log, b.toString()); }
                try { Thread.sleep(3); } catch (InterruptedException e) { return; }
            }
        }, "canh");
        t.setDaemon(true);
        t.start();
    }

    public static void main(String[] args) throws Exception {
        String base = args[0];
        boolean old = args.length > 1 && args[1].equals("old");
        Path ready = Paths.get(base + ".ready"), clear = Paths.get(base + ".clear"), focus = Paths.get(base + ".focus");
        SwingUtilities.invokeAndWait(() -> {
            Field title = new Field(old, Paths.get(base + ".title")), area = new Field(old, Paths.get(base));
            FocusRequester none = new FocusRequester();
            ComposeWindow w = new ComposeWindow();
            w.setTitle("GTV Lab Compose");
            w.setSize(520, 220);
            w.setLocation(240, 360);
            w.setDefaultCloseOperation(ComposeWindow.EXIT_ON_CLOSE);
            w.setContent((scope, c, changed) -> {
                ColumnKt.Column(Modifier.Companion, null, null, (column, inner, bits) -> {
                    title.draw(inner, 1);
                    area.draw(inner, 2);
                    // Một chỗ nhận phím mà không nhận chữ (nút, danh sách): phím ở đó là lệnh của ứng dụng.
                    BoxKt.Box(FocusableKt.focusable(FocusRequesterModifierKt.focusRequester(SizeKt.fillMaxWidth(Modifier.Companion, 1f), none), true, null), inner, 0);
                    return Unit.INSTANCE;
                }, c, 0, 0b110);
                return Unit.INSTANCE;
            });
            write(area.out, "");
            write(title.out, "");
            w.setVisible(true);
            w.toFront();
            int[] ticks = {0};
            new javax.swing.Timer(5, e -> {
                title.dump();
                area.dump();
                if (++ticks[0] == 100) { area.take(); }
                if (ticks[0] == 160) write(ready, "ready");
                try {
                    if (Files.deleteIfExists(clear)) {
                        title.clear();
                        area.clear();
                        area.take();
                    }
                    if (Files.exists(focus)) {
                        String which = new String(Files.readAllBytes(focus), StandardCharsets.UTF_8).trim();
                        Files.deleteIfExists(focus);
                        if (which.equals("none")) take(none); else (which.equals("title") ? title : area).take();
                    }
                } catch (Exception ex) { ex.printStackTrace(); }
            }).start();
            try { Desktop.getDesktop().requestForeground(true); } catch (Exception e) { e.printStackTrace(); }
            watch(Paths.get(base + ".khung"));
        });
    }
}
