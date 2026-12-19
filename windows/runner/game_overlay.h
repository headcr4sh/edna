#ifndef RUNNER_GAME_OVERLAY_H_
#define RUNNER_GAME_OVERLAY_H_

#include <windows.h>

#include <string>

class GameOverlay {
 public:
  explicit GameOverlay(const std::string& caption);
  ~GameOverlay();
  void Update();

  static bool GameHasFocus();
  static void FocusGame();
  static constexpr UINT_PTR kTimerId = 0x4544;

 private:
  std::wstring caption_;
  HWND game_ = nullptr;
  HWND overlay_ = nullptr;
  RECT bounds_{};
};

#endif
