/// Changes recorded in the owner's carrier journal.
enum CarrierHistoryKind {
  purchase,
  jump,
  service,
  finance,
  settings,
  stock,
  decommission,
}

final class CarrierHistoryEvent {
  const CarrierHistoryEvent(
    this.at,
    this.kind, {
    this.action,
    this.subject,
    this.detail,
    this.amount,
  });

  final DateTime at;
  final CarrierHistoryKind kind;
  final String? action;
  final String? subject;
  final String? detail;
  final int? amount;

  Map<String, Object?> toJson() => {
    'at': at.millisecondsSinceEpoch,
    'kind': kind.name,
    'action': ?action,
    'subject': ?subject,
    'detail': ?detail,
    'amount': ?amount,
  };

  static CarrierHistoryEvent? tryFromJson(Object? value) {
    if (value is! Map ||
        value['at'] is! int ||
        CarrierHistoryKind.values.asNameMap()[value['kind']] == null) {
      return null;
    }
    return CarrierHistoryEvent(
      DateTime.fromMillisecondsSinceEpoch(value['at'] as int, isUtc: true),
      CarrierHistoryKind.values.byName(value['kind'] as String),
      action: value['action'] as String?,
      subject: value['subject'] as String?,
      detail: value['detail'] as String?,
      amount: value['amount'] as int?,
    );
  }

  /// History entries from owner events with an explicit carrier ID.
  static CarrierHistoryEvent? fromOwnerEvent(
    Map<String, dynamic> raw,
    DateTime at,
  ) {
    final event = raw['event'];
    String? string(String key) =>
        raw[key] is String ? raw[key] as String : null;
    int? number(String key) => raw[key] is int ? raw[key] as int : null;
    return switch (event) {
      'CarrierBuy' => CarrierHistoryEvent(
        at,
        CarrierHistoryKind.purchase,
        subject: string('Location'),
        detail: string('Callsign'),
        amount: number('Price'),
      ),
      'CarrierJumpRequest' => CarrierHistoryEvent(
        at,
        CarrierHistoryKind.jump,
        action: 'request',
        subject: string('SystemName'),
        detail: string('Body'),
      ),
      'CarrierJumpCancelled' => CarrierHistoryEvent(
        at,
        CarrierHistoryKind.jump,
        action: 'cancel',
      ),
      'CarrierCrewServices' => CarrierHistoryEvent(
        at,
        CarrierHistoryKind.service,
        action: string('Operation')?.toLowerCase(),
        subject: string('CrewRole'),
        detail: string('CrewName'),
      ),
      'CarrierBankTransfer'
          when number('Deposit') != null || number('Withdraw') != null =>
        CarrierHistoryEvent(
          at,
          CarrierHistoryKind.finance,
          action: raw['Deposit'] != null ? 'deposit' : 'withdraw',
          amount: number('Deposit') ?? number('Withdraw'),
        ),
      'CarrierNameChange' || 'CarrierNameChanged' => CarrierHistoryEvent(
        at,
        CarrierHistoryKind.settings,
        action: 'name',
        subject: string('Name'),
      ),
      'CarrierDockingPermission' => CarrierHistoryEvent(
        at,
        CarrierHistoryKind.settings,
        action: 'docking',
        subject: string('DockingAccess'),
      ),
      'CarrierShipPack' || 'CarrierModulePack' => CarrierHistoryEvent(
        at,
        CarrierHistoryKind.stock,
        action: string('Operation')?.toLowerCase(),
        subject: string('PackTheme'),
        detail: string('PackTier'),
      ),
      'CarrierDecommission' => CarrierHistoryEvent(
        at,
        CarrierHistoryKind.decommission,
        action: 'request',
      ),
      'CarrierCancelDecommission' => CarrierHistoryEvent(
        at,
        CarrierHistoryKind.decommission,
        action: 'cancel',
      ),
      _ => null,
    };
  }
}
