package androidx.compose.ui.platform;

import androidx.compose.foundation.text.TextFieldDelegate;
import androidx.compose.ui.text.input.EditCommand;
import androidx.compose.ui.text.input.EditProcessor;
import androidx.compose.ui.text.input.TextFieldValue;
import java.util.List;
import kotlin.Unit;
import kotlin.jvm.functions.Function1;

/** Bản giả của Compose từ 1.9 (xem {@link FakeField}): ô đời mới, hay ô đời cũ đi qua lớp chuyển (`legacy`). */
final class InputMethodSession extends FakeField.Requests {
    private final PlatformRequest request;
    private boolean needToDeletePreviousChar;

    InputMethodSession(FakeField field, boolean legacy) {
        super(field, legacy);
        this.request = new PlatformRequest(field, legacy);
    }

    PlatformRequest request() { return request; }

    @Override boolean flag() { return needToDeletePreviousChar; }
    @Override void set(boolean flag) { needToDeletePreviousChar = flag; }

    static final class PlatformRequest {
        private final Object state;
        private final Function1<List<? extends EditCommand>, Unit> onEditCommand;

        PlatformRequest(FakeField field, boolean legacy) {
            this.state = legacy ? new LegacyState(new Adapter(field)) : new Object();
            // Ô đời mới: `EditProcessor` ở đây chỉ là chỗ tính nháp, đọc nó là đọc văn bản cũ.
            EditProcessor scratch = new EditProcessor(() -> new TextFieldValue("nháp", 0));
            this.onEditCommand = legacy ? TextFieldDelegate.commands(new EditProcessor(field::live), field::run) : commands -> {
                if (scratch.toTextFieldValue() != null) field.run(commands);
                return Unit.INSTANCE;
            };
        }

        public Object getState() { return state; }

        public Function1<List<? extends EditCommand>, Unit> getOnEditCommand() { return onEditCommand; }
    }

    static final class LegacyState {
        final Adapter this$0;

        LegacyState(Adapter adapter) { this$0 = adapter; }
    }

    static final class Adapter {
        private final FakeField field;

        Adapter(FakeField field) { this.field = field; }

        public void updateState(TextFieldValue old, TextFieldValue now) { field.show(now); }
    }
}
