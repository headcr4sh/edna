import 'package:edna/cargo/cargo_model.dart' show commoditySymbol;
import 'package:edna/carrier/carrier_orders.dart';
import 'package:edna/carrier/carrier_tracker.dart';
import 'package:edna/carrier/fleet_carrier_snapshot.dart';
import 'package:edna/codex/codex.dart' show commodityNameOf;
import 'package:edna/codex/fdev_catalogue.dart' show fdevCommodities;
import 'package:edna/data/remote_data.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show showSystemOnGalaxyMap;
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/carrier_history_page.dart';
import 'package:edna/status/carrier_labels.dart';
import 'package:edna/status/carrier_refresh.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/widgets/stacked_bar.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';

enum CarrierTab { overview, cargo, market, bartender, finance, history }

class CarrierPage extends StatelessWidget {
  const CarrierPage({super.key, this.tab = CarrierTab.overview});

  final CarrierTab tab;

  @override
  Widget build(final BuildContext context) => ValueListenableBuilder(
    valueListenable: SessionStorage().carrierPart.view,
    builder: (context, state, _) => state.loading
        ? const Center(child: EliteSpinner(size: 80))
        : CarrierView(
            carrier: state.carrier,
            snapshot: state.snapshot,
            tab: tab,
            onShowSystem: showSystemOnGalaxyMap,
          ),
  );
}

class CarrierView extends StatelessWidget {
  const CarrierView({
    super.key,
    required this.carrier,
    this.snapshot,
    this.tab = CarrierTab.overview,
    this.onShowSystem,
    this.now,
  });

  final CarrierState carrier;
  final FleetCarrierSnapshot? snapshot;
  final CarrierTab tab;
  final void Function(String system)? onShowSystem;

  /// The time to count down from; the clock if not given.
  final DateTime? now;

  TextStyle get _valueStyle => TextStyle(
    color: EdnaTheme.orange,
    fontWeight: FontWeight.bold,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  Widget _row(
    final String label,
    final String? value, {
    final Key? key,
    final Widget? leading,
    final Widget? trailing,
  }) => value == null
      ? const SizedBox.shrink()
      : Padding(
          key: key,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              ?leading,
              Expanded(child: Text(label)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: _valueStyle,
                ),
              ),
              ?trailing,
            ],
          ),
        );

  static String? _credits(Object? credits) =>
      credits is int ? formatCredits(credits) : null;

  static String? _docking(String? access) => switch (access) {
    'all' => tr('Everyone'),
    'none' => tr('Nobody'),
    'friends' => tr('Friends'),
    'squadron' => tr('Squadron'),
    'squadronfriends' => tr('Squadron & friends'),
    _ => access,
  };

  Widget _note(
    String message, {
    IconData icon = Icons.info_outline,
    bool warning = false,
  }) {
    final colour = warning ? EdnaTheme.warn : EdnaTheme.info;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: colour),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: TextStyle(color: colour)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(final BuildContext context) {
    if (!carrier.isKnown) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            tr(
              'No fleet carrier known yet. Open the carrier management in the game.',
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (tab == CarrierTab.overview && carrier.jump != null && now == null) {
      return StreamBuilder<int>(
        stream: Stream.periodic(const Duration(seconds: 1), (i) => i),
        builder: (context, _) => _content(context, DateTime.now()),
      );
    }
    final market = carrier.id;
    if (tab == CarrierTab.history) {
      if (market == null) {
        return Center(child: Text(tr('No carrier events recorded.')));
      }
      return CarrierHistoryPage(
        key: ValueKey(market),
        market: market,
        revision: snapshot?.historyRevision ?? 0,
        onShowSystem: onShowSystem,
      );
    }
    return _content(context, now ?? DateTime.now());
  }

  Widget _content(BuildContext context, DateTime at) {
    final info = snapshot;
    final details = info?.details ?? const {};
    final panels = switch (tab) {
      CarrierTab.overview => [
        EdnaPanel(children: [CarrierRefresh(lastRefresh: info?.frontierAt)]),
        _overview(at),
        _jump(at),
        if (carrier.services.any((service) => service.activated)) _services(),
      ],
      CarrierTab.cargo => [
        _capacity(info),
        _cargo(context, info),
        if (info != null && info.cargoDisagrees) _cargoWarning(info),
      ],
      CarrierTab.market => _orderPanels(info),
      CarrierTab.bartender => _bartender(info, details),
      CarrierTab.finance => _finance(details),
      CarrierTab.history => const <Widget>[],
    };
    return ListView(
      key: PageStorageKey('carrier-scroll-${tab.name}'),
      padding: const EdgeInsets.all(12),
      children: [
        for (final panel in panels)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: panel),
      ],
    );
  }

  Widget _overview(DateTime at) {
    final c = carrier;
    final system = c.systemAt(at);
    final info = snapshot;
    return EdnaPanel(
      title: tr('Carrier details'),
      children: [
        InkWell(
          onTap: system == null ? null : () => onShowSystem?.call(system),
          child: _row(
            tr('In system'),
            system,
            key: const ValueKey('carrier-system'),
          ),
        ),
        if (c.tritium case final int fuel)
          _row(tr('Tritium depot'), '${formatNumber(fuel)} t'),
        _row(
          tr('Jump range'),
          c.jumpRange == null
              ? null
              : '${c.jumpRange!.toStringAsFixed(1)} ${tr('ly')}',
        ),
        _row(tr('Docking access'), _docking(c.dockingAccess)),
        if (c.allowNotorious case final bool allowed)
          _row(tr('Notorious players allowed'), allowed ? tr('Yes') : tr('No')),
        _row(tr('Livery theme'), info?.details['theme']?.toString()),
      ],
    );
  }

  Widget _jump(DateTime at) {
    final c = carrier;
    final plan = c.pendingJump(at);
    return EdnaPanel(
      title: tr('Jump'),
      children: [
        if (plan == null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              tr('No jump requested.'),
              key: const ValueKey('carrier-no-jump'),
            ),
          )
        else
          ListTile(
            key: const ValueKey('carrier-jump'),
            leading: Icon(Icons.rocket_launch, color: EdnaTheme.orange),
            title: Text(tr('Jump to {system}', {'system': plan.system})),
            subtitle: Text(
              tr('departs in {time}', {
                'time': formatCountdown(plan.departure.difference(at)),
              }),
            ),
            onTap: () => onShowSystem?.call(plan.system),
          ),
        if (c.pendingDecommission)
          _note(
            c.decommission == null
                ? tr('Decommissioning is pending.')
                : tr('Decommissioning: scrapped {time}', {
                    'time': formatDateTime(c.decommission!),
                  }),
            icon: Icons.warning_amber,
            warning: true,
          ),
      ],
    );
  }

  Widget _capacity(FleetCarrierSnapshot? info) {
    final total = carrier.spaceTotal;
    final packs = carrier.spacePacks;
    final modules = info?.modulePackSpace ?? (packs == 0 ? 0 : null);
    final ships = info?.shipPackSpace ?? (packs == 0 ? 0 : null);
    final reserved = carrier.spaceReserved;
    final installed = {
      for (final service in carrier.services)
        if (service.activated) service.role.toLowerCase(),
    };
    final buckets = [
      (
        tr('Installed Services'),
        carrier.spaceServices,
        const Color(0xff39d26a),
      ),
      if ((modules == null || ships == null) && (packs ?? 0) != 0)
        (tr('Modules/Ships'), packs, const Color(0xffff7900))
      else ...[
        if ((modules ?? 0) != 0 || installed.contains('outfitting'))
          (tr('Modules'), modules, const Color(0xffff7900)),
        if ((ships ?? 0) != 0 || installed.contains('shipyard'))
          (tr('Ships'), ships, const Color(0xffdc4700)),
      ],
      if ((reserved ?? 0) != 0 ||
          installed.contains('commodities') ||
          installed.contains('blackmarket'))
        (tr('Buy orders'), reserved, const Color(0xff229cff)),
      (tr('Cargo'), info?.cargoTotal, const Color(0xffffd339)),
      (tr('Free space'), carrier.spaceFree, const Color(0xff8a8a8a)),
    ];
    String amountText(int? space) => space == null ? '—' : formatNumber(space);
    return EdnaPanel(
      key: const ValueKey('carrier-capacity'),
      title: tr('Capacity'),
      trailing: Padding(
        padding: const EdgeInsets.only(right: 16),
        child: Text(
          amountText(total),
          textAlign: TextAlign.end,
          style: _valueStyle,
        ),
      ),
      children: [
        for (final (label, amount, color) in buckets)
          _row(
            label,
            amountText(amount),
            leading: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(dimension: 10, child: ColoredBox(color: color)),
                SizedBox(
                  width: 44,
                  child: Text(
                    total != null && total > 0 && amount != null
                        ? '${(100 * amount / total).round()}%'
                        : '—',
                    textAlign: TextAlign.end,
                  ),
                ),
                const SizedBox(width: 12),
              ],
            ),
          ),
        if (total != null && total > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: StackedBar(
              key: const ValueKey('carrier-capacity-bar'),
              height: 14,
              parts: [
                for (final (_, amount, color) in buckets)
                  if (amount != null && amount > 0) (amount / total, color),
              ],
            ),
          ),
      ],
    );
  }

  Widget _cargo(BuildContext context, FleetCarrierSnapshot? info) {
    Widget button([String? symbol]) => IconButton(
      icon: Icon(symbol == null ? Icons.add : Icons.edit_outlined, size: 18),
      tooltip: symbol == null ? tr('Add commodity') : tr('Edit quantity'),
      visualDensity: VisualDensity.compact,
      onPressed: carrier.id == null || info == null
          ? null
          : () => _editCargo(context, info, symbol),
    );
    final entries = (info?.cargo.entries.toList() ?? <MapEntry<String, int>>[])
      ..sort((a, b) => _commodity(a.key).compareTo(_commodity(b.key)));
    return EdnaPanel(
      key: const ValueKey('carrier-cargo'),
      title: tr('Cargo'),
      children: [
        if (entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(tr('None')),
          ),
        for (final entry in entries)
          _row(
            _commodity(entry.key),
            formatNumber(entry.value),
            key: ValueKey('carrier-stock-${entry.key}'),
            trailing: button(entry.key),
          ),
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Align(alignment: Alignment.centerRight, child: button()),
        ),
      ],
    );
  }

  Future<void> _editCargo(
    BuildContext context,
    FleetCarrierSnapshot info,
    String? symbol,
  ) async {
    final edit = await showDialog<(String, int)>(
      context: context,
      builder: (_) => _CargoDialog(info, symbol),
    );
    if (edit == null) return;
    try {
      final saved = await RemoteData.instance.get(DataKind.editCarrierCargo, {
        'market': carrier.id,
        'symbol': edit.$1,
        'expected': info.cargo[edit.$1] ?? 0,
        'quantity': edit.$2,
      });
      if (saved == true) return;
    } on Object {
      // The server may have disconnected while the dialog was open.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('Could not update cargo. Check the current stock.')),
        ),
      );
    }
  }

  Widget _cargoWarning(FleetCarrierSnapshot info) => EdnaPanel(
    key: const ValueKey('carrier-cargo-mismatch'),
    title: tr('Cargo discrepancy'),
    children: [
      if (info.cargoTotal case final int reported
          when reported != info.listedCargo)
        _note(
          tr(
            'Recorded stock adds up to {listed}. The journal reports {reported}.',
            {
              'listed': formatNumber(info.listedCargo),
              'reported': formatNumber(reported),
            },
          ),
          icon: Icons.warning_amber,
          warning: true,
        ),
      if (info.cargo.values.any((quantity) => quantity < 0))
        _note(
          tr('Some commodities have negative quantities.'),
          icon: Icons.warning_amber,
          warning: true,
        ),
      CarrierRefresh(label: tr('Reload')),
    ],
  );

  List<Widget> _bartender(
    FleetCarrierSnapshot? info,
    Map<String, Object?> details,
  ) {
    final locker = _map(details['carrierLocker']);
    return [
      ..._orderPanels(info, bartender: true),
      EdnaPanel(
        title: tr('Bartender inventory'),
        children: [
          if (!locker.values.any((value) => value is List && value.isNotEmpty))
            _note(tr('No bartender inventory recorded.'))
          else
            for (final (key, label) in [
              ('assets', 'Assets'),
              ('goods', 'Goods'),
              ('data', 'Data'),
            ])
              if (locker[key] case final List<Object?> items
                  when items.isNotEmpty)
                ExpansionTile(
                  key: PageStorageKey('carrier-locker-$key'),
                  title: Text(tr(label)),
                  children: [
                    for (final item in items)
                      if (item case {
                        'locName': final String name,
                        'quantity': final int count,
                      })
                        _row(name, formatNumber(count)),
                  ],
                ),
        ],
      ),
    ];
  }

  static Map<Object?, Object?> _map(Object? value) =>
      value is Map<Object?, Object?> ? value : const {};
  static String _commodity(String symbol) =>
      tr(commodityNameOf(commoditySymbol(symbol)) ?? symbol);

  List<Widget> _orderPanels(
    FleetCarrierSnapshot? info, {
    bool bartender = false,
  }) {
    final regular = bartender
        ? CarrierMarket.bartender
        : CarrierMarket.commodity;
    String name(CarrierOrder order) =>
        bartender ? order.name ?? order.symbol : _commodity(order.symbol);
    final rows = [
      for (final order in info?.orders[regular] ?? const <CarrierOrder>[])
        (name(order), order, false),
      if (!bartender)
        for (final order
            in info?.orders[CarrierMarket.blackMarket] ??
                const <CarrierOrder>[])
          if (order.buy || carrier.blackMarketOpen) (name(order), order, true),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return [
      for (final buy in [false, true])
        EdnaPanel(
          title: buy ? tr('Buy orders') : tr('Sell orders'),
          children: [
            if (!rows.any((row) => row.$2.buy == buy))
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Text(tr('None')),
              ),
            for (final (label, order, blackMarket) in rows)
              if (order.buy == buy)
                _row(
                  blackMarket ? '$label · ${tr('Black market')}' : label,
                  [
                    formatNumber(order.quantity),
                    ?_credits(order.price),
                  ].join(' · '),
                ),
          ],
        ),
    ];
  }

  Widget _services() => EdnaPanel(
    title: tr('Services'),
    children: [
      for (final service in carrier.services)
        if (service.activated)
          Row(
            key: ValueKey('service-${service.role}'),
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: carrierServiceTitle(service.role)),
                        if (service.enabled == false)
                          TextSpan(
                            text: ' (${tr('Suspended')})',
                            style: TextStyle(color: EdnaTheme.warn),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (service.enabled != false)
                if (service.crewName case final String name)
                  Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: Text(name),
                  ),
            ],
          ),
    ],
  );

  Widget _tariffs() {
    String label(String key) => carrierServiceTitle(key);
    final rates = carrier.serviceTariffs.entries.toList()
      ..sort((a, b) => label(a.key).compareTo(label(b.key)));
    return EdnaPanel(
      title: tr('Service tariffs'),
      children: [
        for (final rate in rates) _row(label(rate.key), '${rate.value} %'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Text(
            tr(
              'A tariff is a surcharge visitors pay for services such as refuelling or repairs. Each service can have its own rate.',
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _finance(Map<String, Object?> details) {
    final finance = _map(details['finance']);
    return [
      EdnaPanel(
        title: tr('Finance'),
        children: [
          _row(tr('Balance'), _credits(carrier.balance)),
          _row(tr('Reserve'), _credits(carrier.reserve)),
          _row(tr('Available'), _credits(carrier.available)),
        ],
      ),
      _tariffs(),
      if (finance['maintenance'] is int)
        EdnaPanel(
          title: tr('Weekly upkeep'),
          children: [
            _row(tr('Weekly upkeep'), _credits(finance['maintenance'])),
            _row(tr('Base upkeep'), _credits(finance['coreCost'])),
            _row(tr('Service upkeep'), _credits(finance['servicesCost'])),
            _row(tr('Jump costs'), _credits(finance['jumpsCost'])),
            _row(tr('Lifetime upkeep'), _credits(finance['maintenanceToDate'])),
          ],
        ),
      if (details['marketFinances'] is Map ||
          details['blackmarketFinances'] is Map)
        EdnaPanel(
          title: tr('Market finances'),
          children: [
            _row(
              tr('Market profit'),
              _credits(_map(details['marketFinances'])['allTimeProfit']),
            ),
            _row(
              tr('Black market profit'),
              _credits(_map(details['blackmarketFinances'])['allTimeProfit']),
            ),
            _row(
              tr('Allocated to buy orders'),
              _credits(
                _map(
                  details['marketFinances'],
                )['balanceAllocForPurchaseOrders'],
              ),
            ),
          ],
        ),
    ];
  }
}

class _CargoDialog extends StatefulWidget {
  const _CargoDialog(this.info, this.symbol);
  final FleetCarrierSnapshot info;
  final String? symbol;

  @override
  State<_CargoDialog> createState() => _CargoDialogState();
}

class _CargoDialogState extends State<_CargoDialog> {
  late String? _symbol = widget.symbol;
  late final _options = [
    for (final item in fdevCommodities)
      (symbol: item.symbol, label: CarrierView._commodity(item.symbol)),
  ]..sort((a, b) => a.label.compareTo(b.label));
  late final _quantity = TextEditingController(
    text: widget.info.cargo[_symbol]?.toString() ?? '',
  );
  final _focus = FocusNode();

  @override
  void dispose() {
    _quantity.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _select(String? symbol) {
    if (_symbol == symbol) return;
    setState(() {
      _symbol = symbol;
      _quantity.text = widget.info.cargo[symbol]?.toString() ?? '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final symbol = _symbol;
    final quantity = int.tryParse(_quantity.text);
    final valid =
        symbol != null &&
        quantity != null &&
        quantity >= 0 &&
        quantity <= (widget.info.carrier.spaceTotal ?? 25000) &&
        quantity != (widget.info.cargo[symbol] ?? 0);
    void submit() {
      if (valid) Navigator.pop(context, (symbol, quantity));
    }

    return AlertDialog(
      title: Text(
        widget.symbol == null
            ? tr('Add commodity')
            : CarrierView._commodity(widget.symbol!),
      ),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.symbol == null) ...[
              Autocomplete<({String symbol, String label})>(
                displayStringForOption: (item) => item.label,
                optionsBuilder: (value) {
                  final query = value.text.trim().toLowerCase();
                  return _options.where(
                    (item) => item.label.toLowerCase().contains(query),
                  );
                },
                onSelected: (item) {
                  _select(item.symbol);
                  _focus.requestFocus();
                },
                fieldViewBuilder: (context, controller, focus, select) =>
                    TextField(
                      controller: controller,
                      focusNode: focus,
                      decoration: InputDecoration(
                        labelText: tr('Commodity'),
                        suffixIcon: const Icon(Icons.arrow_drop_down),
                      ),
                      onChanged: (value) => _select(
                        _options
                            .where(
                              (item) =>
                                  item.label.toLowerCase() ==
                                  value.trim().toLowerCase(),
                            )
                            .firstOrNull
                            ?.symbol,
                      ),
                      onSubmitted: (_) => select(),
                    ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _quantity,
              focusNode: _focus,
              autofocus: widget.symbol != null,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(labelText: tr('Quantity')),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton(onPressed: valid ? submit : null, child: Text(tr('Save'))),
      ],
    );
  }
}
