import 'package:edna/status/session_storage.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

/// Builds what shows a part of the [SessionStorage], again only when one of
/// the values it [shows] is another one - not with each event of the journal.
/// [shows] has to name all [builder] reads.
class SessionBuilder extends StatefulWidget {
  const SessionBuilder({
    super.key,
    required this.shows,
    this.also,
    required this.builder,
  });

  final List<Object?> Function(SessionStorage session) shows;

  /// What else to listen to: each of its notifications builds again.
  final Listenable? also;
  final Widget Function(BuildContext context, SessionStorage session) builder;

  @override
  State<SessionBuilder> createState() => _SessionBuilderState();
}

class _SessionBuilderState extends State<SessionBuilder> {
  final _session = SessionStorage();

  /// What was there when it was built last.
  List<Object?> _shown = const [];

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSession);
  }

  @override
  void dispose() {
    _session.removeListener(_onSession);
    super.dispose();
  }

  void _onSession() {
    if (!listEquals(widget.shows(_session), _shown)) setState(() {});
  }

  Widget _build(final BuildContext context) {
    _shown = widget.shows(_session);
    return widget.builder(context, _session);
  }

  @override
  Widget build(final BuildContext context) => switch (widget.also) {
    null => _build(context),
    final also => ListenableBuilder(
      listenable: also,
      builder: (final context, _) => _build(context),
    ),
  };
}
