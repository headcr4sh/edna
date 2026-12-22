/// Journal events that can change the persistent system survey.
const Set<String> storedScanEvents = {
  'Scan',
  'ScanBaryCentre',
  'FSSBodySignals',
  'SAAScanComplete',
  'SAASignalsFound',
  'ScanOrganic',
  'CodexEntry',
  'FSSDiscoveryScan',
  'FSSAllBodiesFound',
  'DiscoveryScan',
  'NavBeaconScan',
};

/// Observations that can change the permanent station catalogue.
const storedStationEvents = {
  'FSSSignalDiscovered',
  'DockingRequested',
  'DockingGranted',
  'Docked',
  'ApproachSettlement',
  'SupercruiseDestinationDrop',
  'SupercruiseExit',
  'SupercruiseEntry',
};

bool isBeaconScan(final Map<String, dynamic> event) =>
    event['ScanType'] == 'NavBeaconDetail' || event['ScanType'] == 'NavBeacon';
