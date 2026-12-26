import 'package:edna/carrier/fleet_carrier_service.dart';
import 'package:edna/frontier/capi_service.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/status/session_storage.dart';

Map<String, Object?> carrierRefreshStatus() =>
    CapiService.instance.carrierRefreshStatus();

Future<Object?> refreshCarrier() async {
  final result = await CapiService.instance.refreshFleetCarrier();
  return {...carrierRefreshStatus(), 'result': result.name};
}

Future<bool> editCarrierCargo(Map<String, Object?> params) async {
  final session = SessionStorage();
  final fid = session.cmdr?.fid;
  final market = session.carrier.id;
  if (fid == null || market == null || params['market'] != market) return false;
  if (params case {
    'symbol': String symbol,
    'expected': int expected,
    'quantity': int quantity,
  }) {
    final saved = await VisitedSystems.instance.correctCarrierCargo(
      fid,
      market,
      symbol,
      expected,
      quantity,
    );
    if (session.cmdr?.fid == fid) {
      await FleetCarrierService.instance.publish(session, fid);
    }
    return saved;
  }
  return false;
}

Future<Object?> readCarrierHistory(Map<String, Object?> params) async {
  final session = SessionStorage();
  final fid = session.cmdr?.fid;
  final market = session.carrier.id;
  if (fid == null || market == null || params['market'] != market) return null;
  final result = await VisitedSystems.instance.carrierHistory(
    fid,
    market,
    params,
  );
  return session.cmdr?.fid == fid && session.carrier.id == market
      ? result
      : null;
}
