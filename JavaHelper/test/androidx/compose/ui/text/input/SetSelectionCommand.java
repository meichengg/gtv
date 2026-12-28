package androidx.compose.ui.text.input;

/** Bản giả cho bài thử (xem ComposeTest). */
public final class SetSelectionCommand implements EditCommand {
    public final int start;
    public final int end;

    public SetSelectionCommand(int start, int end) {
        this.start = start;
        this.end = end;
    }
}
