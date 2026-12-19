#include "game_overlay.h"

#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/extensions/shape.h>
#include <gdk/gdkx.h>

#include <cstring>

namespace {

constexpr char kGameTitle[] = "Elite - Dangerous (CLIENT)";
struct WindowProperty {
  unsigned char *data = nullptr;
  unsigned long count = 0;

  ~WindowProperty() {
    if (data) XFree(data);
  }

  void Read(Display *display, Window window, Atom atom, Atom type,
            long length) {
    if (data) XFree(data);
    data = nullptr;
    Atom actual_type;
    int format;
    unsigned long remaining;
    if (XGetWindowProperty(display, window, atom, 0, length, False, type,
                           &actual_type, &format, &count, &remaining,
                           &data) != Success) {
      count = 0;
    }
  }

  bool Contains(Atom atom) const {
    const auto *atoms = reinterpret_cast<const Atom *>(data);
    for (unsigned long i = 0; i < count; ++i) {
      if (atoms[i] == atom) return true;
    }
    return false;
  }
};

bool IsElite(Display *display, Window window, Atom title) {
  WindowProperty name;
  name.Read(display, window, title, AnyPropertyType, 32);
  if (!name.count) name.Read(display, window, XA_WM_NAME, XA_STRING, 32);
  return name.count == sizeof(kGameTitle) - 1 &&
         std::memcmp(name.data, kGameTitle, name.count) == 0;
}

Window FindElite(Display *display, Window root, Atom clients_atom, Atom title) {
  WindowProperty clients;
  clients.Read(display, root, clients_atom, XA_WINDOW, 65536);
  const auto *windows = reinterpret_cast<const Window *>(clients.data);
  for (unsigned long i = 0; i < clients.count; ++i) {
    if (IsElite(display, windows[i], title)) return windows[i];
  }
  return None;
}

// The game may close between listing its window and querying its geometry.
Display *focus_display = nullptr;
XErrorHandler previous_error_handler = nullptr;

int OverlayXError(Display *display, XErrorEvent *error) {
  if (display == focus_display) return 0;
  return previous_error_handler ? previous_error_handler(display, error) : 0;
}

}  // namespace

class GameOverlay {
 public:
  explicit GameOverlay(GtkWindow *window) : window_(window) {}

  ~GameOverlay() {
    if (timer_) g_source_remove(timer_);
  }

  void Start() {
    if (timer_) return;
    Update();
    timer_ = g_timeout_add(125, [](gpointer data) -> gboolean {
      static_cast<GameOverlay *>(data)->Update();
      return G_SOURCE_CONTINUE;
    }, this);
  }

 private:
  void Update() {
    auto *widget = GTK_WIDGET(window_);
    auto *native = gtk_widget_get_window(widget);
    auto *gdk = gtk_widget_get_display(widget);
    if (!native || !GDK_IS_X11_DISPLAY(gdk)) return;
    auto *display = gdk_x11_display_get_xdisplay(gdk);
    const Window root = DefaultRootWindow(display);
    gdk_x11_display_error_trap_push(gdk);
    const Window game = FindElite(display, root,
        XInternAtom(display, "_NET_CLIENT_LIST", False),
        XInternAtom(display, "_NET_WM_NAME", False));
    WindowProperty state;
    XWindowAttributes bounds{};
    if (game) {
      state.Read(display, game, XInternAtom(display, "_NET_WM_STATE", False),
                 XA_ATOM, 32);
    }
    const bool visible = game && XGetWindowAttributes(display, game, &bounds) &&
        bounds.map_state == IsViewable && bounds.width > 0 && bounds.height > 0 &&
        !state.Contains(XInternAtom(display, "_NET_WM_STATE_HIDDEN", False));
    if (!visible) {
      gtk_widget_hide(widget);
      game_ = None;
      gdk_x11_display_error_trap_pop_ignored(gdk);
      return;
    }

    int x = 0, y = 0;
    Window unused;
    XTranslateCoordinates(display, game, root, 0, 0, &x, &y, &unused);
    const bool fullscreen =
        state.Contains(XInternAtom(display, "_NET_WM_STATE_FULLSCREEN", False));
    const bool changed = game != game_ || x != x_ || y != y_ ||
        bounds.width != width_ || bounds.height != height_ ||
        fullscreen != fullscreen_;
    // Remap with the new fullscreen hint. Some window managers only apply
    // this hint to transient windows when they are mapped.
    if (fullscreen != fullscreen_ && gtk_widget_get_mapped(widget)) {
      gtk_widget_hide(widget);
      gdk_x11_display_error_trap_pop_ignored(gdk);
      return;
    }
    if (game != game_) {
      gtk_widget_hide(widget);
      XSetTransientForHint(display, GDK_WINDOW_XID(native), game);
      game_ = game;
    }
    if (changed) {
      const int scale = gtk_widget_get_scale_factor(widget);
      if (fullscreen) {
        auto *screen = gtk_window_get_screen(window_);
        auto *monitor = gdk_display_get_monitor_at_point(gdk, x / scale, y / scale);
        for (int i = 0; i < gdk_display_get_n_monitors(gdk); ++i) {
          if (gdk_display_get_monitor(gdk, i) == monitor) {
            gtk_window_fullscreen_on_monitor(window_, screen, i);
            break;
          }
        }
      } else {
        gtk_window_unfullscreen(window_);
        gtk_window_resize(window_, bounds.width / scale, bounds.height / scale);
      }
      x_ = x;
      y_ = y;
      width_ = bounds.width;
      height_ = bounds.height;
      fullscreen_ = fullscreen;
    }
    if (!fullscreen && (changed || move_after_map_)) {
      const int scale = gtk_widget_get_scale_factor(widget);
      gtk_window_move(window_, x / scale, y / scale);
    }
    // The window manager may constrain the position using the old size
    // before applying a resize during mapping.
    move_after_map_ = !fullscreen && !gtk_widget_get_mapped(widget);
    gtk_widget_show(widget);
    // GTK resets the input shape when mapping and changing window geometry.
    // Restore it after those requests have reached the X server.
    XShapeCombineRectangles(display, GDK_WINDOW_XID(native), ShapeInput,
                            0, 0, nullptr, 0, ShapeSet, Unsorted);
    gdk_x11_display_error_trap_pop_ignored(gdk);
  }

  GtkWindow *window_;
  Window game_ = None;
  int x_ = 0, y_ = 0, width_ = 0, height_ = 0;
  bool fullscreen_ = false;
  bool move_after_map_ = false;
  guint timer_ = 0;
};

static bool game_focus(bool restore) {
  Display *display = XOpenDisplay(nullptr);
  if (!display) return false;
  focus_display = display;
  previous_error_handler = XSetErrorHandler(OverlayXError);
  const Window root = DefaultRootWindow(display);
  const Atom active_atom = XInternAtom(display, "_NET_ACTIVE_WINDOW", False);
  const Atom title_atom = XInternAtom(display, "_NET_WM_NAME", False);
  WindowProperty active;
  active.Read(display, root, active_atom, XA_WINDOW, 1);
  const Window foreground = active.count == 1
                                ? *reinterpret_cast<Window*>(active.data)
                                : None;
  const bool focused = foreground && IsElite(display, foreground, title_atom);
  if (restore && !focused) {
    const Window game = FindElite(display, root,
                                 XInternAtom(display, "_NET_CLIENT_LIST", False),
                                 title_atom);
    if (game) {
      // Some compositors activate the Wayland surface on map even after GTK
      // requests a non-activating map. Restore the user's prior X11 focus.
      XEvent event{};
      event.xclient.type = ClientMessage;
      event.xclient.window = game;
      event.xclient.message_type = active_atom;
      event.xclient.format = 32;
      event.xclient.data.l[0] = 2;
      event.xclient.data.l[1] = CurrentTime;
      event.xclient.data.l[2] = foreground;
      XSendEvent(display, root, False,
                 SubstructureRedirectMask | SubstructureNotifyMask, &event);
    }
  }
  XCloseDisplay(display);
  XSetErrorHandler(previous_error_handler);
  focus_display = nullptr;
  return focused;
}

bool game_overlay_has_focus() { return game_focus(false); }

void game_overlay_restore_focus() { game_focus(true); }

GameOverlay *game_overlay_start(GtkWindow *window) {
  auto *overlay = new GameOverlay(window);
  overlay->Start();
  return overlay;
}

void game_overlay_stop(GameOverlay *overlay) { delete overlay; }
