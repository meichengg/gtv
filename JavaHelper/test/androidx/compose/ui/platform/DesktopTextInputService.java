package androidx.compose.ui.platform;

import androidx.compose.foundation.text.TextFieldDelegate;
import androidx.compose.ui.text.input.EditCommand;
import androidx.compose.ui.text.input.EditProcessor;
import androidx.compose.ui.text.input.TextFieldValue;
import java.util.List;
import kotlin.Unit;
import kotlin.jvm.functions.Function1;

/** Bản giả của Compose tới 1.7, và của ô đời cũ ở 1.8 (xem {@link FakeField}). */
public final class DesktopTextInputService {
    private boolean needToDeletePreviousChar;

    static final class CurrentInput {
        private final FakeField field;
        private final Function1<List<? extends EditCommand>, Unit> onEditCommand;

        CurrentInput(FakeField field) {
            this.field = field;
            this.onEditCommand = TextFieldDelegate.commands(new EditProcessor(field::live), field::run);
        }

        public Function1<List<? extends EditCommand>, Unit> getOnEditCommand() { return onEditCommand; }

        public void setValue(TextFieldValue value) { field.show(value); }
    }

    FakeField.Requests methodRequestsForInput(CurrentInput input) { return new Request(this, input); }

    static final class Request extends FakeField.Requests {
        final CurrentInput $input;
        final DesktopTextInputService this$0;

        Request(DesktopTextInputService service, CurrentInput input) {
            super(input.field, true);
            this$0 = service;
            $input = input;
        }

        @Override boolean flag() { return this$0.needToDeletePreviousChar; }
        @Override void set(boolean flag) { this$0.needToDeletePreviousChar = flag; }
    }
}
