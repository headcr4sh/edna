#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <wincodec.h>
#include <wrl/client.h>

#include <cstdint>
#include <limits>
#include <optional>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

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
                             const flutter::DartProject& project)
    : run_loop_(run_loop), project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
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
  run_loop_->RegisterFlutterInstance(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  return true;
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
    SetWindowLongPtr(hwnd, GWL_STYLE, saved_style_ & ~WS_OVERLAPPEDWINDOW);
    const RECT& r = monitor.rcMonitor;
    SetWindowPos(hwnd, HWND_TOP, r.left, r.top, r.right - r.left,
                 r.bottom - r.top, SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
    fullscreen_ = true;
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
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
