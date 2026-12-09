/// The page of the commander [name] at gankers.org, a kill board of player
/// versus player fights; `null` for a name which cannot be one.
///
/// The link is opened by the player in their browser (gankers.org lets no
/// program read its pages, see doc/gankers-org.md). Scheme and host are fixed
/// and the name is one percent-encoded path segment, so whatever a name holds
/// - it comes from the journal, i.e. from other players - it cannot change
/// where the link goes: no other scheme (`javascript:`), host, path, query or
/// fragment. Names which could only be meant to try are refused outright.
Uri? gankersOrgUrl(final String name) {
  final n = name.trim();
  if (n.isEmpty ||
      n.length > 64 ||
      n == '.' ||
      n == '..' ||
      n.contains(RegExp(r'[\x00-\x1f\x7f/\\]'))) {
    return null;
  }
  return Uri(
    scheme: 'https',
    host: 'gankers.org',
    pathSegments: ['elite', 'cmdrs', n],
  );
}
