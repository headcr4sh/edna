import 'package:edna/galaxy_map/star_catalogue_state.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

export 'package:edna/galaxy_map/star_catalogue_state.dart';

/// The star catalogue in a browser: there is none. Only the server keeps one
/// (SQLite, through `dart:ffi`), see `star_catalogue.dart`; a browser shows
/// no Spansh preferences, so nothing here is ever called.
class StarCatalogue {
  StarCatalogue._();
  static final StarCatalogue instance = StarCatalogue._();
  final state = ValueNotifier(const StarCatalogueState());
  Future<void> install() async {}
  Future<void> resume() async {}
  Future<void> updateIfDue({bool force = false}) async {}
  void pause() {}
  Future<void> cancel() async {}
}
