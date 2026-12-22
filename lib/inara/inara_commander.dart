import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/commander_match.dart' show commanderKey, sameCommander;
import 'package:edna/network/remote_image.dart' show RemoteImage;
import 'package:http/http.dart' show ClientException;

import 'inara_api.dart' show InaraApi, InaraReply;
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
/// the player, else - without one, or when Inara refused it - with the
/// generic key of E.D.N.A. (read-only), and kept for `inaraCacheTtl` - the
/// answer that there is none too.
///
/// With [own], [name] is the player: whose their key is tells the same
/// without a search, and was asked already when their data is uploaded.
///
/// Throws if there is no key, or Inara did not answer.
Future<Map<String, Object?>?> fetchInaraCommander(
  final String name, {
  final bool own = false,
}) async {
  final settings = EdnaAppSettings();
  final ownKey = settings.inaraApiKey ?? '';
  final genericKey = settings.inaraGenericApiKey ?? '';
  if (ownKey.isEmpty && genericKey.isEmpty) {
    throw StateError('No Inara key to ask with.');
  }
  if (_waiting >= _maxWaiting) throw ClientException('Inara is busy.');
  _waiting++;
  try {
    final search = {'searchName': commanderKey(name)};
    if (ownKey.isNotEmpty &&
        (genericKey.isEmpty || !InaraApi.wasRefused(ownKey))) {
      for (final question in [if (own) const <String, Object?>{}, search]) {
        final reply = await _askProfile(ownKey, question);
        if (_profileOf(reply, name) case final found?) return found.toJson();
        // Refused: with this key, Inara would refuse the next one as well.
        if (reply.status >= 400) break;
        if (question == search) return null;
      }
      if (genericKey.isEmpty) return null;
    }
    final reply = await _askProfile(genericKey, search, readOnly: true);
    return _profileOf(reply, name)?.toJson();
  } finally {
    _waiting--;
  }
}

Future<InaraReply> _askProfile(
  final String key,
  final Map<String, Object?> data, {
  final bool readOnly = false,
}) async {
  final api = InaraApi(apiKey: key, cache: InaraCache(), readOnly: readOnly);
  try {
    // Not about the player: no commander in the header.
    final reply = await api.query('getCommanderProfile', data, anonymous: true);
    // After a refusal Inara is given a rest; the next lookup after it goes
    // out with the generic key, see `InaraApi.wasRefused`.
    if (reply == null) throw ClientException('Inara did not answer.');
    return reply;
  } finally {
    api.close();
  }
}

/// The profile in [reply] if it is the one of [name]: where Inara finds no
/// such commander, it may answer with another of a similar name. A warning
/// (202, e.g. that there are more of similar names) does not matter then.
InaraCommander? _profileOf(final InaraReply reply, final String name) {
  final data = reply.data;
  if (!reply.isOk || data is! Map) return null;
  String? text(final String key) => switch (data[key]) {
    final String text when text.isNotEmpty => text,
    _ => null,
  };
  Uri? uri(final String key) => switch (text(key)) {
    final text? => Uri.tryParse(text),
    null => null,
  };
  final found = text('commanderName') ?? text('userName');
  if (found == null || !sameCommander(found, name)) return null;
  return InaraCommander(
    name: found,
    avatar: uri('avatarImageURL'),
    url: uri('inaraURL'),
  );
}
