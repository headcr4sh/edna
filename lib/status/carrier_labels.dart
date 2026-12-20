import 'package:edna/l10n/tr.dart';

/// Localized name of a service as named by CarrierStats or TaxRate_*.
String carrierServiceTitle(String role) => switch (role.toLowerCase()) {
  'pioneersupplies' => tr('Pioneer Supplies'),
  'refuel' => tr('Refuel'),
  'repair' => tr('Repair'),
  'rearm' => tr('Rearm'),
  'shipyard' => tr('Shipyard'),
  'outfitting' => tr('Outfitting'),
  _ => tr(role.replaceAllMapped(RegExp(r'(?<=[a-z])(?=[A-Z])'), (_) => ' ')),
};
