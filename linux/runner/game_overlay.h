#ifndef RUNNER_GAME_OVERLAY_H_
#define RUNNER_GAME_OVERLAY_H_

class GameOverlay;

bool game_overlay_has_focus();
void game_overlay_restore_focus();
GameOverlay* game_overlay_start(const char* caption);
void game_overlay_stop(GameOverlay* overlay);

#endif
