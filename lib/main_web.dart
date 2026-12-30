import 'package:edna/debug/log_capture.dart' show installLogCapture;
import 'package:edna/help/third_party.dart' show registerBundledLicenses;
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'package:edna/galaxy_map/bookmark_commands.dart';
import 'package:edna/colonisation/colonisation_commands.dart';
import 'package:edna/colonisation/construction_materials.dart';
import 'package:edna/hostile/hostile_commands.dart';
import 'package:edna/galaxy_map/planner_commands.dart';
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/network/remote_image.dart' show remoteImageToken;
import 'package:edna/frontier/frontier_auth.dart' show FrontierAuth;
import 'package:edna/input/edna_actions.dart' show EdnaActions;
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/render/map_startup.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/status/session_storage.dart';
import 'package:edna/web_client/web_app.dart';
import 'package:edna/web_client/web_connection.dart';
import 'package:edna/window/screen_wake_lock_web.dart' show keepScreenOn;
import 'package:material_ui/material_ui.dart';

/// Entry point of the web client, which E.D.N.A. servers deliver to browsers:
/// build it with `make webclient`. It is the app in client mode, tied to the
/// server the page came from.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // From the start: everything said and every error, see the debug page.
  installLogCapture();
  // Next to the game, the page is read at a glance: the screen stays on.
  keepScreenOn();
  final connection = WebClientConnection(
    origin: Uri.base.replace(path: '', query: null, fragment: null),
  );
  connection.onGameState = (final GameStateMessage? state) {
    PlayerJournal().followServer(state);
    SessionStorage().applyServerState(state);
    if (state != null) {
      EdnaActions().observeStatus(state.status);
    } else {
      EdnaActions().clearPending();
    }
  };
  EdnaActions().configure(EdnaAppMode.client, transport: connection);
  RemoteData.instance.remote = connection.fetchData;
  remoteImageToken = () => connection.token;
  PlannerCommands.instance.remote = connection.sendPlanner;
  BookmarkCommands.instance.remote = connection.sendBookmark;
  ColonisationCommands.instance.remote = connection.sendColonisation;
  HostileCommands.instance.remote = connection.sendHostile;
  FrontierAuth().configure(EdnaAppMode.client, transport: connection);
  PlayerJournal().followServer(null);
  await initializeDateFormatting();
  await ConstructionMaterials.load();
  // What this browser shows: the toasts and the feed, see `FeedSettings`.
  final settings = await EdnaAppSettings().initialize();
  // The colours of the server, as it told last time, until it tells.
  HudColors().applyJson(settings.rememberedHud);
  registerBundledLicenses();
  prepareMaps(settings.orreryAA);
  runApp(EdnaWebApp(connection: connection));
  await connection.start();
}
