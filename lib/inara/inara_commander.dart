import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/network/remote_image.dart' show RemoteImage;
import 'package:http/http.dart' show ClientException;

import 'inara_api.dart' show InaraApi;
import 'inara_cache.dart' show InaraCache;

/// What Inara shows of a commander to everybody: the name, the profile
/// picture and the page there, see `getCommanderProfile` in the API
/// documentation.
final class InaraCommander {
  const InaraCommander({required this.name, this.avatar, this.url});

  /// The name as Inara writes it.
  final String name;

  /// The profile picture, `null` if the commander has none.
  final Uri? avatar;

  /// The page of the commander at Inara.
  final Uri? url;

  /// The profile picture as E.D.N.A. keeps and hands it out, see
  /// [inaraAvatarImage]; `null` without one.
  RemoteImage? get avatarImage =>
      avatar == null ? null : inaraAvatarImage(avatar!);

  Map<String, Object?> toJson() => {
    'name': name,
    'avatar': ?avatar?.toString(),
    'url': ?url?.toString(),
  };

  /// From [toJson]; `null` for anything else.
  static InaraCommander? fromJson(final Object? json) {
    if (json is! Map || json['name'] is! String) return null;
    Uri? uri(final String key) =>
        json[key] is String ? Uri.tryParse(json[key] as String) : null;
    return InaraCommander(
      name: json['name'] as String,
      avatar: uri('avatar'),
      url: uri('url'),
    );
  }
}

/// Where the E.D.N.A. server hands out the profile pictures of Inara.
const inaraAvatarPath = '/inara/avatars';

/// How long a profile picture is believed before Inara is asked whether it
/// changed. A kept picture is never thrown away, see `RemoteImages`.
const inaraAvatarMaxAge = Duration(days: 7);

/// The path of a picture at inara.cz: segments of letters, digits, `_`, `-`
/// and `.`, none starting with a dot, so that no path leaves the directory
/// it is kept in.
final _avatarPath = RegExp(r'^(/[A-Za-z0-9_-][A-Za-z0-9_.-]{0,99}){1,8}$');

/// The profile picture at [source], `null` unless it is one of inara.cz.
RemoteImage? inaraAvatarImage(final Uri source) =>
    source.scheme == 'https' &&
        source.host == 'inara.cz' &&
        !source.hasQuery &&
        _avatarPath.hasMatch(source.path)
    ? RemoteImage(
        '$inaraAvatarPath${source.path}',
        source,
        maxAge: inaraAvatarMaxAge,
      )
    : null;

/// The profile picture the E.D.N.A. server hands out at [path].
RemoteImage? inaraAvatarAt(final String path) =>
    path.startsWith('$inaraAvatarPath/')
    ? inaraAvatarImage(
        Uri.https('inara.cz', path.substring(inaraAvatarPath.length)),
      )
    : null;

/// The profile lookups waiting for their turn at Inara, which takes two
/// requests a minute at the most - the uploads of the player included.
int _waiting = 0;

/// At most this many lookups wait at once: more would hold up the uploads
/// for minutes. Those refused are asked again when they are next wanted.
const _maxWaiting = 3;

/// What Inara shows of the commander [name], as JSON of [InaraCommander];
/// `null` if Inara knows no commander of that name. Asked with the key of
/// the player, else with the generic key of E.D.N.A. (read-only), and kept
/// for `inaraCacheTtl` - the answer that there is none too.
///
/// Throws if there is no key, or Inara did not answer.
Future<Map<String, Object?>?> fetchInaraCommander(final String name) async {
  final settings = EdnaAppSettings();
  final own = settings.inaraApiKey ?? '';
  final key = own.isNotEmpty ? own : settings.inaraGenericApiKey ?? '';
  if (key.isEmpty) throw StateError('No Inara key to ask with.');
  if (_waiting >= _maxWaiting) throw ClientException('Inara is busy.');
  _waiting++;
  final api = InaraApi(apiKey: key, cache: InaraCache(), readOnly: own.isEmpty);
  try {
    // Not about the player: no commander in the header.
    final reply = await api.query('getCommanderProfile', {
      'searchName': name,
    }, anonymous: true);
    if (reply == null) throw ClientException('Inara did not answer.');
    final data = reply.data;
    // 202 brings only names like it, 204 nothing.
    if (reply.status != 200 || data is! Map) return null;
    final found = data['commanderName'] ?? data['userName'];
    Uri? uri(final String key) => switch (data[key]) {
      final String text when text.isNotEmpty => Uri.tryParse(text),
      _ => null,
    };
    return InaraCommander(
      name: found is String ? found : name,
      avatar: uri('avatarImageURL'),
      url: uri('inaraURL'),
    ).toJson();
  } finally {
    _waiting--;
    api.close();
  }
}
