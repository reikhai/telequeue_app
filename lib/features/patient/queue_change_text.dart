import '../../services/queue_service.dart';

/// Puts a change of the patient's place or wait into words. It never says who
/// caused it.
extension QueueChangeText on QueueChange {
  int get _minutes => waitChangeMinutes.abs().round();
  String get _direction => waitChangeMinutes > 0 ? 'longer' : 'shorter';
  String get _places =>
      '${placesMoved.abs()} '
      '${placesMoved.abs() == 1 ? 'place' : 'places'}';

  /// Whether this is good news for the patient.
  bool get isBetter =>
      placesMoved > 0 || (placesMoved == 0 && waitChangeMinutes <= 0);

  String get title => placesMoved > 0
      ? 'You moved up $_places'
      : placesMoved < 0
      ? 'You moved back $_places'
      : _minutes == 0
      ? 'Your place is confirmed'
      : 'Your wait is $_direction';

  String get _reason => switch (reason) {
    'PATIENT_LEFT' => 'a patient ahead of you left the queue',
    'PATIENT_CALLED' => 'the doctor called the next patient',
    'PRIORITY_APPROVED' => 'the doctor approved a Priority Review',
    'OWN_PRIORITY_APPROVED' => 'your Priority Review was approved',
    'CALL_LENGTH' => 'the last consultation was $_direction than expected',
    _ => 'the queue changed',
  };

  String get message =>
      '${_reason[0].toUpperCase()}${_reason.substring(1)}.'
      '${_minutes == 0 ? '' : ' Your wait is about $_minutes min $_direction.'}';

  /// One line that stays in My Queue.
  String get summary {
    final effect = [
      if (placesMoved != 0) '${placesMoved > 0 ? 'Up' : 'Back'} $_places',
      if (_minutes != 0) '$_minutes min $_direction',
    ].join(', ');
    return effect.isEmpty
        ? '${_reason[0].toUpperCase()}${_reason.substring(1)}'
        : '$effect: $_reason';
  }
}
