import 'package:flutter_test/flutter_test.dart';
import 'package:lockedin/study_plan.dart';

void main() {
  group('StudyPlan', () {
    test('uses the entire chosen daily allowance', () {
      for (final minutes in [15, 30, 45, 60, 90]) {
        final plan = StudyPlan.forDailyMinutes(minutes);
        expect(plan.totalMinutes, minutes);
        expect(
          plan.blocks.fold<int>(0, (sum, block) => sum + block.minutes),
          minutes,
        );
        expect(plan.blocks, hasLength(4));
        expect(plan.blocks.every((block) => block.minutes > 0), isTrue);
      }
    });

    test('changing the daily allowance changes the study plan', () {
      final shortDay = StudyPlan.forDailyMinutes(30);
      final longDay = StudyPlan.forDailyMinutes(60);

      expect(shortDay.totalMinutes, 30);
      expect(longDay.totalMinutes, 60);
      expect(shortDay.learnMinutes, isNot(longDay.learnMinutes));
      expect(shortDay.practiceMinutes, isNot(longDay.practiceMinutes));
      expect(shortDay.recapMinutes, isNot(longDay.recapMinutes));
      expect(
        shortDay.blocks.map((block) => block.minutes).toList(),
        [16, 3, 8, 3],
      );
      expect(
        longDay.blocks.map((block) => block.minutes).toList(),
        [33, 6, 15, 6],
      );
    });

    test('clamps invalid input to supported minimum and maximum', () {
      expect(StudyPlan.forDailyMinutes(1).totalMinutes, 15);
      expect(StudyPlan.forDailyMinutes(120).totalMinutes, 90);
    });
  });
}
