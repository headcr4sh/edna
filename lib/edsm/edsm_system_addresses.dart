/// Internal test and tutorial systems that EDSM can return as catalogue rows.
/// The addresses are documented by edmap's INTERNAL_SYSTEMS filter.
const edsmExcludedSystemAddresses = <int>{
  349203072180, // SingleLightTest
  353498039476, // BinaryLightTest
  357793006772, // BinaryLightTest B
  4099286239595, // AssetViewerSystem
  7780433924818, // Test
  7780433957586, // Training
  8055311864530, // Destination
  9154823459538, // Test2
  9704579273426, // TestRender
  31457280075177, // Test3
};

int? edsmSystemAddress(final Object? id64) => switch (id64) {
  final int value => value,
  final String value => int.tryParse(value),
  _ => null,
};
