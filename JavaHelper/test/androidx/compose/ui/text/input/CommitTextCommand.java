package androidx.compose.ui.text.input;

/** Bản giả cho bài thử (xem ComposeTest). */
public final class CommitTextCommand implements EditCommand {
    public final String text;
    public final int newCursorPosition;

    public CommitTextCommand(String text, int newCursorPosition) {
        this.text = text;
        this.newCursorPosition = newCursorPosition;
    }
}
