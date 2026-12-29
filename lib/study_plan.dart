/// A time-box inside the user's daily study budget.
class StudyBlock {
  const StudyBlock({required this.label, required this.minutes});

  final String label;
  final int minutes;
}

/// Turns the learner's daily time allowance into a practical study mix.
///
/// This is deliberately deterministic and local: changing `minutesPerDay`
/// changes the plan immediately without an account or an online service.
class StudyPlan {
  const StudyPlan._(this.totalMinutes, this.blocks);

  final int totalMinutes;
  final List<StudyBlock> blocks;

  int get learnMinutes => blocks[0].minutes;
  int get breakMinutes => blocks[1].minutes;
  int get practiceMinutes => blocks[2].minutes;
  int get recapMinutes => blocks[3].minutes;

  static StudyPlan forDailyMinutes(int requestedMinutes) {
    final total = requestedMinutes.clamp(15, 90).toInt();
    final pause = (total * 0.10).round().clamp(2, 9).toInt();
    final practice = (total * 0.25).round().clamp(2, 23).toInt();
    final recap = (total * 0.10).round().clamp(2, 9).toInt();
    final learn = total - pause - practice - recap;

    return StudyPlan._(total, [
      StudyBlock(label: 'Learn', minutes: learn),
      StudyBlock(label: 'Break', minutes: pause),
      StudyBlock(label: 'Practice', minutes: practice),
      StudyBlock(label: 'Recap', minutes: recap),
    ]);
  }
}
