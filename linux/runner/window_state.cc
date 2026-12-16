#include "window_state.h"

#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

// On Wayland the compositor owns the position of a top-level window.
static bool can_position(GdkDisplay* display) {
#ifdef GDK_WINDOWING_X11
  return GDK_IS_X11_DISPLAY(display);
#else
  return false;
#endif
}

// GTK 3's replacement for this API gives the product model. Only the
// connector (e.g. DP-2) distinguishes two otherwise identical displays.
static gchar* monitor_name(GdkScreen* screen, gint index) {
  G_GNUC_BEGIN_IGNORE_DEPRECATIONS
  gchar* name = gdk_screen_get_monitor_plug_name(screen, index);
  G_GNUC_END_IGNORE_DEPRECATIONS
  if (name && *name) return name;
  g_free(name);
  GdkMonitor* monitor =
      gdk_display_get_monitor(gdk_screen_get_display(screen), index);
  GdkRectangle area;
  gdk_monitor_get_geometry(monitor, &area);
  const gchar* model = gdk_monitor_get_model(monitor);
  return g_strdup_printf("%s@%d,%d", model ? model : "", area.x, area.y);
}

static gint monitor_index(GdkDisplay* display, GdkMonitor* monitor) {
  for (int i = 0; i < gdk_display_get_n_monitors(display); ++i) {
    if (gdk_display_get_monitor(display, i) == monitor) return i;
  }
  return -1;
}

static GdkMonitor* current_monitor(GtkWidget* widget) {
  GdkWindow* surface = gtk_widget_get_window(widget);
  if (!surface ||
      !(gdk_window_get_state(surface) & GDK_WINDOW_STATE_FULLSCREEN)) {
    return nullptr;
  }
  return gdk_display_get_monitor_at_window(gtk_widget_get_display(widget),
                                           surface);
}

static gchar* fullscreen_monitor(GtkWindow* window) {
  GtkWidget* widget = GTK_WIDGET(window);
  if (!gtk_widget_get_mapped(widget)) {
    return g_strdup(static_cast<const gchar*>(
        g_object_get_data(G_OBJECT(window), "edna-hidden-monitor")));
  }
  int index =
      monitor_index(gtk_widget_get_display(widget), current_monitor(widget));
  return index < 0 ? nullptr
                   : monitor_name(gtk_widget_get_screen(widget), index);
}

// A hidden Flatpak window has already lost its Wayland surface by the time
// Dart receives windowHidden.
void remember_monitor_before_hide(GtkWindow* window) {
  g_object_set_data_full(G_OBJECT(window), "edna-hidden-monitor",
                         fullscreen_monitor(window), g_free);
}

// GNOME can place a new surface on the primary display while the overview
// is open. Check once after the first frame, then leave later moves alone.
static gboolean check_monitor(GtkWidget* widget, GdkFrameClock*,
                              gpointer target) {
  GdkMonitor* current = current_monitor(widget);
  if (current && current != target) {
    int index =
        monitor_index(gtk_widget_get_display(widget), GDK_MONITOR(target));
    if (index >= 0) {
      gtk_window_fullscreen_on_monitor(GTK_WINDOW(widget),
                                       gtk_widget_get_screen(widget), index);
    }
  }
  return G_SOURCE_REMOVE;
}

static gboolean first_draw(GtkWidget* widget, cairo_t*, gpointer target) {
  gtk_widget_add_tick_callback(widget, check_monitor, g_object_ref(target),
                               g_object_unref);
  g_signal_handlers_disconnect_by_func(
      widget, reinterpret_cast<gpointer>(first_draw), target);
  return FALSE;
}

static void restore_fullscreen(GtkWindow* window, FlValue* args) {
  FlValue* saved = fl_value_lookup_string(args, "fullscreenMonitor");
  if (saved) {
    GdkScreen* screen = gtk_window_get_screen(window);
    GdkDisplay* display = gdk_screen_get_display(screen);
    for (int i = 0; i < gdk_display_get_n_monitors(display); ++i) {
      g_autofree gchar* name = monitor_name(screen, i);
      if (g_strcmp0(name, fl_value_get_string(saved)) != 0) continue;
      gtk_window_fullscreen_on_monitor(window, screen, i);
      if (!can_position(display)) {
        g_signal_connect_object(window, "draw", G_CALLBACK(first_draw),
                                gdk_display_get_monitor(display, i),
                                GConnectFlags(0));
      }
      return;
    }
  }
  gtk_window_fullscreen(window);
}

static void restore_bounds(GtkWindow* window, FlValue* args) {
  FlValue* width = fl_value_lookup_string(args, "width");
  FlValue* height = fl_value_lookup_string(args, "height");
  if (!width || !height) return;
  gint w = fl_value_get_int(width);
  gint h = fl_value_get_int(height);

  GdkDisplay* display = gtk_widget_get_display(GTK_WIDGET(window));
  FlValue* left = fl_value_lookup_string(args, "x");
  FlValue* top = fl_value_lookup_string(args, "y");
  if (can_position(display) && left && top) {
    gint x = fl_value_get_int(left);
    gint y = fl_value_get_int(top);
    // The monitor may have gone away or changed its resolution or scale.
    GdkMonitor* monitor = gdk_display_get_monitor_at_point(display, x, y);
    if (monitor) {
      GdkRectangle area;
      gdk_monitor_get_workarea(monitor, &area);
      w = MIN(w, area.width);
      h = MIN(h, area.height);
      x = CLAMP(x, area.x, area.x + area.width - w);
      y = CLAMP(y, area.y, area.y + area.height - h);
      gtk_window_move(window, x, y);
    }
  }
  gtk_window_resize(window, w, h);
}

static void window_state_cb(FlMethodChannel*, FlMethodCall* call,
                            gpointer data) {
  GtkWindow* window = GTK_WINDOW(data);
  const gchar* method = fl_method_call_get_name(call);
  if (g_strcmp0(method, "fullscreenMonitor") == 0) {
    g_autofree gchar* name = fullscreen_monitor(window);
    g_autoptr(FlValue) result = name ? fl_value_new_string(name) : nullptr;
    fl_method_call_respond_success(call, result, nullptr);
    return;
  }
  if (g_strcmp0(method, "restore") != 0) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  FlValue* args = fl_method_call_get_args(call);
  restore_bounds(window, args);
  FlValue* maximized = fl_value_lookup_string(args, "maximized");
  FlValue* fullscreen = fl_value_lookup_string(args, "fullscreen");
  if (maximized && fl_value_get_bool(maximized)) gtk_window_maximize(window);
  const bool full = fullscreen && fl_value_get_bool(fullscreen);
  if (full) restore_fullscreen(window, args);
  g_autoptr(FlValue) result = fl_value_new_bool(full);
  fl_method_call_respond_success(call, result, nullptr);
}

static void report_state(GtkWidget* widget, gpointer data) {
  if (!gtk_widget_get_mapped(widget)) return;
  GdkWindowState state = gdk_window_get_state(gtk_widget_get_window(widget));
  if (state & (GDK_WINDOW_STATE_ICONIFIED | GDK_WINDOW_STATE_WITHDRAWN)) return;
  const bool full = state & GDK_WINDOW_STATE_FULLSCREEN;
  const bool maximized = state & GDK_WINDOW_STATE_MAXIMIZED;
  g_autoptr(FlValue) args = fl_value_new_map();
  fl_value_set_string_take(args, "fullscreen", fl_value_new_bool(full));
  if (!full) {
    fl_value_set_string_take(args, "maximized", fl_value_new_bool(maximized));
  }
  if (!full && !maximized) {
    GtkWindow* window = GTK_WINDOW(widget);
    gint w, h;
    gtk_window_get_size(window, &w, &h);
    fl_value_set_string_take(args, "width", fl_value_new_int(w));
    fl_value_set_string_take(args, "height", fl_value_new_int(h));
    if (can_position(gtk_widget_get_display(widget))) {
      gint x, y;
      gtk_window_get_position(window, &x, &y);
      fl_value_set_string_take(args, "x", fl_value_new_int(x));
      fl_value_set_string_take(args, "y", fl_value_new_int(y));
    }
  }
  fl_method_channel_invoke_method(FL_METHOD_CHANNEL(data), "changed", args,
                                  nullptr, nullptr, nullptr);
}

// One update per frame for moves, resizes and window manager state changes.
static void queue_report(GtkWidget* widget, gpointer data) {
  if (g_object_get_data(G_OBJECT(widget), "edna-report-pending")) return;
  g_object_set_data(G_OBJECT(widget), "edna-report-pending",
                    GINT_TO_POINTER(1));
  gtk_widget_add_tick_callback(
      widget,
      [](GtkWidget* widget, GdkFrameClock*, gpointer channel) -> gboolean {
        g_object_set_data(G_OBJECT(widget), "edna-report-pending", nullptr);
        report_state(widget, channel);
        return G_SOURCE_REMOVE;
      },
      data, nullptr);
}

static void event_cb(GtkWidget* widget, GdkEvent* event, gpointer data) {
  if (event->type == GDK_CONFIGURE || event->type == GDK_WINDOW_STATE) {
    queue_report(widget, data);
  }
}

static void size_cb(GtkWidget* widget, GtkAllocation*, gpointer data) {
  queue_report(widget, data);
}

void register_window_state(GtkWindow* window, FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "edna/window-state", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, window_state_cb, window,
                                            nullptr);
  g_object_set_data_full(G_OBJECT(window), "edna-window-state", channel,
                         g_object_unref);
  g_signal_connect(window, "event-after", G_CALLBACK(event_cb), channel);
  g_signal_connect(window, "size-allocate", G_CALLBACK(size_cb), channel);
}
