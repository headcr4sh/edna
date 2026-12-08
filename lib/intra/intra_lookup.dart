import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/intra/intra_model.dart';
import 'package:edna/network/protocol.dart' show DataKind;

/// Asks I.N.T.R.A. for places to hunt bounties. Servers ask it themselves,
/// clients their server; both keep the answers for an hour, see `RemoteData`.
class IntraLookup {
  IntraLookup({final RemoteData? data}) : _data = data ?? RemoteData.instance;

  final RemoteData _data;

  /// The results for [query], best first. Throws if I.N.T.R.A. - or the
  /// server asking it - cannot be reached, or refuses the query.
  Future<List<IntraResult>> search(final IntraQuery query) async =>
      IntraResult.listFromJson(
        await _data.get(DataKind.intraSearch, query.toJson()),
      );
}
