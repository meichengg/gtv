package androidx.compose.ui.text.input;

/** Bản giả cho bài thử (xem ComposeTest). */
public final class TextFieldValue {
    public final String text;
    public final int caret;

    public TextFieldValue(String text, int caret) {
        this.text = text;
        this.caret = caret;
    }
}
