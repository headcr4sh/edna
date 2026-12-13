/// Keep wide addresses exact when a game state or query crosses into JS.
Object? systemAddressJson(final int? address, [final String? exact]) =>
    exact ??
    (address != null && address > 0x1fffffffffffff
        ? address.toString()
        : address);

int? parseSystemAddress(final Object? value) => switch (value) {
  final int address => address,
  final String address => int.tryParse(address),
  _ => null,
};
