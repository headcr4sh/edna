#ifndef RUNNER_GAME_OVERLAY_H_
#define RUNNER_GAME_OVERLAY_H_

#include <gtk/gtk.h>

class GameOverlay;

bool game_overlay_has_focus();
void game_overlay_restore_focus();
GameOverlay* game_overlay_start(GtkWindow* window);
void game_overlay_stop(GameOverlay* overlay);

#endif
