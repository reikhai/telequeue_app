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
    'PATIENT_LEFT' => 'A patient left',
    'PATIENT_CALLED' => 'Next patient called',
    'PRIORITY_APPROVED' => 'Another patient has priority',
    'OWN_PRIORITY_APPROVED' => 'Priority Review approved',
    'CALL_LENGTH' => 'Last call was $_direction',
    _ => 'The queue changed',
  };

  /// One line for the banner, which stays in My Queue.
  String get summary => _minutes == 0
      ? _reason
      : '${waitChangeMinutes > 0 ? '+' : '−'}$_minutes min · $_reason';
}
