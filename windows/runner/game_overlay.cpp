#include "game_overlay.h"

#include <algorithm>
#include <cwchar>

namespace {

constexpr wchar_t kGameTitle[] = L"Elite - Dangerous (CLIENT)";
constexpr wchar_t kOverlayClass[] = L"EDNA.GameOverlay";

void DrawHud(HWND window, HDC dc, const RECT& bounds) {
  const auto orange = RGB(255, 119, 0);
  const auto brush = CreateSolidBrush(orange);
  const LONG length_x = std::min<LONG>(21, bounds.right);
  const LONG length_y = std::min<LONG>(21, bounds.bottom);
  for (const LONG y : {0L, std::max(0L, bounds.bottom - 2)}) {
    const RECT left{0, y, length_x, y + 2};
    const RECT right{bounds.right - length_x, y, bounds.right, y + 2};
    FillRect(dc, &left, brush);
    FillRect(dc, &right, brush);
  }
  for (const LONG x : {0L, std::max(0L, bounds.right - 2)}) {
    const RECT top{x, 0, x + 2, length_y};
    const RECT bottom{x, bounds.bottom - length_y, x + 2, bounds.bottom};
    FillRect(dc, &top, brush);
    FillRect(dc, &bottom, brush);
  }
  DeleteObject(brush);

  if (bounds.right < 100) return;
  const LONG width = std::min<LONG>(350, bounds.right - 48);
  const LONG left = (bounds.right - width) / 2;
  const LONG right = left + width;
  const LONG bottom = std::min<LONG>(34, bounds.bottom);
  const LONG chamfer = std::min<LONG>(10, bottom);
  const POINT panel[] = {{left, 0},
                         {right, 0},
                         {right, bottom - chamfer},
                         {right - chamfer, bottom},
                         {left + chamfer, bottom},
                         {left, bottom - chamfer}};
  const auto panel_brush = CreateSolidBrush(RGB(42, 18, 5));
  const auto pen = CreatePen(PS_SOLID, 1, orange);
  const auto old_brush = SelectObject(dc, panel_brush);
  const auto old_pen = SelectObject(dc, pen);
  Polygon(dc, panel, ARRAYSIZE(panel));
  SelectObject(dc, old_brush);
  SelectObject(dc, old_pen);
  DeleteObject(panel_brush);
  DeleteObject(pen);

  wchar_t caption[128];
  const int count = GetWindowTextW(window, caption, ARRAYSIZE(caption));
  const auto font =
      CreateFontW(-13, 0, 0, 0, FW_BOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
                  OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, ANTIALIASED_QUALITY,
                  FIXED_PITCH | FF_MODERN, L"Consolas");
  const auto old_font = SelectObject(dc, font);
  SetBkMode(dc, TRANSPARENT);
  SetTextColor(dc, orange);
  RECT text{left + 10, 0, right - 10, bottom};
  DrawTextW(dc, caption, count, &text,
            DT_SINGLELINE | DT_CENTER | DT_VCENTER | DT_NOPREFIX);
  SelectObject(dc, old_font);
  DeleteObject(font);
}

LRESULT CALLBACK PaintOverlay(HWND window, UINT message, WPARAM wparam,
                              LPARAM lparam) {
  switch (message) {
    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;
    case WM_ERASEBKGND:
      return 1;
    case WM_PAINT: {
      PAINTSTRUCT paint;
      const HDC dc = BeginPaint(window, &paint);
      RECT bounds;
      GetClientRect(window, &bounds);
      FillRect(dc, &paint.rcPaint,
               static_cast<HBRUSH>(GetStockObject(BLACK_BRUSH)));
      DrawHud(window, dc, bounds);
      EndPaint(window, &paint);
      return 0;
    }
  }
  return DefWindowProcW(window, message, wparam, lparam);
}

HWND CreateOverlay(HWND owner, const std::wstring& caption) {
  const HINSTANCE instance = GetModuleHandleW(nullptr);
  WNDCLASSW definition{};
  definition.style = CS_HREDRAW | CS_VREDRAW;
  definition.lpfnWndProc = PaintOverlay;
  definition.hInstance = instance;
  definition.lpszClassName = kOverlayClass;
  if (!RegisterClassW(&definition) &&
      GetLastError() != ERROR_CLASS_ALREADY_EXISTS) {
    return nullptr;
  }
  HWND window = CreateWindowExW(
      WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW,
      kOverlayClass, caption.c_str(), WS_POPUP, 0, 0, 0, 0, owner, nullptr,
      instance, nullptr);
  if (window &&
      !SetLayeredWindowAttributes(window, RGB(0, 0, 0), 0, LWA_COLORKEY)) {
    DestroyWindow(window);
    return nullptr;
  }
  return window;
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

GameOverlay::GameOverlay(const std::string& caption) {
  const int length = MultiByteToWideChar(
      CP_UTF8, 0, caption.data(), static_cast<int>(caption.size()), nullptr, 0);
  caption_.resize(length);
  if (length > 0) {
    MultiByteToWideChar(CP_UTF8, 0, caption.data(),
                        static_cast<int>(caption.size()), &caption_[0], length);
  }
}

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
}

void GameOverlay::Update() {
  HWND game = FindEliteWindow();
  const bool valid_overlay = overlay_ && IsWindow(overlay_);
  if (game != game_ || !valid_overlay) {
    if (valid_overlay) DestroyWindow(overlay_);
    game_ = game;
    overlay_ = game ? CreateOverlay(game, caption_) : nullptr;
  }
  if (!overlay_) return;

  RECT bounds;
  POINT origin{};
  if (!IsWindowVisible(game) || IsIconic(game) ||
      !GetClientRect(game, &bounds) || !ClientToScreen(game, &origin) ||
      bounds.right <= 0 || bounds.bottom <= 0) {
    if (IsWindowVisible(overlay_)) ShowWindow(overlay_, SW_HIDE);
    return;
  }
  OffsetRect(&bounds, origin.x, origin.y);
  if (!IsWindowVisible(overlay_) || !EqualRect(&bounds_, &bounds)) {
    if (SetWindowPos(overlay_, nullptr, bounds.left, bounds.top,
                     bounds.right - bounds.left, bounds.bottom - bounds.top,
                     SWP_NOZORDER | SWP_NOACTIVATE | SWP_SHOWWINDOW)) {
      bounds_ = bounds;
    }
  }
}
