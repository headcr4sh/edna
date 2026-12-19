#include "game_overlay.h"

#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/extensions/shape.h>
#include <cairo-xlib.h>
#include <glib.h>

#include <algorithm>
#include <cstring>
#include <string>

namespace {

constexpr char kGameTitle[] = "Elite - Dangerous (CLIENT)";
constexpr int kCornerLength = 21;
constexpr int kPanelWidth = 350;
constexpr int kPanelHeight = 34;
constexpr int kChamfer = 10;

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
Display *overlay_display = nullptr;
Display *focus_display = nullptr;
XErrorHandler previous_error_handler = nullptr;

int OverlayXError(Display *display, XErrorEvent *error) {
  if (display == overlay_display || display == focus_display) return 0;
  return previous_error_handler ? previous_error_handler(display, error) : 0;
}

}  // namespace

class GameOverlay {
 public:
  explicit GameOverlay(const char *caption) : caption_(caption) {}

  ~GameOverlay() {
    g_source_remove(timer);
    if (!display_) return;
    XCloseDisplay(display_);
    XSetErrorHandler(previous_error_handler);
    overlay_display = nullptr;
  }

  gboolean Update() {
    if (!display_ && !Connect()) return G_SOURCE_CONTINUE;
    const Window game = FindGame();
    if (!game) {
      if (window_) {
        XDestroyWindow(display_, window_);
        XFlush(display_);
      }
      window_ = game_ = None;
      shown_ = false;
      return G_SOURCE_CONTINUE;
    }

    WindowProperty state;
    state.Read(display_, game, state_, XA_ATOM, 32);
    XWindowAttributes bounds;
    if (state.Contains(hidden_atom_) ||
        !XGetWindowAttributes(display_, game, &bounds) ||
        bounds.map_state != IsViewable) {
      if (shown_) {
        XUnmapWindow(display_, window_);
        XFlush(display_);
        shown_ = false;
      }
      return G_SOURCE_CONTINUE;
    }

    // A shaped child follows Elite's position and stacking, including when
    // another application covers it.
    XWindowAttributes overlay_bounds;
    if (!window_ || game_ != game ||
        !XGetWindowAttributes(display_, window_, &overlay_bounds)) {
      if (window_) XDestroyWindow(display_, window_);
      CreateWindow(game, bounds);
      width_ = height_ = 0;
      shown_ = false;
    }
    const bool resized = bounds.width != width_ || bounds.height != height_;
    if (resized) {
      XResizeWindow(display_, window_, bounds.width, bounds.height);
      SetOutline(bounds.width, bounds.height);
      width_ = bounds.width;
      height_ = bounds.height;
    }
    if (!shown_) {
      XMapRaised(display_, window_);
      shown_ = true;
    }
    XEvent event;
    bool exposed = false;
    while (XCheckWindowEvent(display_, window_, ExposureMask, &event)) {
      exposed = true;
    }
    if (resized || exposed) Draw();
    XFlush(display_);
    return G_SOURCE_CONTINUE;
  }

  guint timer = 0;

 private:
  bool Connect() {
    display_ = XOpenDisplay(nullptr);
    if (!display_) return false;
    int event_base, error_base, major, minor;
    if (!XShapeQueryExtension(display_, &event_base, &error_base) ||
        !XShapeQueryVersion(display_, &major, &minor) ||
        (major == 1 && minor < 1)) {
      XCloseDisplay(display_);
      display_ = nullptr;
      return false;
    }
    overlay_display = display_;
    previous_error_handler = XSetErrorHandler(OverlayXError);
    root_ = DefaultRootWindow(display_);
    clients_ = AtomFor("_NET_CLIENT_LIST");
    title_ = AtomFor("_NET_WM_NAME");
    state_ = AtomFor("_NET_WM_STATE");
    hidden_atom_ = AtomFor("_NET_WM_STATE_HIDDEN");
    return true;
  }

  Atom AtomFor(const char *name) { return XInternAtom(display_, name, False); }

  Window FindGame() {
    return FindElite(display_, root_, clients_, title_);
  }

  void CreateWindow(Window game, const XWindowAttributes &bounds) {
    XColor orange;
    orange.red = 0xffff;
    orange.green = 0x7777;
    orange.blue = 0;
    orange.flags = DoRed | DoGreen | DoBlue;
    const bool allocated = XAllocColor(display_, bounds.colormap, &orange);
    window_ = XCreateSimpleWindow(
        display_, game, 0, 0, bounds.width, bounds.height, 0, 0,
        allocated ? orange.pixel : WhitePixelOfScreen(bounds.screen));
    XStoreName(display_, window_, "EDNA HUD Overlay");
    game_ = game;
    visual_ = bounds.visual;
    XSelectInput(display_, window_, ExposureMask);
    XShapeCombineRectangles(display_, window_, ShapeInput, 0, 0, nullptr, 0,
                            ShapeSet, Unsorted);
  }

  void SetOutline(int width, int height) {
    Pixmap mask = XCreatePixmap(display_, window_, width, height, 1);
    GC pen = XCreateGC(display_, mask, 0, nullptr);
    XSetForeground(display_, pen, 0);
    XFillRectangle(display_, mask, pen, 0, 0, width, height);
    XSetForeground(display_, pen, 1);
    const int horizontal = std::min(kCornerLength, width);
    const int vertical = std::min(kCornerLength, height);
    for (int y : {0, std::max(0, height - 2)}) {
      XFillRectangle(display_, mask, pen, 0, y, horizontal, 2);
      XFillRectangle(display_, mask, pen, width - horizontal, y, horizontal, 2);
    }
    for (int x : {0, std::max(0, width - 2)}) {
      XFillRectangle(display_, mask, pen, x, 0, 2, vertical);
      XFillRectangle(display_, mask, pen, x, height - vertical, 2, vertical);
    }
    const auto panel = Panel(width, height);
    if (panel.width > 0) {
      XPoint points[6];
      PanelPoints(panel, points);
      XFillPolygon(display_, mask, pen, points, 6, Convex, CoordModeOrigin);
    }
    XShapeCombineMask(display_, window_, ShapeBounding, 0, 0, mask, ShapeSet);
    XFreeGC(display_, pen);
    XFreePixmap(display_, mask);
  }

  struct PanelBounds {
    int left, width, height;
  };

  static PanelBounds Panel(int width, int height) {
    const int panel_width = width < 100 ? 0 : std::min(kPanelWidth, width - 48);
    return {(width - panel_width) / 2, panel_width,
            std::min(kPanelHeight, height)};
  }

  static void PanelPoints(PanelBounds panel, XPoint (&points)[6]) {
    const short left = panel.left;
    const short right = panel.left + panel.width;
    const short bottom = panel.height;
    const short chamfer = std::min(kChamfer, panel.height);
    points[0] = {left, 0};
    points[1] = {right, 0};
    points[2] = {right, static_cast<short>(bottom - chamfer)};
    points[3] = {static_cast<short>(right - chamfer), bottom};
    points[4] = {static_cast<short>(left + chamfer), bottom};
    points[5] = {left, static_cast<short>(bottom - chamfer)};
  }

  void Draw() {
    const auto panel = Panel(width_, height_);
    if (panel.width == 0) return;
    cairo_surface_t *surface =
        cairo_xlib_surface_create(display_, window_, visual_, width_, height_);
    cairo_t *cr = cairo_create(surface);
    XPoint points[6];
    PanelPoints(panel, points);
    cairo_move_to(cr, points[0].x, points[0].y);
    for (int i = 1; i < 6; ++i) cairo_line_to(cr, points[i].x, points[i].y);
    cairo_close_path(cr);
    cairo_pattern_t *fill = cairo_pattern_create_linear(0, 0, 0, panel.height);
    cairo_pattern_add_color_stop_rgb(fill, 0, .22, .09, .018);
    cairo_pattern_add_color_stop_rgb(fill, 1, .075, .029, .012);
    cairo_set_source(cr, fill);
    cairo_fill_preserve(cr);
    cairo_pattern_destroy(fill);
    cairo_set_source_rgb(cr, 1, .46, 0);
    cairo_set_line_width(cr, 2);
    cairo_stroke(cr);

    cairo_select_font_face(cr, "monospace", CAIRO_FONT_SLANT_NORMAL,
                           CAIRO_FONT_WEIGHT_BOLD);
    const double font_size = 13;
    cairo_set_font_size(cr, font_size);
    cairo_text_extents_t text;
    cairo_text_extents(cr, caption_.c_str(), &text);
    if (text.width > panel.width - 20) {
      cairo_set_font_size(cr, font_size * (panel.width - 20) / text.width);
      cairo_text_extents(cr, caption_.c_str(), &text);
    }
    cairo_move_to(cr,
                  panel.left + (panel.width - text.width) / 2 - text.x_bearing,
                  (panel.height - text.height) / 2 - text.y_bearing);
    cairo_show_text(cr, caption_.c_str());
    cairo_destroy(cr);
    cairo_surface_destroy(surface);
  }

  const std::string caption_;
  Display *display_ = nullptr;
  Visual *visual_ = nullptr;
  Window root_ = None;
  Window game_ = None;
  Window window_ = None;
  Atom clients_ = None;
  Atom title_ = None;
  Atom state_ = None;
  Atom hidden_atom_ = None;
  int width_ = 0, height_ = 0;
  bool shown_ = false;
};

static bool game_focus(bool restore) {
  Display *display = XOpenDisplay(nullptr);
  if (!display) return false;
  focus_display = display;
  // This is also used when the overlay is off and has no X connection.
  const bool needs_handler = overlay_display == nullptr;
  if (needs_handler) previous_error_handler = XSetErrorHandler(OverlayXError);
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
  if (needs_handler) XSetErrorHandler(previous_error_handler);
  focus_display = nullptr;
  return focused;
}

bool game_overlay_has_focus() { return game_focus(false); }

void game_overlay_restore_focus() { game_focus(true); }

GameOverlay *game_overlay_start(const char *caption) {
  auto *overlay = new GameOverlay(caption);
  overlay->timer = g_timeout_add(
      250,
      [](gpointer data) { return static_cast<GameOverlay *>(data)->Update(); },
      overlay);
  return overlay;
}

void game_overlay_stop(GameOverlay *overlay) { delete overlay; }
