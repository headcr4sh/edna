import 'package:edna/commander_match.dart' show CommanderMatch;
import 'package:edna/debug/error_log.dart' show ErrorLog;
import 'package:edna/edsm/edsm_account.dart' show EdsmAccount;
import 'package:edna/frontier/frontier_auth.dart' show FrontierAuth;
import 'package:edna/inara/inara.dart' show Inara;
import 'package:edna/l10n/dates.dart' show formatDateTime;
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart' show FrontierAuthStatus;
import 'package:edna/network/service_health.dart' show ServiceHealth;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:flutter/foundation.dart' show Listenable;

/// How much a [Notice] matters.
enum NoticeLevel { info, warning, error }

/// Something the header of the navigation tells: a [text] of a few words, and
/// a [detail] as short, such as where to read more.
typedef Notice = ({NoticeLevel level, String text, String? detail});

/// How long an error in E.D.N.A. itself is told after it happened last; the
/// debug page keeps it.
const Duration errorNoticeTime = Duration(minutes: 5);

/// Tells when [currentNotices] may have changed - but not when an error is
/// [errorNoticeTime] old: ask again now and then.
final Listenable noticeChanges = Listenable.merge([
  ServiceHealth.instance,
  SessionStorage(),
  FrontierAuth(),
  Inara(),
  EdsmAccount.instance,
  ErrorLog.instance,
]);

/// What there is to tell now, errors first. Without a server to follow
/// ([offline] says why), what it told last is out of date and left out.
List<Notice> currentNotices({final Notice? offline}) {
  final session = SessionStorage();
  final down = ServiceHealth.instance.troubles.keys;
  final lastError = ErrorLog.instance.records.firstOrNull?.last;
  return [
    ?offline,
    if (offline == null && down.isNotEmpty)
      (
        level: NoticeLevel.error,
        text: down.length > 3
            ? tr('{n} services not answering', {'n': down.length})
            : tr('Not answering: {services}', {
                'services': [for (final s in down) s.label].join(', '),
              }),
        detail: tr('See Info > About'),
      ),
    if (offline == null &&
        FrontierAuth().state.status == FrontierAuthStatus.failed)
      (
        level: NoticeLevel.error,
        text: tr('Frontier login failed'),
        detail: tr('See Info > About'),
      ),
    ?_account('Inara', Inara().commanderMatch),
    ?_account('EDSM', EdsmAccount.instance.state),
    if (lastError != null &&
        DateTime.now().difference(lastError) < errorNoticeTime)
      (
        level: NoticeLevel.error,
        text: tr('Error in E.D.N.A.'),
        detail: tr('See Info > Debug'),
      ),
    // What the pages show then is what was known last: said here, once.
    if (offline == null &&
        !session.isLoading &&
        (!session.isGameRunning || session.asOf != null))
      (
        level: NoticeLevel.warning,
        text: session.isGameRunning
            ? tr('No commander in the game yet')
            : tr('Elite Dangerous is not running'),
        detail: switch (session.asOf) {
          final at? => tr('As of {time}', {'time': formatDateTime(at)}),
          null => null,
        },
      ),
  ];
}

/// Why nothing is shared with [service], if that is up to the player.
Notice? _account(final String service, final CommanderMatch match) {
  final text = switch (match) {
    CommanderMatch.mismatch => tr('{service}: key of another commander', {
      'service': service,
    }),
    CommanderMatch.unverifiable => tr('{service}: commander name not set', {
      'service': service,
    }),
    _ => null,
  };
  return text == null
      ? null
      : (
          level: NoticeLevel.error,
          text: text,
          detail: tr('See Preferences > {page}', {'page': service}),
        );
}
