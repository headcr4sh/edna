import 'package:edna/l10n/dates.dart';
import 'package:edna/crime/crime_text.dart';
import 'package:edna/crime/crime_tracker.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/galaxy_map/service_search.dart' show ServiceKind;
import 'package:edna/galaxy_map/service_search_sheet.dart';
import 'package:material_ui/material_ui.dart';

/// What the player has to redeem - bounty vouchers, combat bonds - and what
/// they owe - fines, bounties on them - per faction, see `CrimeTracker`.
class CrimePage extends StatelessWidget {
  const CrimePage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) {
          if (session.isLoading) return const EliteSpinner(size: 80);
          return CrimeView(sheet: session.crime);
        },
      ),
    );
  }
}

class CrimeView extends StatelessWidget {
  const CrimeView({super.key, required this.sheet});

  final CrimeSheet sheet;

  @override
  Widget build(final BuildContext context) {
    final s = sheet;
    return ListView(
      key: const PageStorageKey('crime'),
      padding: const EdgeInsets.all(12),
      children: [
        if (s.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              tr(
                'No vouchers, fines or bounties in this session. Vouchers '
                'from sessions before the newest journal are not known.',
              ),
              style: TextStyle(color: EdnaTheme.label),
            ),
          ),
        // Fines and bounties are paid at a Record Cleaner (game 4.5).
        if (s.totalFines > 0 || s.totalBounties > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('nearest-record-cleaner'),
                icon: const Icon(Icons.travel_explore),
                label: Text(tr('Nearest Record Cleaner')),
                onPressed: () => showServiceSearch(
                  context,
                  reference: SessionStorage().galaxyMap?.current?.name,
                  initial: ServiceKind.recordCleaner,
                  colonies: SessionStorage().coloniesEnabled,
                ),
              ),
            ),
          ),
        _Ledger(
          key: const ValueKey('vouchers'),
          title: tr('Bounty vouchers'),
          entries: s.bountyVouchers,
          total: s.totalVouchers,
          color: EdnaTheme.ok,
          empty: tr('No unredeemed bounty vouchers.'),
        ),
        _Ledger(
          key: const ValueKey('bonds'),
          title: tr('Combat bonds'),
          entries: s.combatBonds,
          total: s.totalBonds,
          color: EdnaTheme.ok,
          empty: tr('No unredeemed combat bonds.'),
        ),
        _Ledger(
          key: const ValueKey('fines'),
          title: tr('Fines'),
          entries: s.fines,
          total: s.totalFines,
          color: EdnaTheme.warn,
          empty: tr('No unpaid fines.'),
        ),
        _Ledger(
          key: const ValueKey('bounties'),
          title: tr('Bounties on you'),
          entries: s.bountiesOnYou,
          total: s.totalBounties,
          color: EdnaTheme.danger,
          empty: tr('Nobody has a bounty on you.'),
        ),
        if (s.crimes.isNotEmpty)
          EdnaPanel(
            title: tr('Crimes this session'),
            children: [for (final c in s.crimes.reversed) _CrimeLine(crime: c)],
          ),
      ],
    );
  }
}

class _Ledger extends StatelessWidget {
  const _Ledger({
    super.key,
    required this.title,
    required this.entries,
    required this.total,
    required this.color,
    required this.empty,
  });

  final String title;
  final Map<String, int> entries;
  final int total;
  final Color color;
  final String empty;

  @override
  Widget build(final BuildContext context) {
    final sorted = entries.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return EdnaPanel(
      title: title,
      trailing: total == 0
          ? null
          : Text(
              formatCredits(total),
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
      children: [
        if (sorted.isEmpty)
          Text(empty, style: TextStyle(color: EdnaTheme.label)),
        for (final e in sorted)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(child: Text(e.key)),
                Text(formatCredits(e.value), style: TextStyle(color: color)),
              ],
            ),
          ),
      ],
    );
  }
}

class _CrimeLine extends StatelessWidget {
  const _CrimeLine({required this.crime});

  final Crime crime;

  @override
  Widget build(final BuildContext context) {
    String against(final CrimeJurisdiction j) => [
      j.name,
      if (j.fine != null)
        tr('fine {credits}', {'credits': formatCredits(j.fine!)}),
      if (j.bounty != null)
        tr('bounty {credits}', {'credits': formatCredits(j.bounty!)}),
      if (j.confirmed == false) tr('unconfirmed'),
    ].join(' ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text(
        [
          formatClock(crime.at),
          crimeName(crime.type),
          for (final j in crime.jurisdictions) against(j),
        ].join(' · '),
      ),
    );
  }
}
