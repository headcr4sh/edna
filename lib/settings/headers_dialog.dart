import 'package:edna/l10n/tr.dart';
import 'package:material_ui/material_ui.dart';

/// Edits HTTP [headers] as a table of keys and values. Returns the new ones,
/// `null` if the player cancelled.
Future<Map<String, String>?> showHeadersDialog(
  final BuildContext context,
  final Map<String, String> headers,
) => showDialog<Map<String, String>>(
  context: context,
  builder: (_) => _HeadersDialog(headers),
);

class _Row {
  _Row([final String key = '', final String value = ''])
    : key = TextEditingController(text: key),
      value = TextEditingController(text: value);

  final TextEditingController key;
  final TextEditingController value;

  void dispose() {
    key.dispose();
    value.dispose();
  }
}

class _HeadersDialog extends StatefulWidget {
  const _HeadersDialog(this.headers);

  final Map<String, String> headers;

  @override
  State<_HeadersDialog> createState() => _HeadersDialogState();
}

class _HeadersDialogState extends State<_HeadersDialog> {
  late final List<_Row> _rows = [
    for (final e in widget.headers.entries) _Row(e.key, e.value),
    // Somewhere to type right away.
    if (widget.headers.isEmpty) _Row(),
  ];

  /// The values are credentials more often than not.
  bool _hidden = true;

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  // The characters HTTP allows in the name of a header, and in its value.
  static final _key = RegExp(r"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$");
  static final _value = RegExp(r'^[\x20-\x7E]*$');

  String? _keyProblem(final _Row row) {
    final key = row.key.text.trim();
    if (key.isEmpty) {
      return row.value.text.trim().isEmpty ? null : tr('Missing');
    }
    if (!_key.hasMatch(key)) return tr('Not allowed');
    final same = _rows.where(
      (r) => r.key.text.trim().toLowerCase() == key.toLowerCase(),
    );
    return same.length > 1 ? tr('Used twice') : null;
  }

  String? _valueProblem(final _Row row) =>
      _value.hasMatch(row.value.text.trim()) ? null : tr('Not allowed');

  void _remove(final _Row row) {
    setState(() => _rows.remove(row));
    // Its fields are still there until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => row.dispose());
  }

  @override
  Widget build(final BuildContext context) {
    final valid = _rows.every(
      (r) => _keyProblem(r) == null && _valueProblem(r) == null,
    );
    return AlertDialog(
      title: Text(tr('Headers')),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(flex: 2, child: Text(tr('Key'))),
                  const SizedBox(width: 12),
                  Expanded(flex: 3, child: Text(tr('Value'))),
                  IconButton(
                    key: const ValueKey('headers-show'),
                    icon: Icon(
                      _hidden
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    tooltip: _hidden ? tr('Show values') : tr('Hide values'),
                    onPressed: () => setState(() => _hidden = !_hidden),
                  ),
                ],
              ),
              for (final (i, row) in _rows.indexed)
                Padding(
                  key: ObjectKey(row),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          key: ValueKey('header-key-$i'),
                          controller: row.key,
                          autocorrect: false,
                          decoration: InputDecoration(
                            errorText: _keyProblem(row),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 3,
                        child: TextField(
                          key: ValueKey('header-value-$i'),
                          controller: row.value,
                          obscureText: _hidden,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: InputDecoration(
                            errorText: _valueProblem(row),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      IconButton(
                        key: ValueKey('header-remove-$i'),
                        icon: const Icon(Icons.delete_outline),
                        tooltip: tr('Remove'),
                        onPressed: () => _remove(row),
                      ),
                    ],
                  ),
                ),
              TextButton.icon(
                key: const ValueKey('header-add'),
                icon: const Icon(Icons.add),
                label: Text(tr('Add header')),
                onPressed: () => setState(() => _rows.add(_Row())),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('Cancel')),
        ),
        TextButton(
          onPressed: valid
              ? () => Navigator.of(context).pop({
                  for (final row in _rows)
                    if (row.key.text.trim() case final key when key.isNotEmpty)
                      key: row.value.text.trim(),
                })
              : null,
          child: Text(tr('Save')),
        ),
      ],
    );
  }
}
