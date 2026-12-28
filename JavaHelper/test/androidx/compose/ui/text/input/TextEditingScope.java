package androidx.compose.ui.text.input;

/** Bản giả cho bài thử (xem ComposeTest). */
public interface TextEditingScope {
    void deleteSurroundingTextInCodePoints(int before, int after);

    void commitText(CharSequence text, int newCursorPosition);
}
