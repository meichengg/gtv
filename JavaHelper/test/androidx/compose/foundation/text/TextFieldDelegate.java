package androidx.compose.foundation.text;

import androidx.compose.ui.text.input.EditCommand;
import androidx.compose.ui.text.input.EditProcessor;
import java.util.List;
import java.util.function.Consumer;
import kotlin.Unit;
import kotlin.jvm.functions.Function1;

/** Bản giả cho bài thử (xem ComposeTest): hàm nhận lệnh sửa của ô đời cũ, nắm bản văn bản sống. */
public final class TextFieldDelegate {
    private TextFieldDelegate() {}

    public static Function1<List<? extends EditCommand>, Unit> commands(EditProcessor processor, Consumer<List<? extends EditCommand>> run) {
        return commands -> {
            if (processor.toTextFieldValue() != null) run.accept(commands);
            return Unit.INSTANCE;
        };
    }
}
