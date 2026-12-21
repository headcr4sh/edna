#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <ole2.h>
#include <shlobj.h>
#include <wincodec.h>
#include <wrl/client.h>

#include <climits>
#include <cstdint>
#include <limits>
#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

// Use Explorer's data object so drop targets receive the actual file,
// including its original name, encoding and metadata.
static HRESULT DragPhoto(HWND view, PCIDLIST_ABSOLUTE file) {
  Microsoft::WRL::ComPtr<IShellFolder> folder;
  PCUITEMID_CHILD child = nullptr;
  HRESULT hr = SHBindToParent(file, IID_PPV_ARGS(&folder), &child);
  if (FAILED(hr)) return hr;
  Microsoft::WRL::ComPtr<IDataObject> data;
  hr = folder->GetUIObjectOf(view, 1, &child, IID_IDataObject, nullptr,
                             reinterpret_cast<void**>(data.GetAddressOf()));
  if (FAILED(hr)) return hr;

  // The press may already be over by the time the platform call arrives.
  if (GetCapture() != view || GetKeyState(VK_LBUTTON) >= 0) {
    return DRAGDROP_S_CANCEL;
  }
  // OLE consumes the eventual mouse-up. End the Flutter view's capture now
  // so another drag can start even when this drop happens outside the app.
  POINT cursor{};
  GetCursorPos(&cursor);
  ScreenToClient(view, &cursor);
  SendMessageW(view, WM_LBUTTONUP, 0, MAKELPARAM(cursor.x, cursor.y));
  DWORD effect = DROPEFFECT_NONE;
  return SHDoDragDrop(view, data.Get(), nullptr, DROPEFFECT_COPY, &effect);
}

static bool ShowPhotoInShell(HWND view, const std::string& path, bool drag) {
  if (path.empty() || path.find('\0') != std::string::npos) return false;
  const int count = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                        path.c_str(), -1, nullptr, 0);
  if (!count) return false;
  std::wstring name(count, L'\0');
  if (!MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path.c_str(), -1,
                           name.data(), count)) {
    return false;
  }
  // The runner already uses an STA. Enable OLE for this shell operation.
  if (FAILED(OleInitialize(nullptr))) return false;
  PIDLIST_ABSOLUTE file = nullptr;
  HRESULT hr = SHParseDisplayName(name.c_str(), nullptr, &file, 0, nullptr);
  if (SUCCEEDED(hr)) {
    hr = drag ? DragPhoto(view, file)
              : SHOpenFolderAndSelectItems(file, 0, nullptr, 0);
    CoTaskMemFree(file);
  }
  OleUninitialize();
  return SUCCEEDED(hr);
}

// Decode straight into a top-down clipboard DIB. This also lets applications
// that only understand Windows bitmap formats paste the screenshot.
static bool CopyPngToClipboard(HWND window, const std::vector<uint8_t>& png) {
  using Microsoft::WRL::ComPtr;
  constexpr auto max_size = std::numeric_limits<UINT>::max();
  ComPtr<IWICImagingFactory> factory;
  ComPtr<IWICStream> stream;
  ComPtr<IWICBitmapDecoder> decoder;
  ComPtr<IWICBitmapFrameDecode> frame;
  ComPtr<IWICBitmapSource> pixels;
  UINT width = 0, height = 0;
  if (png.empty() || png.size() > max_size ||
      FAILED(CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                              CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&factory))) ||
      FAILED(factory->CreateStream(&stream)) ||
      FAILED(stream->InitializeFromMemory(const_cast<BYTE*>(png.data()),
                                          static_cast<DWORD>(png.size()))) ||
      FAILED(factory->CreateDecoderFromStream(stream.Get(), nullptr,
                                              WICDecodeMetadataCacheOnLoad,
                                              &decoder)) ||
      FAILED(decoder->GetFrame(0, &frame)) ||
      FAILED(WICConvertBitmapSource(GUID_WICPixelFormat32bppBGRA, frame.Get(),
                                    &pixels)) ||
      FAILED(pixels->GetSize(&width, &height)) || !width || !height ||
      width > max_size / 4 / height) {
    return false;
  }
  const UINT size = width * height * 4;
  HGLOBAL data = GlobalAlloc(GHND, sizeof(BITMAPINFOHEADER) + size);
  if (!data) return false;
  auto* header = static_cast<BITMAPINFOHEADER*>(GlobalLock(data));
  if (!header) {
    GlobalFree(data);
    return false;
  }
  header->biSize = sizeof(BITMAPINFOHEADER);
  header->biWidth = static_cast<LONG>(width);
  header->biHeight = -static_cast<LONG>(height);
  header->biPlanes = 1;
  header->biBitCount = 32;
  header->biCompression = BI_RGB;
  header->biSizeImage = size;
  HRESULT hr = pixels->CopyPixels(nullptr, width * 4, size,
                                  reinterpret_cast<BYTE*>(header + 1));
  GlobalUnlock(data);
  bool copied = false;
  if (SUCCEEDED(hr) && OpenClipboard(window)) {
    copied = EmptyClipboard() && SetClipboardData(CF_DIB, data);
    CloseClipboard();
  }
  // The system owns the DIB after a successful SetClipboardData.
  if (!copied) GlobalFree(data);
  return copied;
}

FlutterWindow::FlutterWindow(RunLoop* run_loop,
                             const flutter::DartProject& project, bool overlay)
    : run_loop_(run_loop), project_(project), overlay_(overlay) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  if (overlay_) {
    HWND host = GetHandle();
    SetWindowLongPtr(host, GWL_STYLE, WS_POPUP);
    SetWindowLongPtr(host, GWL_EXSTYLE, WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW);
    SetWindowPos(host, nullptr, GetSystemMetrics(SM_XVIRTUALSCREEN) - 452,
                 GetSystemMetrics(SM_YVIRTUALSCREEN) - 192, 420, 160,
                 SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
  }
  startup_without_focus_ = GameOverlay::GameHasFocus();
  if (startup_without_focus_) {
    SetWindowLongPtr(GetHandle(), GWL_EXSTYLE,
                     GetWindowLongPtr(GetHandle(), GWL_EXSTYLE) | WS_EX_NOACTIVATE);
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  if (overlay_) {
    window_channel_ =
        std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
            flutter_controller_->engine()->messenger(), "edna/game-overlay",
            &flutter::StandardMethodCodec::GetInstance());
    game_overlay_ = std::make_unique<GameOverlay>(GetHandle());
    window_channel_->SetMethodCallHandler(
        [this](const flutter::MethodCall<flutter::EncodableValue>& call,
               std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
          if (call.method_name() != "present") {
            result->NotImplemented();
            return;
          }
          const auto* frame = std::get_if<flutter::EncodableList>(call.arguments());
          if (frame && frame->size() == 3) {
            const auto* width = std::get_if<int32_t>(&(*frame)[0]);
            const auto* height = std::get_if<int32_t>(&(*frame)[1]);
            const auto* rgba = std::get_if<std::vector<uint8_t>>(&(*frame)[2]);
            if (width && height && rgba) game_overlay_->Present(*width, *height, *rgba);
          }
          result->Success();
        });
    run_loop_->RegisterFlutterInstance(flutter_controller_->engine());
    SetChildContent(flutter_controller_->view()->GetNativeWindow(), false);
    game_overlay_->Update();
    ShowWindow(GetHandle(), SW_SHOWNOACTIVATE);
    SetTimer(GetHandle(), GameOverlay::kTimerId, 125, nullptr);
    return true;
  }
  RegisterPlugins(flutter_controller_->engine());

  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "edna/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "toggleFullscreen") {
          result->Success(flutter::EncodableValue(ToggleFullscreen()));
          NotifyWindowState();
        } else if (call.method_name() == "dragFile" ||
                   call.method_name() == "revealFile") {
          const auto* path = std::get_if<std::string>(call.arguments());
          const bool drag = call.method_name() == "dragFile";
          HWND view = flutter_controller_->view()->GetNativeWindow();
          if (path && ShowPhotoInShell(view, *path, drag)) {
            result->Success();
          } else {
            result->Error("file", drag ? "Could not drag file"
                                       : "Could not reveal file");
          }
        } else if (call.method_name() == "copyImage") {
          const auto* png = std::get_if<std::vector<uint8_t>>(call.arguments());
          if (png && CopyPngToClipboard(GetHandle(), *png)) {
            result->Success();
          } else {
            result->Error("clipboard", "Could not copy image");
          }
        } else {
          result->NotImplemented();
        }
      });
  window_state_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "edna/window-state",
          &flutter::StandardMethodCodec::GetInstance());
  window_state_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() != "restore") {
          result->NotImplemented();
          return;
        }
        const auto* state = std::get_if<flutter::EncodableMap>(call.arguments());
        if (state && !window_restored_) RestoreWindow(*state);
        result->Success(flutter::EncodableValue(fullscreen_));
        NotifyWindowState();
      });
  run_loop_->RegisterFlutterInstance(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow(),
                  !startup_without_focus_);
  // Still show the startup screen if Dart could not restore the window.
  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    if (!window_restored_) ShowStartupWindow();
  });
  return true;
}

void FlutterWindow::RestoreWindow(const flutter::EncodableMap& state) {
  const auto get = [&state](const char* key, auto fallback) {
    auto it = state.find(flutter::EncodableValue(key));
    if (it == state.end()) return fallback;
    const auto* value = std::get_if<decltype(fallback)>(&it->second);
    return value ? *value : fallback;
  };
  HWND hwnd = GetHandle();
  WINDOWPLACEMENT placement = {sizeof(WINDOWPLACEMENT)};
  if (GetWindowPlacement(hwnd, &placement)) {
    // Keep workspace coordinates throughout. SetWindowPlacement also brings
    // an off-screen window back when a monitor has been disconnected.
    RECT& r = placement.rcNormalPosition;
    const int x = get("x", static_cast<int>(r.left));
    const int y = get("y", static_cast<int>(r.top));
    const int width = get("width", static_cast<int>(r.right - r.left));
    const int height = get("height", static_cast<int>(r.bottom - r.top));
    if (width > 0 && height > 0 && x <= INT_MAX - width &&
        y <= INT_MAX - height) {
      r = {x, y, x + width, y + height};
    }
    placement.showCmd = get("maximized", false)
                            ? SW_SHOWMAXIMIZED
                            : (startup_without_focus_ ? SW_SHOWNOACTIVATE
                                                      : SW_SHOWNORMAL);
    SetWindowPlacement(hwnd, &placement);
  }
  if (get("fullscreen", false) != fullscreen_) ToggleFullscreen();
  ShowStartupWindow();
  window_restored_ = true;
}

void FlutterWindow::ShowStartupWindow() {
  HWND hwnd = GetHandle();
  if (!IsWindowVisible(hwnd)) {
    ShowWindow(hwnd, startup_without_focus_ ? SW_SHOWNOACTIVATE : SW_SHOW);
  }
  if (startup_without_focus_) {
    SetWindowPos(hwnd, HWND_BOTTOM, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    SetWindowLongPtr(hwnd, GWL_EXSTYLE,
                     GetWindowLongPtr(hwnd, GWL_EXSTYLE) & ~WS_EX_NOACTIVATE);
    if (GetForegroundWindow() == hwnd) GameOverlay::FocusGame();
    startup_without_focus_ = false;
  }
}

void FlutterWindow::NotifyWindowState() {
  HWND hwnd = GetHandle();
  if (!window_state_channel_ || !window_restored_ || IsIconic(hwnd)) return;
  WINDOWPLACEMENT placement = saved_placement_;
  if (!fullscreen_ && !GetWindowPlacement(hwnd, &placement)) return;

  using Value = flutter::EncodableValue;
  const RECT& r = placement.rcNormalPosition;
  flutter::EncodableMap state{
      {Value("x"), Value(static_cast<int>(r.left))},
      {Value("y"), Value(static_cast<int>(r.top))},
      {Value("width"), Value(static_cast<int>(r.right - r.left))},
      {Value("height"), Value(static_cast<int>(r.bottom - r.top))},
      {Value("maximized"), Value(placement.showCmd == SW_SHOWMAXIMIZED)},
      {Value("fullscreen"), Value(fullscreen_)}};
  window_state_channel_->InvokeMethod("changed", std::make_unique<Value>(state));
}

bool FlutterWindow::ToggleFullscreen() {
  HWND hwnd = GetHandle();
  if (!hwnd) {
    return fullscreen_;
  }
  if (!fullscreen_) {
    MONITORINFO monitor = {sizeof(MONITORINFO)};
    saved_style_ = GetWindowLongPtr(hwnd, GWL_STYLE);
    if (!GetWindowPlacement(hwnd, &saved_placement_) ||
        !GetMonitorInfo(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST),
                        &monitor)) {
      return false;
    }
    // Ignore window position messages until the normal frame is restored.
    fullscreen_ = true;
    SetWindowLongPtr(hwnd, GWL_STYLE, saved_style_ & ~WS_OVERLAPPEDWINDOW);
    const RECT& r = monitor.rcMonitor;
    SetWindowPos(hwnd, HWND_TOP, r.left, r.top, r.right - r.left,
                 r.bottom - r.top,
                 SWP_NOOWNERZORDER | SWP_FRAMECHANGED |
                     (startup_without_focus_ ? SWP_NOACTIVATE : 0));
  } else {
    SetWindowLongPtr(hwnd, GWL_STYLE, saved_style_);
    SetWindowPlacement(hwnd, &saved_placement_);
    SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER |
                     SWP_FRAMECHANGED);
    fullscreen_ = false;
  }
  return fullscreen_;
}

void FlutterWindow::OnDestroy() {
  if (game_overlay_) {
    KillTimer(GetHandle(), GameOverlay::kTimerId);
    game_overlay_.reset();
  }
  window_state_channel_ = nullptr;
  window_channel_ = nullptr;
  if (flutter_controller_) {
    run_loop_->UnregisterFlutterInstance(flutter_controller_->engine());
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_TIMER && wparam == GameOverlay::kTimerId && game_overlay_) {
    game_overlay_->Update();
    return 0;
  }
  // Give Flutter, including plugins, an opporutunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_GETMINMAXINFO:
      // The smallest window E.D.N.A. can be used in: a client area of
      // 600 x 400 logical pixels. Not the game overlay, which follows the
      // game's window.
      if (!overlay_) {
        const UINT dpi = GetDpiForWindow(hwnd);
        RECT frame = {0, 0, MulDiv(600, dpi, 96), MulDiv(400, dpi, 96)};
        AdjustWindowRectExForDpi(
            &frame, static_cast<DWORD>(GetWindowLongPtr(hwnd, GWL_STYLE)),
            FALSE, static_cast<DWORD>(GetWindowLongPtr(hwnd, GWL_EXSTYLE)),
            dpi);
        auto info = reinterpret_cast<MINMAXINFO*>(lparam);
        info->ptMinTrackSize.x = frame.right - frame.left;
        info->ptMinTrackSize.y = frame.bottom - frame.top;
        return 0;
      }
      break;
    case WM_WINDOWPOSCHANGED:
      if (!fullscreen_) NotifyWindowState();
      break;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
