/// Recognition only: changing these thresholds must not change payroll rules.
enum DailyState {
  notRecorded('Not recorded yet'),
  started('Started'),
  showedUp('Showed Up'),
  solidProgress('Solid Progress'),
  targetMet('Target Met');

  const DailyState(this.label);
  final String label;
}

/// One day's recognition. Built from minutes (a single timed target) or, for
/// a day plan with several activities and habits, from weighted credit in
/// minute-equivalents (see activities.dart). The thresholds are the same
/// either way.
class DailyProgress {
  static const showUpRatio = .15;
  static const roundingMinutes = 5;
  static const minimumMinutes = 5;
  static const maximumMinimumMinutes = 20;
  // Input sanity limit, not an additional reward tier.
  static const maximumDailyMinutes = 24 * 60;

  /// Minutes recorded on timed activities (shown to the user).
  final int actualMinutes;

  /// Sum of the day's timed targets (shown to the user).
  final int targetMinutes;

  /// Weighted credit and day weight, when the day has habits or several
  /// activities. Null means "minutes against one target".
  final double? credit;
  final double? weight;

  /// A day with timed activities needs some time on one of them to count as
  /// Showed Up; habits alone count as Started.
  final bool needsMainEffort;

  const DailyProgress({
    required this.actualMinutes,
    required this.targetMinutes,
    this.credit,
    this.weight,
    this.needsMainEffort = false,
  }) : assert(actualMinutes >= 0),
       assert(targetMinutes > 0 || weight != null);

  double get _credit => credit ?? actualMinutes.toDouble();
  double get _weight => weight ?? targetMinutes.toDouble();

  int get showUpMinutes =>
      ((_weight * showUpRatio / roundingMinutes).ceil() * roundingMinutes)
          .clamp(minimumMinutes, maximumMinimumMinutes)
          .clamp(1, _weight.floor() < 1 ? 1 : _weight.floor());

  double get completion =>
      _weight <= 0 ? 0 : (_credit / _weight).clamp(0.0, 1.0);
  String get completionPercent =>
      (completion * 100).toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  bool get participated =>
      _credit >= showUpMinutes && (!needsMainEffort || actualMinutes > 0);
  bool get targetMet => _weight > 0 && _credit >= _weight - 1e-9;

  DailyState get state {
    if (targetMet) return DailyState.targetMet;
    if (completion >= .5) return DailyState.solidProgress;
    if (participated) return DailyState.showedUp;
    if (_credit > 0) return DailyState.started;
    return DailyState.notRecorded;
  }
}
