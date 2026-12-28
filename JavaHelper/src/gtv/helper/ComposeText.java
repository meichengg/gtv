package gtv.helper;

import java.awt.Component;
import java.awt.im.InputMethodRequests;
import java.lang.reflect.Field;
import java.lang.reflect.InvocationHandler;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.text.AttributedCharacterIterator;
import java.text.CharacterIterator;
import java.util.Arrays;

/**
 * Ô chữ của ứng dụng Compose Desktop (AB Download Manager, JetBrains Toolbox…).
 *
 * <p>Compose tự vẽ mọi ô trong một thành phần AWT. AWT — kể cả bản của JetBrains Runtime, vốn biết chọn vùng cần thay — chỉ chọn
 * được trong ô Swing, nên vùng cần thay của bộ gõ không bao giờ tới ô của Compose. Nhưng khi một ô nhận chữ, Compose giao cho AWT
 * một {@link InputMethodRequests} nối thẳng tới ô ấy, và trong đó có đúng cái hàm Compose dùng để chèn chữ của bộ gõ:
 * <ul>
 * <li>{@code onEditCommand}: nhận một dãy lệnh sửa (Compose 1.0 tới nay). "Chọn đoạn ấy", "chốt chữ này" trong MỘT lần gọi: ô
 *     vẽ lại một lần, hoàn tác một lần;</li>
 * <li>{@code editText}: nhận một khối lệnh chạy trên ô (từ 1.8). Chỉ dùng khi không có hàm trên.</li>
 * </ul>
 * Vị trí là vị trí tuyệt đối trong văn bản, nên ô đời cũ — chỉ báo văn bản mới sau lần vẽ kế tiếp — cũng được sửa đúng chỗ.
 *
 * <p>Không lớp nào của Compose được nhắc tới bằng kiểu lúc dịch: ứng dụng không dùng Compose không có chúng, và bản Compose sau
 * này có thể đổi tên. Không tìm thấy thứ cần tìm thì thôi: bộ gõ soạn từng từ như khi không có trợ thủ.
 */
final class ComposeText {
    private static final String INPUT = "androidx.compose.ui.text.input.";

    private ComposeText() {}

    /** Thành phần AWT này là mặt vẽ của Compose. */
    static boolean hosts(Object c) {
        for (Class<?> k = c == null ? null : c.getClass(); k != null; k = k.getSuperclass()) {
            if (k.getName().startsWith("androidx.compose.ui.") || k.getName().startsWith("org.jetbrains.skiko.")) return true;
        }
        return false;
    }

    /**
     * Phiên nhập liệu của ô đang nhận chữ trong cửa sổ Compose: mỗi lần một ô nhận chữ là một đối tượng mới. null: không ô nào
     * (phím là lệnh của ứng dụng), hay không phải Compose.
     */
    static InputMethodRequests session(Object c) {
        InputMethodRequests r = c instanceof Component ? ((Component) c).getInputMethodRequests() : null;
        return r != null && r.getClass().getName().startsWith("androidx.compose.ui.") ? r : null;
    }

    /** Ô ấy có chỗ để sửa chữ thẳng không. */
    static boolean editable(InputMethodRequests session) {
        return function(session, "onEditCommand") != null || function(session, "editText") != null;
    }

    /** Thay chữ trong ô. false: không sửa được (và chưa đụng gì tới ô). */
    static boolean apply(InputMethodRequests session, Wire.Edit edit) {
        try {
            forgetPressAndHold(session);
            Object commands = function(session, "onEditCommand");
            if (commands != null) {
                ClassLoader loader = commands.getClass().getClassLoader();
                Object text = make(loader, "CommitTextCommand", new Class<?>[] {String.class, int.class}, edit.text, 1);
                Object[] list = edit.location < 0 ? new Object[] {text} : new Object[] {
                    make(loader, "SetSelectionCommand", new Class<?>[] {int.class, int.class}, edit.location, edit.location + edit.length), text};
                call(commands, commands.getClass(), "invoke", new Class<?>[] {Object.class}, Arrays.asList(list));
                return true;
            }
            Object block = function(session, "editText");
            if (block == null) return false;
            ClassLoader loader = block.getClass().getClassLoader();
            Class<?> scopeType = Class.forName(INPUT + "TextEditingScope", true, loader);
            Object unit = Class.forName("kotlin.Unit", true, loader).getField("INSTANCE").get(null);
            // Ở các bản chỉ có `editText`, ô luôn trả lời theo trạng thái thật: tính được số ký tự nằm trước con trỏ.
            int caret = session.getInsertPositionOffset();
            int before = edit.location < 0 ? 0 : codePoints(session, edit.location, caret);
            int after = edit.location < 0 ? 0 : codePoints(session, caret, edit.location + edit.length);
            InvocationHandler run = (self, method, args) -> {
                switch (method.getName()) {
                case "invoke":
                    if (before + after > 0) call(args[0], scopeType, "deleteSurroundingTextInCodePoints", new Class<?>[] {int.class, int.class}, before, after);
                    call(args[0], scopeType, "commitText", new Class<?>[] {CharSequence.class, int.class}, edit.text, 1);
                    return unit;
                case "equals": return self == args[0];
                case "hashCode": return System.identityHashCode(self);
                default: return "GTV";
                }
            };
            Object lambda = Proxy.newProxyInstance(loader, new Class<?>[] {Class.forName("kotlin.jvm.functions.Function1", true, loader)}, run);
            call(block, block.getClass(), "invoke", new Class<?>[] {Object.class}, lambda);
            return true;
        } catch (ReflectiveOperationException | RuntimeException e) {
            return false;
        }
    }

    /**
     * Ô đời cũ ({@code BasicTextField(value, onValueChange)}, tức hầu hết ô đang có) nhận phím gõ vào bản văn bản sống của nó ngay, nhưng
     * phần cho bộ gõ đọc thì tới lần vẽ kế tiếp mới theo kịp: phím dồn lại (máy khựng rồi chạy tiếp) là bộ gõ đọc phải văn bản thiếu chữ vừa
     * gõ, và coi từ ấy đã đứt. Gọi sau mỗi phím: đưa bản sống cho phần ấy, bằng chính hàm mà lần vẽ kế tiếp sẽ gọi.
     */
    static void catchUp(InputMethodRequests session) {
        try {
            Object commands = function(session, "onEditCommand");
            // (Ô đời mới cũng có một `EditProcessor` ở hàm này, nhưng chỉ là chỗ tính nháp: văn bản nó báo vốn đã là bản sống.)
            if (commands == null || !commands.getClass().getName().startsWith("androidx.compose.foundation.text.TextFieldDelegate")) return;
            Object processor = null;
            for (Field f : commands.getClass().getDeclaredFields()) {
                if (!f.getType().getName().equals(INPUT + "EditProcessor")) continue;
                f.setAccessible(true);
                processor = f.get(commands);
            }
            if (processor == null) return;
            Object live = call(processor, processor.getClass(), "toTextFieldValue", new Class<?>[0]);
            Object input = held(session, "$input");
            if (input != null) {                                             // Compose tới 1.8
                call(input, input.getClass(), "setValue", new Class<?>[] {live.getClass()}, live);
                return;
            }
            Object request = held(session, "request");                       // từ 1.9
            Object state = request == null ? null : get(request, "getState");
            Object adapter = state == null ? null : held(state, "this$0");
            if (adapter != null) call(adapter, adapter.getClass(), "updateState", new Class<?>[] {live.getClass(), live.getClass()}, live, live);
        } catch (ReflectiveOperationException | RuntimeException e) {
            // bỏ qua: như khi chưa vẽ lại
        }
    }

    /**
     * Compose tự xoá ký tự trước con trỏ ở lần chốt chữ kế tiếp nếu lúc một phím còn đang nhấn có ai hỏi vùng chọn — nó coi đó là bảng
     * dấu lúc giữ phím của macOS. Bộ gõ thì hỏi ở mọi phím: gõ đè phím xong mà chèn một biểu tượng cảm xúc là mất một chữ. Bỏ dấu ấy đi.
     */
    static void forgetPressAndHold(InputMethodRequests session) {
        try {
            Object holder = session;
            Field flag = field(holder, "needToDeletePreviousChar");
            if (flag == null) {
                Field outer = field(session, "this$0");
                holder = outer == null ? null : outer.get(session);
                flag = holder == null ? null : field(holder, "needToDeletePreviousChar");
            }
            if (flag != null && flag.getType() == boolean.class && flag.getBoolean(holder)) flag.setBoolean(holder, false);
        } catch (ReflectiveOperationException | RuntimeException e) {
            // bỏ qua: như khi không có trợ thủ
        }
    }

    /** Hàm Kotlin (một tham số) mang tên ấy: của chính phiên nhập liệu, hay của thứ nó đang giữ (yêu cầu của ô). */
    private static Object function(InputMethodRequests session, String name) {
        try {
            Field own = field(session, name);
            if (own != null && isFunction(own.get(session))) return own.get(session);
            String getter = "get" + Character.toUpperCase(name.charAt(0)) + name.substring(1);
            for (String holder : new String[] {"request", "$input"}) {
                Object held = held(session, holder);
                Object value = held == null ? null : get(held, getter);
                if (isFunction(value)) return value;
            }
        } catch (ReflectiveOperationException | RuntimeException e) {
            // không có: soạn từng từ
        }
        return null;
    }

    private static Object held(Object o, String name) throws ReflectiveOperationException {
        Field f = field(o, name);
        return f == null ? null : f.get(o);
    }

    private static Object get(Object o, String getter) throws ReflectiveOperationException {
        for (Method m : o.getClass().getMethods()) {
            if (!m.getName().equals(getter) || m.getParameterCount() != 0) continue;
            m.setAccessible(true);
            return m.invoke(o);
        }
        return null;
    }

    private static boolean isFunction(Object o) {
        if (o == null) return false;
        try {
            return Class.forName("kotlin.jvm.functions.Function1", false, o.getClass().getClassLoader()).isInstance(o);
        } catch (ClassNotFoundException e) {
            return false;
        }
    }

    private static Field field(Object o, String name) {
        try {
            Field f = o.getClass().getDeclaredField(name);
            f.setAccessible(true);
            return f;
        } catch (NoSuchFieldException e) {
            return null;
        }
    }

    private static Object make(ClassLoader loader, String type, Class<?>[] types, Object... args) throws ReflectiveOperationException {
        return Class.forName(INPUT + type, true, loader).getConstructor(types).newInstance(args);
    }

    private static Object call(Object target, Class<?> type, String name, Class<?>[] types, Object... args) throws ReflectiveOperationException {
        Method m = type.getMethod(name, types);
        m.setAccessible(true);
        return m.invoke(target, args);
    }

    private static int codePoints(InputMethodRequests session, int from, int to) {
        if (from >= to) return 0;
        AttributedCharacterIterator it = session.getCommittedText(from, to, null);
        StringBuilder b = new StringBuilder();
        for (char c = it.first(); c != CharacterIterator.DONE; c = it.next()) b.append(c);
        return b.codePointCount(0, b.length());
    }
}
