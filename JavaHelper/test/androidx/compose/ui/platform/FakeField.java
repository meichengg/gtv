package androidx.compose.ui.platform;

import androidx.compose.ui.text.input.CommitTextCommand;
import androidx.compose.ui.text.input.EditCommand;
import androidx.compose.ui.text.input.SetSelectionCommand;
import androidx.compose.ui.text.input.TextEditingScope;
import androidx.compose.ui.text.input.TextFieldValue;
import java.awt.Rectangle;
import java.awt.event.InputMethodEvent;
import java.awt.event.InputMethodListener;
import java.awt.event.KeyEvent;
import java.awt.event.KeyListener;
import java.awt.font.TextHitInfo;
import java.awt.im.InputMethodRequests;
import java.text.AttributedCharacterIterator;
import java.text.AttributedString;
import java.util.List;
import javax.swing.JComponent;
import kotlin.Unit;
import kotlin.jvm.functions.Function1;

/**
 * Bản giả của mặt vẽ Compose, đủ để thử trợ thủ: một thành phần AWT, và bốn dáng phiên nhập liệu mà các bản Compose từ 1.3 tới 1.13 giao
 * cho AWT (tên lớp, tên trường và tên hàm đọc từ chính các bản ấy). Ô thật được thử bằng `tools/lab/ComposeField.java`.
 */
@SuppressWarnings("serial")
public final class FakeField extends JComponent implements InputMethodListener {
    public final StringBuilder text = new StringBuilder();
    public int start;
    public int end;
    /** Ô đời cũ: văn bản AWT đọc được là bản của lần vẽ trước. */
    private TextFieldValue drawn;
    private InputMethodRequests session;
    /** Số lần ô vẽ lại vì bị sửa. */
    public int edits;

    public FakeField() { addInputMethodListener(this); }

    @Override public InputMethodRequests getInputMethodRequests() { return session; }

    public void focus(String shape) {
        switch (shape) {
        case "old": session = new DesktopTextInputService().methodRequestsForInput(new DesktopTextInputService.CurrentInput(this)); break;
        case "adapter": session = new InputMethodSession(this, true); break;
        case "scope": session = new InputMethodRequestsImpl(this); break;
        case "session": session = new InputMethodSession(this, false); break;
        case "unknown": session = new Unknown(this); break;
        default: session = null;
        }
    }

    public void type(String s) {
        text.replace(start, end, s);
        start += s.length();
        end = start;
    }

    /** Lần vẽ: phần cho AWT đọc theo kịp văn bản. */
    public void draw() { drawn = live(); }

    TextFieldValue live() { return new TextFieldValue(text.toString(), start); }

    void show(TextFieldValue value) { drawn = value; }

    /** Người dùng gõ một phím: ô xử lý nó trong lúc AWT giao phím, rồi tới những người nghe phím sau nó. */
    public void key(char c) {
        type(String.valueOf(c));
        KeyEvent e = new KeyEvent(this, KeyEvent.KEY_TYPED, 0, 0, KeyEvent.VK_UNDEFINED, c);
        for (KeyListener l : getKeyListeners()) l.keyTyped(e);
    }

    public boolean flag() { return ((Requests) session).flag(); }

    void run(List<? extends EditCommand> commands) {
        edits++;
        for (EditCommand c : commands) {
            if (c instanceof SetSelectionCommand) {
                start = Math.min(((SetSelectionCommand) c).start, text.length());
                end = Math.min(((SetSelectionCommand) c).end, text.length());
            } else {
                type(((CommitTextCommand) c).text);
            }
        }
    }

    void run(Function1<? super TextEditingScope, Unit> block) {
        edits++;
        block.invoke(new TextEditingScope() {
            @Override public void deleteSurroundingTextInCodePoints(int before, int after) {
                text.delete(end, end + after);
                text.delete(start - before, start);
                start -= before;
                end = start;
            }

            @Override public void commitText(CharSequence s, int newCursorPosition) { type(s.toString()); }
        });
    }

    /** Chữ bộ gõ chốt theo đường thường của AWT, như Compose xử lý nó. */
    @Override public void inputMethodTextChanged(InputMethodEvent e) {
        if (e.isConsumed() || session == null) return;
        StringBuilder b = new StringBuilder();
        AttributedCharacterIterator it = e.getText();
        for (char c = it.first(); b.length() < e.getCommittedCharacterCount(); c = it.next()) b.append(c);
        if (((Requests) session).flag() && start > 0) start--;
        ((Requests) session).set(false);
        type(b.toString());
        e.consume();
    }

    @Override public void caretPositionChanged(InputMethodEvent e) {}

    /** Phần chung của ba dáng: đọc văn bản, và dấu "xoá ký tự trước" của Compose. */
    abstract static class Requests implements InputMethodRequests {
        final FakeField field;
        final boolean late;

        Requests(FakeField field, boolean late) {
            this.field = field;
            this.late = late;
            field.draw();
        }

        abstract boolean flag();
        abstract void set(boolean flag);

        private String shown() { return late ? field.drawn.text : field.text.toString(); }

        @Override public TextHitInfo getLocationOffset(int x, int y) { return null; }
        @Override public Rectangle getTextLocation(TextHitInfo offset) { return new Rectangle(); }
        @Override public int getInsertPositionOffset() { return late ? field.drawn.caret : field.start; }
        @Override public int getCommittedTextLength() { return shown().length(); }
        @Override public AttributedCharacterIterator cancelLatestCommittedText(AttributedCharacterIterator.Attribute[] a) { return null; }

        @Override public AttributedCharacterIterator getCommittedText(int from, int to, AttributedCharacterIterator.Attribute[] a) {
            return new AttributedString(shown().substring(from, to)).getIterator();
        }

        @Override public AttributedCharacterIterator getSelectedText(AttributedCharacterIterator.Attribute[] a) {
            set(true);          // (Compose: một phím còn đang nhấn lúc có ai hỏi)
            return new AttributedString("").getIterator();
        }
    }

    /** Một dáng trợ thủ không biết: phải soạn từng từ như cũ. */
    static final class Unknown extends Requests {
        private boolean needToDeletePreviousChar;

        Unknown(FakeField field) { super(field, false); }

        @Override boolean flag() { return needToDeletePreviousChar; }
        @Override void set(boolean flag) { needToDeletePreviousChar = flag; }
    }
}
