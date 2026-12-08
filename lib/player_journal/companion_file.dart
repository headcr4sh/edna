/// The JSON files the game writes next to the journal.
///
/// Except for [status], each of them is rewritten right before a journal event
/// announces it (see `JournalEventDefinition.companionFile`). That event then
/// carries little or nothing, which keeps the journal small: the market, the
/// plotted route or the ship locker are only in the file.
enum CompanionFile {
  /// Rewritten many times a second while the game runs, without a journal
  /// event: it is watched, see `PlayerJournal.status`.
  status('Status.json'),
  cargo('Cargo.json'),
  market('Market.json'),
  navRoute('NavRoute.json'),
  modulesInfo('ModulesInfo.json'),
  outfitting('Outfitting.json'),
  shipyard('Shipyard.json'),
  backpack('Backpack.json'),
  shipLocker('ShipLocker.json'),
  fcMaterials('FCMaterials.json');

  /// The name of the file in the journal directory.
  final String fileName;

  const CompanionFile(this.fileName);
}
