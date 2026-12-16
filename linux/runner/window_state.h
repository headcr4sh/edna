#ifndef RUNNER_WINDOW_STATE_H_
#define RUNNER_WINDOW_STATE_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

void register_window_state(GtkWindow* window, FlView* view);
void remember_monitor_before_hide(GtkWindow* window);

#endif  // RUNNER_WINDOW_STATE_H_
