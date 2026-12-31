import 'package:edna/earnings/earnings_tracker.dart';

/// What the tables of the `SessionHistoryStore` are told of a game session and
/// its payments, as statements whose first value - the commander - is left
/// out. Reading the same journal again tells the same: a session is known by
/// when it began, a payment by its place in it.
abstract final class SessionLog {
  static int _ms(final DateTime at) => at.millisecondsSinceEpoch;

  /// The session begins, and what an earlier reading made of it is gone.
  static List<(String, List<Object?>)> begin(
    final DateTime started, {
    final String? mode,
    final String? group,
    final int? credits,
  }) => [
    for (final table in const ['credit_transaction_item', 'credit_transaction'])
      (
        'DELETE FROM $table WHERE commander_id = ? AND session = ?',
        [_ms(started)],
      ),
    (
      'INSERT OR REPLACE INTO game_session (commander_id, started_at, '
          'ended_at, mode, private_group, credits) VALUES (?, ?, ?, ?, ?, ?)',
      [_ms(started), _ms(started), mode, group, credits],
    ),
  ];

  /// The last sign of the session was at [ended].
  static (String, List<Object?>) reached(
    final DateTime started,
    final DateTime ended,
  ) => (
    'UPDATE game_session SET ended_at = ?3 '
        'WHERE commander_id = ?1 AND started_at = ?2',
    [_ms(started), _ms(ended)],
  );

  /// The payment [number] of the session.
  static List<(String, List<Object?>)> payment(
    final DateTime started,
    final int number,
    final EarningEntry payment,
    final String? event,
  ) => [
    (
      'INSERT OR REPLACE INTO credit_transaction (commander_id, session, '
          'number, at, event, kind, amount, note) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        _ms(started),
        number,
        _ms(payment.at),
        event,
        payment.kind.name,
        payment.amount,
        payment.note,
      ],
    ),
    for (final (position, item) in payment.commodities.indexed)
      (
        'INSERT OR REPLACE INTO credit_transaction_item (commander_id, '
            'session, number, position, symbol, name, count) '
            'VALUES (?, ?, ?, ?, ?, ?, ?)',
        [_ms(started), number, position, item.symbol, item.name, item.count],
      ),
  ];
}
