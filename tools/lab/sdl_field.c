// Ô chữ tối thiểu của một ứng dụng SDL 2 / SDL 3 (-DUSE_SDL3), cho IME Lab.
//   sdl_field <file>: ghi nội dung ô ra <file> mỗi khi đổi; <file>.ready khi cửa sổ đã nhận phím; có <file>.clear thì xoá ô.
// Làm như các ứng dụng SDL vẫn làm: chữ tới qua SDL_TEXTINPUT; đang soạn (SDL_TEXTEDITING khác rỗng) thì bỏ qua ⌫ / ⏎ — đó là phím
// của bộ gõ. SDL 2 bỏ qua vùng cần thay của insertText và không cho bộ gõ đọc chữ: chỉ gõ được bằng cách soạn từ. SDL 3 đổi lần chèn có vùng thay thành một phím ⌫ rồi chữ.
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#ifdef USE_SDL3
#include <SDL3/SDL.h>
#define TEXT_INPUT SDL_EVENT_TEXT_INPUT
#define TEXT_EDITING SDL_EVENT_TEXT_EDITING
#define KEY_DOWN SDL_EVENT_KEY_DOWN
#define QUIT SDL_EVENT_QUIT
#define KEY(e) ((e).key.key)
#else
#include <SDL.h>
#define TEXT_INPUT SDL_TEXTINPUT
#define TEXT_EDITING SDL_TEXTEDITING
#define KEY_DOWN SDL_KEYDOWN
#define QUIT SDL_QUIT
#define KEY(e) ((e).key.keysym.sym)
#endif

static char text[8192];
static size_t caret;            // chỗ con trỏ (byte)
static const char *out;

static void save(void) {
    char tmp[1200];
    snprintf(tmp, sizeof tmp, "%s.tmp", out);
    FILE *f = fopen(tmp, "w");
    if (!f) return;
    fputs(text, f);
    fclose(f);
    rename(tmp, out);
}

static size_t before(size_t n) {
    while (n > 0 && ((unsigned char)text[n - 1] & 0xC0) == 0x80) n--;
    return n > 0 ? n - 1 : 0;
}
static size_t after(size_t n) {
    if (text[n]) n++;
    while (((unsigned char)text[n] & 0xC0) == 0x80) n++;
    return n;
}
static void backspace(void) {
    size_t n = before(caret);
    memmove(text + n, text + caret, strlen(text + caret) + 1);
    caret = n;
}
static void put(const char *s) {
    size_t n = strlen(s);
    if (strlen(text) + n + 1 > sizeof text) return;
    memmove(text + caret + n, text + caret, strlen(text + caret) + 1);
    memcpy(text + caret, s, n);
    caret += n;
}

int main(int argc, char **argv) {
    if (argc < 2) return 2;
    out = argv[1];
    char ready[1200], clear[1200];
    snprintf(ready, sizeof ready, "%s.ready", out);
    snprintf(clear, sizeof clear, "%s.clear", out);
#ifdef USE_SDL3
    if (!SDL_Init(SDL_INIT_VIDEO)) return 3;
    SDL_Window *w = SDL_CreateWindow("GTV Lab SDL3", 680, 200, 0);
    SDL_StartTextInput(w);
#else
    if (SDL_Init(SDL_INIT_VIDEO) != 0) return 3;
    SDL_Window *w = SDL_CreateWindow("GTV Lab SDL2", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, 680, 200, 0);
    SDL_StartTextInput();
#endif
    if (!w) return 4;
    SDL_RaiseWindow(w);
    save();
    bool composing = false, told = false;
    for (Uint32 start = (Uint32)SDL_GetTicks();;) {
        SDL_Event e;
        while (SDL_WaitEventTimeout(&e, 15)) {
            if (e.type == QUIT) return 0;
            if (e.type == TEXT_INPUT) {
                composing = false;
                put(e.text.text);
                save();
            } else if (e.type == TEXT_EDITING) {
                composing = e.edit.text[0] != 0;
            } else if (e.type == KEY_DOWN && !composing) {
                if (KEY(e) == SDLK_BACKSPACE) { backspace(); save(); }
                else if (KEY(e) == SDLK_RETURN) { put("\n"); save(); }
                else if (KEY(e) == SDLK_LEFT) caret = before(caret);
                else if (KEY(e) == SDLK_RIGHT) caret = after(caret);
            }
        }
        if (access(clear, F_OK) == 0) { text[0] = 0; caret = 0; save(); unlink(clear); }
        if (!told && (Uint32)SDL_GetTicks() - start > 1200) {
            FILE *f = fopen(ready, "w");
            if (f) { fputs("ready", f); fclose(f); }
            told = true;
        }
    }
}
