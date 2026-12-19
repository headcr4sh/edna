#include "my_application.h"

int main(int argc, char** argv) {
  bool overlay = false;
  for (int i = 1; i < argc; ++i) {
    if (g_strcmp0(argv[i], "--game-overlay") == 0) overlay = true;
  }
  g_autoptr(MyApplication) app = my_application_new(overlay);
  return g_application_run(G_APPLICATION(app), argc, argv);
}
