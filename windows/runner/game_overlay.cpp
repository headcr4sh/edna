#include "game_overlay.h"

#include <cwchar>

namespace {

constexpr wchar_t kGameTitle[] = L"Elite - Dangerous (CLIENT)";
constexpr wchar_t kOverlayClass[] = L"EDNA.GameOverlay";

LRESULT CALLBACK WindowProc(HWND window, UINT message, WPARAM wparam,
                            LPARAM lparam) {
  if (message == WM_MOUSEACTIVATE) return MA_NOACTIVATE;
  return DefWindowProcW(window, message, wparam, lparam);
}

HWND CreateOverlay(HWND owner) {
  const HINSTANCE instance = GetModuleHandleW(nullptr);
  WNDCLASSW definition{};
  definition.lpfnWndProc = WindowProc;
  definition.hInstance = instance;
  definition.lpszClassName = kOverlayClass;
  if (!RegisterClassW(&definition) &&
      GetLastError() != ERROR_CLASS_ALREADY_EXISTS) {
    return nullptr;
  }
  return CreateWindowExW(
      WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW,
      kOverlayClass, L"E.D.N.A. Overlay", WS_POPUP, 0, 0, 0, 0, owner, nullptr,
      instance, nullptr);
}

HWND FindEliteWindow() {
  HWND window = FindWindowW(nullptr, kGameTitle);
  wchar_t title[64];
  return window && GetWindowTextW(window, title, ARRAYSIZE(title)) > 0 &&
                 std::wcscmp(title, kGameTitle) == 0
             ? window
             : nullptr;
}

}  // namespace

GameOverlay::GameOverlay(HWND flutter_host)
    : flutter_host_(flutter_host), surface_(CreateCompatibleDC(nullptr)) {}

bool GameOverlay::GameHasFocus() {
  const HWND game = FindEliteWindow();
  return game && GetForegroundWindow() == game;
}

void GameOverlay::FocusGame() {
  const HWND game = FindEliteWindow();
  if (game) SetForegroundWindow(game);
}

GameOverlay::~GameOverlay() {
  if (overlay_ && IsWindow(overlay_)) DestroyWindow(overlay_);
  ReleaseBitmap();
  if (surface_) DeleteDC(surface_);
}

void GameOverlay::ReleaseBitmap() {
  if (!bitmap_) return;
  SelectObject(surface_, original_bitmap_);
  DeleteObject(bitmap_);
  bitmap_ = nullptr;
  pixels_ = nullptr;
  has_frame_ = false;
}

void GameOverlay::Update() {
  const HWND game = FindEliteWindow();
  const bool valid_overlay = overlay_ && IsWindow(overlay_);
  const bool target_changed = game != game_ || !valid_overlay;
  if (target_changed) {
    if (valid_overlay) DestroyWindow(overlay_);
    game_ = game;
    overlay_ = game ? CreateOverlay(game) : nullptr;
  }
  if (!overlay_) return;

  RECT bounds;
  POINT origin{};
  if (!IsWindowVisible(game) || IsIconic(game) ||
      !GetClientRect(game, &bounds) || !ClientToScreen(game, &origin) ||
      bounds.right <= 0 || bounds.bottom <= 0) {
    ShowWindow(overlay_, SW_HIDE);
    return;
  }

  const int width = bounds.right;
  const int height = bounds.bottom;
  OffsetRect(&bounds, origin.x, origin.y);
  if (!target_changed && EqualRect(&bounds_, &bounds) &&
      IsWindowVisible(overlay_)) return;
  bounds_ = bounds;

  // Flutter lays out a normal view of the same size, with a window kept
  // outside the desktop so only the click-through presenter is visible.
  RECT host;
  GetClientRect(flutter_host_, &host);
  if (host.right != width || host.bottom != height) {
    ShowWindow(overlay_, SW_HIDE);
    const int left = GetSystemMetrics(SM_XVIRTUALSCREEN) - width - 32;
    const int top = GetSystemMetrics(SM_YVIRTUALSCREEN) - height - 32;
    SetWindowPos(flutter_host_, nullptr, left, top, width, height,
                 SWP_NOZORDER | SWP_NOACTIVATE);
  }
  ShowFrame();
}

void GameOverlay::Present(int width, int height,
                          const std::vector<uint8_t>& rgba) {
  if (!surface_ || width <= 0 || height <= 0 ||
      rgba.size() % 4 != 0 ||
      rgba.size() / 4 != static_cast<size_t>(width) * height) return;
  if (!bitmap_ || width != width_ || height != height_) {
    ReleaseBitmap();
    BITMAPINFO info{};
    info.bmiHeader.biSize = sizeof(info.bmiHeader);
    info.bmiHeader.biWidth = width;
    info.bmiHeader.biHeight = -height;
    info.bmiHeader.biPlanes = 1;
    info.bmiHeader.biBitCount = 32;
    info.bmiHeader.biCompression = BI_RGB;
    void* pixels = nullptr;
    bitmap_ = CreateDIBSection(surface_, &info, DIB_RGB_COLORS, &pixels,
                               nullptr, 0);
    if (!bitmap_) return;
    original_bitmap_ = SelectObject(surface_, bitmap_);
    pixels_ = static_cast<uint8_t*>(pixels);
    width_ = width;
    height_ = height;
  }

  // UpdateLayeredWindow expects premultiplied BGRA, Flutter supplies RGBA.
  for (size_t i = 0; i < rgba.size(); i += 4) {
    pixels_[i] = rgba[i + 2];
    pixels_[i + 1] = rgba[i + 1];
    pixels_[i + 2] = rgba[i];
    pixels_[i + 3] = rgba[i + 3];
  }
  has_frame_ = true;
  ShowFrame();
}

void GameOverlay::ShowFrame() {
  if (!has_frame_ || !overlay_ || !IsWindowVisible(game_) || IsIconic(game_) ||
      width_ != bounds_.right - bounds_.left ||
      height_ != bounds_.bottom - bounds_.top) return;
  POINT position{bounds_.left, bounds_.top};
  POINT source{};
  SIZE size{width_, height_};
  BLENDFUNCTION blend{AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
  if (UpdateLayeredWindow(overlay_, nullptr, &position, &size, surface_,
                          &source, 0, &blend, ULW_ALPHA) &&
      !IsWindowVisible(overlay_)) {
    ShowWindow(overlay_, SW_SHOWNOACTIVATE);
  }
}
