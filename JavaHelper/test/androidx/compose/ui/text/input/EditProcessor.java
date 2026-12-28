package androidx.compose.ui.text.input;

import java.util.function.Supplier;

/** Bản giả cho bài thử (xem ComposeTest): bản văn bản sống của ô. */
public final class EditProcessor {
    private final Supplier<TextFieldValue> live;

    public EditProcessor(Supplier<TextFieldValue> live) { this.live = live; }

    public TextFieldValue toTextFieldValue() { return live.get(); }
}
