#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#include <glib-unix.h>
#include <signal.h>
#include <string.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"
#include "game_overlay.h"
#include "window_state.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  // Whether the application is held to keep running without a window.
  gboolean held;
  GameOverlay* game_overlay;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Offer the original PNG on demand. A high-resolution screenshot would take
// hundreds of MB if we decoded it into a pixbuf just to encode it again.
static gboolean copy_image(GtkWindow* window, FlValue* png) {
  if (fl_value_get_type(png) != FL_VALUE_TYPE_UINT8_LIST ||
      fl_value_get_length(png) > G_MAXINT) {
    return FALSE;
  }
  GtkClipboard* clipboard =
      gtk_widget_get_clipboard(GTK_WIDGET(window), GDK_SELECTION_CLIPBOARD);
  gchar mime[] = "image/png";
  GtkTargetEntry target = {mime, 0, 0};
  auto provide = [](GtkClipboard*, GtkSelectionData* data, guint, gpointer arg) {
    auto* bytes = static_cast<FlValue*>(arg);
    gtk_selection_data_set(data, gtk_selection_data_get_target(data), 8,
                           fl_value_get_uint8_list(bytes),
                           static_cast<gint>(fl_value_get_length(bytes)));
  };
  auto clear = [](GtkClipboard*, gpointer arg) {
    fl_value_unref(static_cast<FlValue*>(arg));
  };
  if (!gtk_clipboard_set_with_data(clipboard, &target, 1, provide, clear,
                                   fl_value_ref(png))) {
    fl_value_unref(png);
    return FALSE;
  }
  gtk_clipboard_set_can_store(clipboard, &target, 1);
  return TRUE;
}

// Offer a file URI, so other applications get the encoded screenshot with
// its original name and metadata. The drop target may only copy the file.
static void drag_data_get_cb(GtkWidget*, GdkDragContext* context,
                             GtkSelectionData* data, guint, guint, gpointer) {
  auto* uri = static_cast<gchar*>(
      g_object_get_data(G_OBJECT(context), "edna-photo-uri"));
  if (uri == nullptr) return;
  gchar* uris[] = {uri, nullptr};
  gtk_selection_data_set_uris(data, uris);
}

static gboolean drag_file(GtkWidget* widget, const gchar* path) {
  g_autofree gchar* uri = g_filename_to_uri(path, nullptr, nullptr);
  if (uri == nullptr) return FALSE;
  GdkWindow* window = gtk_widget_get_window(widget);
  GdkSeat* seat = gdk_display_get_default_seat(gtk_widget_get_display(widget));
  GdkDevice* pointer = seat ? gdk_seat_get_pointer(seat) : nullptr;
  if (window == nullptr || pointer == nullptr) return FALSE;
  GdkModifierType buttons = {};
  gint x = 0, y = 0;
  gdk_window_get_device_position(window, pointer, &x, &y, &buttons);
  // The user may already have released the button during the channel call.
  if (!(buttons & GDK_BUTTON1_MASK)) return TRUE;
  GtkTargetList* targets = gtk_target_list_new(nullptr, 0);
  gtk_target_list_add_uri_targets(targets, 0);
  GdkDragContext* context = gtk_drag_begin_with_coordinates(
      widget, targets, GDK_ACTION_COPY, GDK_BUTTON_PRIMARY, nullptr, x, y);
  gtk_target_list_unref(targets);
  if (context == nullptr) return FALSE;
  g_object_set_data_full(G_OBJECT(context), "edna-photo-uri",
                         g_steal_pointer(&uri), g_free);
  gtk_drag_set_icon_name(context, "image-x-generic", 0, 0);
  return TRUE;
}

static gboolean open_folder(GtkWindow* window, const gchar* path) {
  g_autofree gchar* directory = g_path_get_dirname(path);
  g_autofree gchar* uri = g_filename_to_uri(directory, nullptr, nullptr);
  return uri && gtk_show_uri_on_window(window, uri, GDK_CURRENT_TIME, nullptr);
}

// Handles "edna/window" for fullscreen, gallery actions and quitting.
static void window_method_cb(FlMethodChannel* channel, FlMethodCall* call,
                             gpointer user_data) {
  GtkWindow* window = GTK_WINDOW(user_data);
  g_autoptr(FlMethodResponse) response = nullptr;
  const gchar* method = fl_method_call_get_name(call);
  if (g_strcmp0(method, "toggleFullscreen") == 0) {
    GdkWindow* gdk_window = gtk_widget_get_window(GTK_WIDGET(window));
    gboolean fullscreen =
        gdk_window != nullptr &&
        (gdk_window_get_state(gdk_window) & GDK_WINDOW_STATE_FULLSCREEN) != 0;
    if (fullscreen) {
      gtk_window_unfullscreen(window);
    } else {
      gtk_window_fullscreen(window);
    }
    g_autoptr(FlValue) result = fl_value_new_bool(!fullscreen);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(result));
  } else if (g_strcmp0(method, "copyImage") == 0) {
    if (copy_image(window, fl_method_call_get_args(call))) {
      response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
    } else {
      response = FL_METHOD_RESPONSE(fl_method_error_response_new(
          "clipboard", "Could not copy image", nullptr));
    }
  } else if (g_strcmp0(method, "dragFile") == 0 ||
             g_strcmp0(method, "revealFile") == 0) {
    FlValue* arg = fl_method_call_get_args(call);
    const gchar* path = fl_value_get_type(arg) == FL_VALUE_TYPE_STRING
                            ? fl_value_get_string(arg)
                            : nullptr;
    const bool drag = g_strcmp0(method, "dragFile") == 0;
    if (path && g_path_is_absolute(path) &&
        g_file_test(path, G_FILE_TEST_IS_REGULAR) &&
        (drag ? drag_file(GTK_WIDGET(window), path)
              : open_folder(window, path))) {
      response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
    } else {
      response = FL_METHOD_RESPONSE(fl_method_error_response_new(
          "file", "Could not access screenshot", nullptr));
    }
  } else if (g_strcmp0(method, "quit") == 0) {
    // The desktop does not let E.D.N.A. run in the background.
    g_application_quit(g_application_get_default());
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  fl_method_call_respond(call, response, nullptr);
}

// The channel "edna/window" to the app (see _onRunnerCall in lib/app.dart),
// if the window is there.
static FlMethodChannel* window_channel(GApplication* application) {
  GtkWindow* window =
      gtk_application_get_active_window(GTK_APPLICATION(application));
  if (window == nullptr) return nullptr;
  return FL_METHOD_CHANNEL(
      g_object_get_data(G_OBJECT(window), "edna-window-channel"));
}

// Sends [method] to the app, if the window is there.
static void send_to_dart(GApplication* application, const gchar* method,
                         FlValue* args) {
  FlMethodChannel* channel = window_channel(application);
  if (channel == nullptr) return;
  fl_method_channel_invoke_method(channel, method, args, nullptr, nullptr,
                                  nullptr);
}

static void quitting_cb(GObject* source, GAsyncResult* result,
                        gpointer user_data) {
  g_autoptr(FlMethodResponse) response = fl_method_channel_invoke_method_finish(
      FL_METHOD_CHANNEL(source), result, nullptr);
  g_application_quit(G_APPLICATION(user_data));
}

static gboolean quit_timeout_cb(gpointer user_data) {
  g_application_quit(G_APPLICATION(user_data));
  return G_SOURCE_REMOVE;
}

// Wait for Dart to save the window state and release the X52, or quit after
// two seconds if it does not answer.
static void request_quit(GApplication* application) {
  FlMethodChannel* channel = window_channel(application);
  if (channel == nullptr) return g_application_quit(application);
  fl_method_channel_invoke_method(channel, "quitting", nullptr, nullptr,
                                  quitting_cb, application);
  g_timeout_add_seconds(2, quit_timeout_cb, application);
}

// SIGTERM (logout, shutdown, kill), SIGINT (Ctrl+C) and SIGHUP quit as the
// action "quit" does.
static gboolean signal_cb(gpointer user_data) {
  request_quit(G_APPLICATION(user_data));
  return G_SOURCE_CONTINUE;
}

static void queue_resize_all(GtkWidget* widget, gpointer) {
  gtk_widget_queue_resize(widget);
  if (GTK_IS_CONTAINER(widget)) {
    gtk_container_forall(GTK_CONTAINER(widget), queue_resize_all, nullptr);
  }
}

// Shows the window, also after it was closed and only hidden (see
// window_delete_cb). GTK gives a window shown again a new Wayland surface,
// but maps the Flutter view before that surface exists; Flutter's subsurface
// renderer (3.50) moves to the new surface only when it is allocated again,
// which at an unchanged size does not happen: the window stayed blank. So
// the view is allocated anew, all the way down to the renderer.
static void present_window(GtkWindow* window) {
  gtk_window_present(window);
  auto* view = static_cast<GtkWidget*>(
      g_object_get_data(G_OBJECT(window), "edna-view"));
  if (view != nullptr) queue_resize_all(view, nullptr);
}

// The action "show-page": shows the page of the given id and raises the
// window. Also `edna --page <id>` while E.D.N.A. runs, or
// `gapplication action com.cathive.edna show-page "'galaxy_map'"`.
static void show_page_cb(GSimpleAction* action, GVariant* parameter,
                         gpointer user_data) {
  GApplication* application = G_APPLICATION(user_data);
  g_autoptr(FlValue) page =
      fl_value_new_string(g_variant_get_string(parameter, nullptr));
  send_to_dart(application, "showPage", page);
  GtkWindow* window =
      gtk_application_get_active_window(GTK_APPLICATION(application));
  if (window != nullptr) present_window(window);
}

// The action "quit": also `edna --quit`, and how GNOME's list of background
// apps ends E.D.N.A.
static void quit_cb(GSimpleAction* action, GVariant* parameter,
                    gpointer user_data) {
  request_quit(G_APPLICATION(user_data));
}

// Closing the window of the Flatpak hides it: E.D.N.A. keeps serving its
// clients and the desktop. The app asks the Background portal whether that is
// allowed and answers "quit" if not (see _onRunnerCall in lib/app.dart).
// Starting E.D.N.A. again shows the window.
static gboolean window_delete_cb(GtkWidget* widget, GdkEvent* event,
                                 gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  remember_monitor_before_hide(GTK_WINDOW(widget));
  gtk_widget_hide(widget);
  if (!self->held) {
    g_application_hold(G_APPLICATION(self));
    self->held = TRUE;
  }
  send_to_dart(G_APPLICATION(self), "windowHidden", nullptr);
  return TRUE;
}

// The action "toggle-fullscreen", the same as F11.
static void toggle_fullscreen_cb(GSimpleAction* action, GVariant* parameter,
                                 gpointer user_data) {
  send_to_dart(G_APPLICATION(user_data), "toggleFullscreen", nullptr);
}

static const GActionEntry app_actions[] = {
    {"show-page", show_page_cb, "s", nullptr, nullptr, {0}},
    {"toggle-fullscreen", toggle_fullscreen_cb, nullptr, nullptr, nullptr, {0}},
    {"quit", quit_cb, nullptr, nullptr, nullptr, {0}},
};

// The value of `--page <id>` or `--page=<id>` in [argv], nullptr if none.
static gchar* page_argument(gchar** argv) {
  for (gchar** arg = argv; *arg != nullptr; arg++) {
    if (g_str_has_prefix(*arg, "--page=")) {
      return g_strdup(*arg + strlen("--page="));
    }
    if (g_strcmp0(*arg, "--page") == 0 && arg[1] != nullptr) {
      return g_strdup(arg[1]);
    }
  }
  return nullptr;
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  auto* window = GTK_WINDOW(gtk_widget_get_toplevel(GTK_WIDGET(view)));
  if (gtk_widget_get_visible(GTK_WIDGET(window))) return;
  if (!gtk_window_get_focus_on_map(window) || game_overlay_has_focus()) {
    gtk_window_set_focus_on_map(window, FALSE);
    g_timeout_add(140, [](gpointer) -> gboolean {
      game_overlay_restore_focus();
      return G_SOURCE_REMOVE;
    }, nullptr);
  }
  gtk_widget_show(GTK_WIDGET(window));
}

static void activate_overlay(MyApplication* self) {
  auto* window = GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(self)));
  auto* widget = GTK_WIDGET(window);
  gtk_window_set_title(window, "E.D.N.A. Overlay");
  gtk_window_set_decorated(window, FALSE);
  gtk_window_set_accept_focus(window, FALSE);
  gtk_window_set_focus_on_map(window, FALSE);
  gtk_window_set_skip_taskbar_hint(window, TRUE);
  gtk_window_set_skip_pager_hint(window, TRUE);
  gtk_window_set_default_size(window, 420, 160);
  gtk_widget_set_app_paintable(widget, TRUE);
  auto* visual = gdk_screen_get_rgba_visual(gtk_window_get_screen(window));
  if (!visual) {
    g_application_quit(G_APPLICATION(self));
    return;
  }
  gtk_widget_set_visual(widget, visual);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_enable_flutter_gpu(project, TRUE);
  fl_dart_project_set_dart_entrypoint_arguments(project,
                                               self->dart_entrypoint_arguments);
  auto* view = fl_view_new(project);
  const GdkRGBA clear{0, 0, 0, 0};
  fl_view_set_background_color(view, &clear);
  // Keep the view mapped so Flutter receives the game dimensions. Defer GTK's
  // draw until Flutter presents a frame, since drawing would block on OpenGL.
  const gulong draw_handler = g_signal_connect(
      view, "draw",
      G_CALLBACK(+[](GtkWidget*, cairo_t*, gpointer) -> gboolean { return TRUE; }),
      nullptr);
  g_signal_connect(view, "first-frame",
                   G_CALLBACK(+[](FlView* view, gpointer data) {
                     g_signal_handler_disconnect(view, GPOINTER_TO_SIZE(data));
                   }),
                   GSIZE_TO_POINTER(draw_handler));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));
  gtk_widget_show(GTK_WIDGET(view));
  gtk_widget_realize(widget);
  gtk_widget_realize(GTK_WIDGET(view));
  // Establish the game's geometry and transient parent independently of
  // Flutter's first frame. A hidden view may not deliver that frame promptly.
  self->game_overlay = game_overlay_start(window);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  if (g_strv_contains(self->dart_entrypoint_arguments, "--game-overlay")) {
    activate_overlay(self);
    return;
  }
  // Started again (`edna` in a terminal, the launcher, the Flatpak): the
  // second process hands its activation over D-Bus to this one and exits,
  // so raise the window instead of opening another one.
  GtkWindow* existing =
      gtk_application_get_active_window(GTK_APPLICATION(application));
  if (existing != nullptr) {
    present_window(existing);
    return;
  }

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  if (game_overlay_has_focus()) gtk_window_set_focus_on_map(window, FALSE);
  g_signal_connect(window, "drag-data-get", G_CALLBACK(drag_data_get_cb),
                   nullptr);
  // Before the Flutter view: it handles "delete-event" too (as an exit
  // request to the app, which then quits), and the first handler that
  // returns TRUE ends the emission.
  if (g_file_test("/.flatpak-info", G_FILE_TEST_EXISTS)) {
    g_signal_connect(window, "delete-event", G_CALLBACK(window_delete_cb),
                     self);
  }

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  gboolean use_header_bar = TRUE;
#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "E.D.N.A.");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "E.D.N.A.");
  }

  gtk_window_set_default_size(window, 1280, 720);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_enable_flutter_gpu(project, TRUE);
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  // The smallest window E.D.N.A. can be used in. Only the main window: the
  // game overlay (activate_overlay) sizes itself to the game.
  gtk_widget_set_size_request(GTK_WIDGET(view), 600, 400);
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));
  g_object_set_data(G_OBJECT(window), "edna-view", view);

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));
  register_window_state(window, view);

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* window_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)), "edna/window",
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(window_channel, window_method_cb,
                                            window, nullptr);
  // The channel lives as long as the window.
  g_object_set_data_full(G_OBJECT(window), "edna-window-channel",
                         window_channel, g_object_unref);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  // `edna --quit` ends the running instance and starts none.
  if (g_strv_contains(*arguments, "--quit")) {
    if (g_application_get_is_remote(application)) {
      g_action_group_activate_action(G_ACTION_GROUP(application), "quit",
                                     nullptr);
    }
    *exit_status = 0;
    return TRUE;
  }

  // A second instance hands `--page` to the first one as the action
  // "show-page"; the first instance gets it as a Dart argument, see main().
  g_autofree gchar* page = page_argument(*arguments);
  if (page != nullptr && g_application_get_is_remote(application)) {
    g_action_group_activate_action(G_ACTION_GROUP(application), "show-page",
                                   g_variant_new_string(page));
    *exit_status = 0;
    return TRUE;
  }

  // In a second instance this asks the first one to activate.
  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);

  // E.D.N.A. is always dark: so are the title bar and border of its window,
  // whatever the desktop is set to.
  g_object_set(gtk_settings_get_default(),
               "gtk-application-prefer-dark-theme", TRUE, nullptr);

  // Exported on the session bus (org.gtk.Actions) by the instance that owns
  // APPLICATION_ID: hotkeys, macro pads and scripts can use them.
  g_action_map_add_action_entries(G_ACTION_MAP(application), app_actions,
                                  G_N_ELEMENTS(app_actions), application);
  g_unix_signal_add(SIGTERM, signal_cb, application);
  g_unix_signal_add(SIGINT, signal_cb, application);
  g_unix_signal_add(SIGHUP, signal_cb, application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  g_clear_pointer(&MY_APPLICATION(application)->game_overlay, game_overlay_stop);
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new(bool overlay) {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  const char* id = overlay ? APPLICATION_ID ".Overlay" : APPLICATION_ID;
  g_set_prgname(id);

  // One instance per session: a release build owns APPLICATION_ID on the
  // session bus (a Flatpak may own its own ID without asking), and starting
  // it again raises the running window. Debug builds stay non-unique so that
  // `flutter run` works next to an installed E.D.N.A.
#ifdef NDEBUG
  GApplicationFlags flags = static_cast<GApplicationFlags>(0);
#else
  GApplicationFlags flags = G_APPLICATION_NON_UNIQUE;
#endif
  if (overlay) flags = G_APPLICATION_NON_UNIQUE;
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", id, "flags",
                                     flags, nullptr));
}
