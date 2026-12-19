#ifndef RUNNER_GAME_OVERLAY_H_
#define RUNNER_GAME_OVERLAY_H_

#include <windows.h>

#include <cstdint>
#include <vector>

// Positions a layered window and presents pixels rendered by Flutter.
class GameOverlay {
 public:
  explicit GameOverlay(HWND flutter_host);
  ~GameOverlay();
  void Update();
  void Present(int width, int height, const std::vector<uint8_t>& rgba);

  static bool GameHasFocus();
  static void FocusGame();
  static constexpr UINT_PTR kTimerId = 0x4544;

 private:
  HWND flutter_host_;
  HWND game_ = nullptr;
  HWND overlay_ = nullptr;
  RECT bounds_{};
  HDC surface_ = nullptr;
  HBITMAP bitmap_ = nullptr;
  HGDIOBJ original_bitmap_ = nullptr;
  uint8_t* pixels_ = nullptr;
  int width_ = 0;
  int height_ = 0;
  bool has_frame_ = false;

  void ReleaseBitmap();
  void ShowFrame();
};

#endif
