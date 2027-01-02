import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/exploration/honk_model.dart';
import 'package:edna/exploration/honk_tracker.dart' show HonkTracker;
import 'package:edna/exploration/survey_tracker.dart'
    show SurveyTracker, SystemSurvey;
import 'package:edna/network/shared_block.dart' show SharedBlock;
import 'package:edna/status/session/session_part.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;

/// The survey of the current system (honk, FSS, mapping, organics), and the
/// estimate of what is still to be found there: from the journal, and from
/// the server on clients.
class SurveyPart extends SessionPart {
  SurveyPart(super.host);

  /// Only filled where the journal is read.
  final SurveyTracker tracker = SurveyTracker();

  SystemSurvey get survey => _survey.value;
  final _survey = SharedBlock<SystemSurvey>(
    'survey',
    const SystemSurvey(),
    (v) => v.toJson(),
    SystemSurvey.tryFromJson,
    isEmpty: (v) => v.isEmpty,
  );

  final _honkTracker = HonkTracker();
  Future<void>? _modelLoad;
  HonkModel? _model;

  /// The estimates for the current visit.
  HonkPrediction? get prediction => _prediction.value;
  final _prediction = SharedBlock<HonkPrediction?>(
    'bodyPrediction',
    null,
    (v) => v?.toJson(),
    HonkPrediction.tryFromJson,
  );

  @override
  late final sections = [_survey.section, _prediction.section];

  @override
  void clear() {
    tracker.clear();
    _survey.clear();
    endPrediction();
  }

  void endPrediction() {
    _honkTracker.clear();
    _prediction.clear();
  }

  @override
  Object? toCheckpoint() => {
    'visit': tracker.toJson(),
    'honk': _honkTracker.toJson(),
  };

  @override
  void resume(final Object? json) {
    final saved = json! as Map;
    tracker.resume(saved['visit']);
    _honkTracker.restore(saved['honk']);
    _show();
    if (_honkTracker.ready) _modelLoad ??= _loadModel();
    host.publish(_honkTracker, _predict);
  }

  /// Takes a survey over from `galaxy.db`, returns whether it is another one.
  bool restore(final SystemSurvey survey) => _survey.update(survey);

  bool apply(final Map<String, dynamic> json) {
    final changed = tracker.apply(json);
    if (changed) host.publish(this, _show);
    final now = tracker.survey;
    if (!(changed ||
            const {
              'Scan',
              'ScanBaryCentre',
              'FSSDiscoveryScan',
            }.contains(json['event'])) ||
        !_honkTracker.apply(
          json,
          address: now.address,
          complete: now.fssDone,
        )) {
      return changed;
    }
    if (_honkTracker.ready) _modelLoad ??= _loadModel();
    host.publish(_honkTracker, _predict);
    return true;
  }

  void _show() => _survey.update(tracker.survey);

  void _predict() => _prediction.update(_honkTracker.predict(_model));

  Future<void> _loadModel() async {
    try {
      final asset = await rootBundle.loadString('assets/honk-model.json');
      _model = await compute(HonkModel.fromJson, asset);
    } on Object catch (error, stack) {
      app.log(
        'Could not load the body prediction model',
        name: 'Explore',
        level: 900,
        error: error,
        stackTrace: stack,
      );
      return;
    }
    // The visit or commander may already have changed while loading.
    if (!_honkTracker.ready) return;
    host.publish(_honkTracker, _predict);
    if (!host.isLoading) host.notifyListeners();
  }

  Future<void> resolveCarrierNames(
    final Future<Map<String, String>> Function(List<String>) lookup,
  ) async {
    try {
      if (await tracker.resolveCarrierNames(lookup)) {
        _show();
        host.notifyListeners();
      }
    } catch (error) {
      app.log(
        'Could not read fleet carrier names',
        name: 'Survey',
        level: 900,
        error: error,
      );
    }
  }
}
