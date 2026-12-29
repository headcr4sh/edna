import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/detail_facts.dart';
import 'package:material_ui/material_ui.dart';

/// Each menu action keeps the revision the player saw when opening the menu,
/// even if another client changes the plan while a dialog is open.
class BlueprintMenu extends StatelessWidget {
  const BlueprintMenu({
    super.key,
    required this.plan,
    required this.bodies,
    required this.request,
  });

  final ColonyPlan plan;
  final List<SystemBody> bodies;
  final Future<ColonyPlan?> Function(Map<String, Object?> params) request;

  Future<ColonyPlan?> _run(
    String action, {
    int? id,
    String? name,
    String? token,
  }) => request({
    'blueprint': action,
    'revision': plan.revision,
    'id': ?id,
    'name': ?name,
    'token': ?token,
  });

  @override
  Widget build(BuildContext context) {
    final active = plan.savedPlans
        .where((p) => p.id == plan.activeId)
        .firstOrNull;
    final status = [
      ?active?.name,
      if (plan.dirty) tr('Unsaved changes'),
    ].join(' · ');
    final hasPlans = plan.savedPlans.isNotEmpty;
    return PopupMenuButton<VoidCallback>(
      enabled: plan.revision.isNotEmpty,
      tooltip: [tr('Plans'), if (status.isNotEmpty) status].join(' · '),
      icon: Icon(Icons.folder_open, color: plan.dirty ? EdnaTheme.warn : null),
      onSelected: (action) {
        if (context.mounted) action();
      },
      itemBuilder: (_) => [
        if (status.isNotEmpty)
          PopupMenuItem(
            enabled: false,
            child: Text(
              status,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: plan.dirty
                    ? EdnaTheme.warn
                    : EdnaTheme.textMediumEmphasis,
              ),
            ),
          ),
        PopupMenuItem(
          value: () =>
              active == null ? _name(context) : _run('save', id: active.id),
          child: Text(tr('Save plan')),
        ),
        PopupMenuItem(
          value: () => _name(context),
          child: Text(tr('Save plan as…')),
        ),
        PopupMenuItem(
          enabled: hasPlans,
          value: () => _choose(context, manage: false),
          child: Text(tr('Load plan…')),
        ),
        PopupMenuItem(
          enabled: hasPlans,
          value: () => _choose(context, manage: true),
          child: Text(tr('Manage plans…')),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: () => _reset(context),
          child: Text(tr('Reset planning')),
        ),
      ],
    );
  }

  Future<void> _name(BuildContext context, [SavedPlan? original]) async {
    var name = original?.name ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final duplicate = plan.savedPlans.any(
            (p) =>
                p.id != original?.id &&
                p.name.toLowerCase() == name.toLowerCase(),
          );
          final valid = name.isNotEmpty && name != original?.name && !duplicate;
          void submit() {
            if (valid) Navigator.pop(context, name);
          }

          return AlertDialog(
            title: Text(original == null ? tr('Save plan') : tr('Rename plan')),
            content: TextFormField(
              autofocus: true,
              initialValue: original?.name,
              decoration: InputDecoration(
                labelText: tr('Name'),
                errorText: duplicate
                    ? tr('This name is already in use in this system.')
                    : null,
                errorMaxLines: 3,
              ),
              onChanged: (value) => update(() => name = value.trim()),
              onFieldSubmitted: (_) => submit(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(tr('Cancel')),
              ),
              TextButton(
                onPressed: valid ? submit : null,
                child: Text(original == null ? tr('Save') : tr('Rename')),
              ),
            ],
          );
        },
      ),
    );
    if (result != null && context.mounted) {
      await _run(
        original == null ? 'save' : 'rename',
        id: original?.id,
        name: result,
      );
    }
  }

  Future<void> _choose(BuildContext context, {required bool manage}) async {
    final action = await showDialog<VoidCallback>(
      context: context,
      builder: (dialog) {
        void choose(VoidCallback run) => Navigator.pop(dialog, run);
        return AlertDialog(
          title: Text(manage ? tr('Manage plans') : tr('Load plan')),
          scrollable: true,
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final p in plan.savedPlans)
                  InkWell(
                    onTap: manage
                        ? null
                        : () => choose(() => _load(context, p)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.name,
                                  style: Theme.of(dialog).textTheme.bodyMedium,
                                ),
                                Text(
                                  formatDateTime(p.updated),
                                  style: Theme.of(dialog).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (p.id == plan.activeId)
                            const Icon(Icons.check, size: 18),
                          if (manage) ...[
                            IconButton(
                              tooltip: tr('Rename'),
                              icon: const Icon(Icons.edit),
                              onPressed: () => choose(() => _name(context, p)),
                            ),
                            IconButton(
                              tooltip: tr('Delete'),
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () =>
                                  choose(() => _delete(context, p)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: Text(tr('Close')),
            ),
          ],
        );
      },
    );
    if (context.mounted) action?.call();
  }

  Future<bool> _confirm(
    BuildContext context,
    String action,
    List<Widget> details, {
    bool replacesPlan = false,
  }) async =>
      await showDialog<bool>(
            context: context,
            builder: (dialog) => AlertDialog(
              title: Text(action),
              scrollable: true,
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (replacesPlan && plan.dirty) ...[
                      Text(
                        tr('Unsaved changes will be lost.'),
                        style: TextStyle(color: EdnaTheme.warn),
                      ),
                      EdnaTheme.blockGap,
                    ],
                    ...details,
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: Text(tr('Cancel')),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: Text(action),
                ),
              ],
            ),
          ) ==
          true &&
      context.mounted;

  Future<void> _delete(BuildContext context, SavedPlan p) async {
    if (await _confirm(context, tr('Delete'), [
      Text(tr('Delete saved plan “{name}”?', {'name': p.name})),
    ])) {
      await _run('delete', id: p.id);
    }
  }

  Future<void> _reset(BuildContext context) async {
    if (await _confirm(context, tr('Reset planning'), [
      Text(
        tr('Remove all planned facilities and demolitions from this system?'),
      ),
    ], replacesPlan: true)) {
      await _run('reset');
    }
  }

  Future<void> _load(BuildContext context, SavedPlan p) async {
    final preview = (await _run('preview', id: p.id))?.preview;
    if (preview == null || !context.mounted) return;
    if (await _confirm(context, tr('Load plan'), [
      Text(p.name),
      EdnaTheme.blockGap,
      DetailRow(tr('Matched stations'), '${preview.stations}', wideLabel: true),
      DetailRow(
        tr('Matched construction sites'),
        '${preview.sites}',
        wideLabel: true,
      ),
      DetailRow(tr('Planned facilities'), '${preview.builds}', wideLabel: true),
      DetailRow(
        tr('Planned demolitions'),
        '${preview.demolitions}',
        wideLabel: true,
      ),
      if (preview.conflicts.isNotEmpty) DetailHeading(tr('Conflicts')),
      for (final conflict in preview.conflicts) ...[
        EdnaTheme.rowGap,
        Text(_location(conflict), style: TextStyle(color: EdnaTheme.warn)),
        Text(_reason(conflict), style: Theme.of(context).textTheme.bodySmall),
      ],
    ], replacesPlan: true)) {
      await _run('load', id: p.id, token: preview.token);
    }
  }

  String _location(PlanConflict c) {
    final body = c.parentId == null
        ? null
        : bodies.where((b) => b.id == c.parentId).firstOrNull;
    return [c.name, ?body?.name].join(' · ');
  }

  String _reason(PlanConflict c) => switch (c.reason) {
    'primary' => tr('The current primary port will be kept.'),
    'receiver' => tr('The current link receiver will be kept.'),
    'slots' => tr('No free build slot. This facility will be skipped.'),
    'location' => tr('Build slots unknown. This facility will be skipped.'),
    'renamed' => tr('Will use “{name}” because this name is taken.', {
      'name': c.replacement,
    }),
    'completed' => tr(
      'Visit the completed facility before planning its demolition.',
    ),
    _ => tr('Incomplete facility data. No changes will be made here.'),
  };
}
