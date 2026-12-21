import 'package:edna/colonisation/colonisation_tracker.dart'
    show ConstructionDepot;
import 'package:edna/colonisation/raven_colonial.dart';
import 'package:edna/l10n/tr.dart';
import 'package:material_ui/material_ui.dart';

/// Confirms a new Raven project or a link to a planned site.
class RavenRegistrationDialog extends StatefulWidget {
  const RavenRegistrationDialog({
    super.key,
    required this.depot,
    required this.load,
    required this.submit,
  });

  final ConstructionDepot depot;
  final Future<RavenRegistration> Function(ConstructionDepot) load;
  final RavenRegistrationSubmit submit;

  @override
  State<RavenRegistrationDialog> createState() =>
      _RavenRegistrationDialogState();
}

class _RavenRegistrationDialogState extends State<RavenRegistrationDialog> {
  late final _name = TextEditingController(
    text: widget.depot.station?.replaceFirst(
      RegExp(r'^(Orbital|Planetary) Construction Site:\s*'),
      '',
    ),
  );
  late Future<RavenRegistration> _answer = _load();
  String? _buildType;
  String? _planId;
  String? _error;
  bool _saving = false;

  Future<RavenRegistration> _load() async {
    final options = await widget.load(widget.depot);
    if (options.project case final project? when mounted) {
      Navigator.of(context).pop(project);
    }
    return options;
  }

  Future<void> _register() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final project = await widget.submit(
        widget.depot,
        buildName: _name.text.trim(),
        buildType: _planId == null ? _buildType : null,
        planId: _planId,
      );
      if (mounted) Navigator.of(context).pop(project);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _message(error);
        _saving = false;
      });
    }
  }

  String _message(final Object error) => switch (error) {
    RavenRegistrationException(reason: 'apiKeyRequired') => tr(
      'Configure a Raven Colonial API key in Preferences',
    ),
    RavenRegistrationException(reason: 'commanderMismatch') => tr(
      'The Raven Colonial API key must match your current commander',
    ),
    RavenRegistrationException(reason: 'liveCommanderRequired') => tr(
      'Registration requires a commander in the Live galaxy',
    ),
    RavenRegistrationException(reason: 'planUnavailable') => tr(
      'The selected Raven Colonial plan is no longer available',
    ),
    RavenRegistrationException(reason: 'architectRequired') => tr(
      'The system architect can create a project here',
    ),
    RavenRegistrationException(reason: 'projectComplete') => tr(
      'Raven Colonial already has a completed project for this site',
    ),
    _ => tr('Could not register this site with Raven Colonial'),
  };

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => PopScope(
    canPop: !_saving,
    child: FutureBuilder<RavenRegistration>(
      future: _answer,
      builder: (context, snapshot) {
        final choices = snapshot.data;
        final loaded = snapshot.connectionState == ConnectionState.done;
        final ready =
            loaded &&
            choices != null &&
            choices.project == null &&
            (choices.canCreate || choices.plans.isNotEmpty);
        return AlertDialog(
          title: Text(tr('Register with Raven')),
          scrollable: true,
          content: SizedBox(
            width: 420,
            child: switch (snapshot) {
              _ when !loaded => const LinearProgressIndicator(),
              AsyncSnapshot(error: final error?) => Text(_message(error)),
              _ when ready => _form(choices),
              _ => Text(tr('The system architect can create a project here')),
            },
          ),
          actions: [
            TextButton(
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
              child: Text(tr('Cancel')),
            ),
            if (loaded && snapshot.hasError)
              TextButton(
                onPressed: () => setState(() => _answer = _load()),
                child: Text(tr('Retry')),
              ),
            if (ready)
              FilledButton(
                onPressed:
                    !_saving &&
                        _name.text.trim().isNotEmpty &&
                        (_planId != null ||
                            (choices.canCreate && _buildType != null))
                    ? _register
                    : null,
                child: Text(tr('Register')),
              ),
          ],
        );
      },
    ),
  );

  Widget _form(final RavenRegistration choices) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.depot.system case final system?) Text(system),
      const SizedBox(height: 8),
      if (choices.plans.isNotEmpty) ...[
        _select(
          label: tr('Raven Colonial plan'),
          options: {
            if (choices.canCreate) '': tr('New project'),
            ...choices.plans,
          },
          value: _planId ?? (choices.canCreate ? '' : null),
          select: (id) => setState(() => _planId = id == '' ? null : id),
        ),
        const SizedBox(height: 12),
      ],
      TextField(
        controller: _name,
        enabled: !_saving,
        decoration: InputDecoration(labelText: tr('Project name')),
        onChanged: (_) => setState(() {}),
      ),
      if (_planId == null && choices.canCreate) ...[
        const SizedBox(height: 12),
        _select(
          label: tr('Build type'),
          options: choices.types,
          value: _buildType,
          select: (type) => setState(() => _buildType = type),
        ),
      ],
      if (_saving) ...[
        const SizedBox(height: 16),
        const LinearProgressIndicator(),
      ],
      if (_error case final error?) ...[
        const SizedBox(height: 12),
        Text(error),
      ],
    ],
  );

  Widget _select({
    required final String label,
    required final Map<String, String> options,
    required final String? value,
    required final ValueChanged<String?> select,
  }) => DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final item in options.entries)
        DropdownMenuItem(
          value: item.key,
          child: Text(item.value, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: _saving ? null : select,
  );
}
