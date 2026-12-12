export './status_label.dart';

import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'dart:convert' show jsonDecode;
import 'package:edna/debug/app_log.dart' as app;
import 'package:material_ui/material_ui.dart' show ChangeNotifier;
import 'package:edna/network/rate_limiter.dart' show RateLimiter;
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:http/http.dart' as http;

const url = 'https://ed-server-status.orerve.net/';

/// Every request for the status is logged, see [LoggingClient].
final http.Client _client = LoggingClient(http.Client());

class ServerStatus with ChangeNotifier {
  /// The status this instance shows. Servers ask Frontier for it, clients are
  /// told by their server, see [applyFromServer].
  static final ServerStatus instance = ServerStatus();

  String? _status;
  String? _message;
  int? _code;
  String? _product;

  String? get status => _status;

  bool get isUnknown => _status == null;
  bool get isGood => _status == 'Good';
  bool get isMaintenance => _status == 'Maintenance';

  bool get hasMessage => _message != null && _message!.isNotEmpty;
  String get message => _message ?? '';

  int? get code => _code;
  String? get product => _product;

  DateTime? _lastRefreshed;
  DateTime? get lastRefreshed => _lastRefreshed;

  Future<http.Response>? _refreshResponse;
  bool get isRefreshing => _refreshResponse != null;

  /// Keeps E.D.N.A. from asking while Frontier asks for a pause.
  final RateLimiter backoff = RateLimiter(
    'Elite Dangerous server status',
    maxPause: const Duration(hours: 1),
  );

  ServerStatus({this._status, this._message, this._code, this._product});

  ServerStatus.fromJson(Map<String, dynamic> json) {
    _status = json['status'] as String;
    _message = json['message'] as String;
    _code = json['code'] as int;
    _product = json['product'] as String;
  }

  @override
  int get hashCode =>
      _status.hashCode ^ _message.hashCode ^ _code.hashCode ^ _product.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ServerStatus &&
          runtimeType == other.runtimeType &&
          (_status == other._status &&
              _message == other._message &&
              _code == other._code &&
              _product == other._product));

  /// The status as sent to clients, `null` while it is not known.
  Map<String, Object?>? toJson() => _status == null || _status == 'Unknown'
      ? null
      : <String, Object?>{
          'status': _status,
          'message': _message ?? '',
          'code': _code ?? 0,
          'product': _product ?? '',
        };

  /// Takes over what the server reports, `null` if it reports nothing.
  void applyFromServer(final Map<String, Object?>? json) {
    final status = json?['status'];
    final message = json?['message'];
    final code = json?['code'];
    final product = json?['product'];
    final next = status is String
        ? ServerStatus(
            status: status,
            message: message is String ? message : null,
            code: code is int ? code : null,
            product: product is String ? product : null,
          )
        : ServerStatus();
    if (this == next) {
      return;
    }
    _status = next._status;
    _message = next._message;
    _code = next._code;
    _product = next._product;
    notifyListeners();
  }

  /// Asks Frontier for the status of the game servers. Clients do not: they
  /// get it from their server, see [applyFromServer].
  void refresh({String url = url}) async {
    if (!ExternalAccess.allowed) {
      return;
    }
    app.log('Refresh of server status requested', name: 'ServerStatus');
    if (_refreshResponse != null || backoff.waiting) {
      return;
    }

    ServerStatus newStatus = ServerStatus(
      status: 'Unknown',
      message: tr('Refreshing...'),
    );
    try {
      _refreshResponse = _client
          .get(
            Uri.parse(url),
            headers: {
              'Accept': 'application/json',
              'User-Agent': ednaUserAgent,
            },
          )
          // A request which hangs would keep every later one from starting.
          .timeout(const Duration(seconds: 30));
      final response = await _refreshResponse;
      if (!backoff.observe(response!.statusCode, response.headers) &&
          response.statusCode >= 500) {
        backoff.failed();
      }
      if (response.statusCode == 200) {
        newStatus = ServerStatus.fromJson(
          jsonDecode(response.body) as Map<String, dynamic>,
        );
      } else {
        newStatus._message = tr('Server returned status code {code}', {
          'code': response.statusCode,
        });
      }
    } on Object catch (e) {
      // Not reached, no answer in time, or one that cannot be read: asked
      // again after a pause.
      backoff.failed();
      newStatus._message = e.toString();
    } finally {
      _refreshResponse = null;
    }

    _lastRefreshed = DateTime.now();

    if (this != newStatus) {
      _status = newStatus._status;
      _message = newStatus._message;
      _code = newStatus._code;
      _product = newStatus._product;
      notifyListeners();
    }

    app.log(
      'E:D Server status has changed: "$_status"${_message != null ? " $_message" : ""}',
      name: 'ServerStatus',
    );
    notifyListeners();
  }
}
