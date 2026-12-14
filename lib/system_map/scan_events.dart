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

bool isBeaconScan(final Map<String, dynamic> event) =>
    event['ScanType'] == 'NavBeaconDetail' || event['ScanType'] == 'NavBeacon';
