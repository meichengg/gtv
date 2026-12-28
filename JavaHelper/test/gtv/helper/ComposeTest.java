package gtv.helper;

import androidx.compose.ui.platform.FakeField;
import java.awt.event.InputMethodEvent;
import java.awt.font.TextHitInfo;
import java.awt.im.InputMethodRequests;
import java.beans.PropertyChangeEvent;
import java.text.AttributedString;

/** Bài thử ô chữ Compose Desktop trên bản giả của bốn dáng phiên nhập liệu (`FakeField`); ô thật: `tools/lab/ComposeField.java`. */
final class ComposeTest {
    private ComposeTest() {}

    private static void send(Bridge bridge, FakeField f, String s) {
        TextHitInfo caret = TextHitInfo.afterOffset(s.length() - 1);
        InputMethodEvent e = new InputMethodEvent(f, InputMethodEvent.INPUT_METHOD_TEXT_CHANGED, new AttributedString(s).getIterator(), s.length(), caret, caret);
        bridge.eventDispatched(e);
        f.dispatchEvent(e);
    }

    private static String wire(int location, int length, String text) {
        return "\u007f" + (location < 0 ? "" : Integer.toString(location)) + "\u007f" + length + "\u007f" + text;
    }

    static void run(Bridge bridge) {
        for (String shape : new String[] {"old", "adapter", "scope", "session"}) {
            String name = "Compose " + shape + ": ";
            FakeField f = new FakeField();
            HelperTest.check(name + "không ô nào nhận chữ thì phím đi thẳng", Bridge.kind(f), 'N');
            f.focus(shape);
            HelperTest.check(name + "ô đang nhận chữ thì gõ thẳng", Bridge.kind(f), 'D');
            // "d9a38ng": d thô, 9 → đ, a thô, 3 → ẳ (gõ theo thứ tự ấy), n g thô.
            f.type("xin d");
            f.draw();
            send(bridge, f, wire(4, 1, "đ"));
            f.type("a");                          // ô đời cũ chưa vẽ lại: nó còn báo "xin d"
            send(bridge, f, wire(5, 1, "ẳ"));
            f.type("ng");
            HelperTest.check(name + "thay chữ ngay trước con trỏ", f.text + "|" + f.start, "xin đẳng|8");
            HelperTest.check(name + "mỗi lần sửa là một lần gọi", f.edits, 2);
            f.draw();
            send(bridge, f, wire(6, 2, ""));
            HelperTest.check(name + "xoá chữ", f.text + "|" + f.start, "xin đẳ|6");
            f.draw();
            send(bridge, f, wire(-1, 0, "ạ"));
            HelperTest.check(name + "chèn tại con trỏ", f.text + "|" + f.start, "xin đẳạ|7");
            // Giữa văn bản, sau một ký tự ngoài mặt phẳng cơ bản.
            f.text.setLength(0);
            f.start = f.end = 0;
            f.type("a😀cu xong");
            f.start = f.end = 5;
            f.draw();
            send(bridge, f, wire(4, 1, "ụ"));
            HelperTest.check(name + "giữa câu, sau biểu tượng cảm xúc", f.text + "|" + f.start, "a😀cụ xong|5");
            // Bộ gõ hỏi vùng chọn lúc một phím còn đang nhấn: chữ của nguồn khác chèn sau đó không được nuốt mất ký tự trước con trỏ.
            f.draw();
            f.getInputMethodRequests().getSelectedText(null);
            HelperTest.check(name + "(Compose đang định xoá một chữ)", f.flag(), true);
            send(bridge, f, wire(4, 1, "ủ"));
            send(bridge, f, "👍");
            HelperTest.check(name + "biểu tượng cảm xúc chèn sau đó không xoá chữ nào", f.text, "a😀củ👍 xong");
        }
        // Phím dồn, trang chưa vẽ lại lần nào: sau mỗi phím, phần cho bộ gõ đọc phải là văn bản đang có.
        for (String shape : new String[] {"old", "adapter", "session"}) {
            FakeField f = new FakeField();
            f.focus(shape);
            bridge.propertyChange(new PropertyChangeEvent(f, "permanentFocusOwner", null, f));
            f.key('c');
            f.key('u');
            InputMethodRequests r = f.getInputMethodRequests();
            HelperTest.check("Compose " + shape + ": phím dồn, độ dài", r.getCommittedTextLength(), 2);
            HelperTest.check("Compose " + shape + ": phím dồn, con trỏ", r.getInsertPositionOffset(), 2);
            bridge.propertyChange(new PropertyChangeEvent(f, "permanentFocusOwner", f, null));
            HelperTest.check("Compose " + shape + ": rời cửa sổ thì thôi nghe phím", f.getKeyListeners().length, 0);
        }
        FakeField f = new FakeField();
        f.focus("unknown");
        HelperTest.check("Compose lạ: soạn từng từ như cũ", Bridge.kind(f), 'C');
        f.type("ca");
        send(bridge, f, "\u007fhỏng");
        HelperTest.check("Compose: phần đầu hỏng không bao giờ thành chữ", f.text, "ca");
    }
}
