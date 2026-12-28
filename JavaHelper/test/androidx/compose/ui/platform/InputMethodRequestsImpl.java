package androidx.compose.ui.platform;

import androidx.compose.ui.text.input.TextEditingScope;
import kotlin.Unit;
import kotlin.jvm.functions.Function1;

/** Bản giả của ô đời mới ở Compose 1.8: chỉ có `editText` (xem {@link FakeField}). */
final class InputMethodRequestsImpl extends FakeField.Requests {
    private final Function1<Function1<? super TextEditingScope, Unit>, Unit> editText;
    private boolean needToDeletePreviousChar;

    InputMethodRequestsImpl(FakeField field) {
        super(field, false);
        this.editText = block -> {
            field.run(block);
            return Unit.INSTANCE;
        };
    }

    Function1<Function1<? super TextEditingScope, Unit>, Unit> editor() { return editText; }

    @Override boolean flag() { return needToDeletePreviousChar; }
    @Override void set(boolean flag) { needToDeletePreviousChar = flag; }
}
