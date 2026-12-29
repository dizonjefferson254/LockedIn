import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('curriculum has six complete 30-day stages', () async {
    final raw = await rootBundle.loadString('assets/curriculum.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final lessons = List<Map<String, dynamic>>.from(
      (data['lessons'] as List).map((item) => Map<String, dynamic>.from(item as Map)),
    );

    expect(lessons, hasLength(180));
    expect(lessons.map((item) => item['day']), List<int>.generate(180, (i) => i + 1));
    for (var month = 1; month <= 6; month++) {
      final stage = lessons.where((item) => item['month'] == month).toList();
      expect(stage, hasLength(30));
      expect(
        stage.where((item) => item['kind'] == 'review').map((item) => item['monthDay']),
        [7, 14, 21, 28],
      );
      expect(stage.where((item) => item['kind'] == 'challenge').map((item) => item['monthDay']), [30]);
    }
  });

  test('every mission has its own four-option quiz and an HTTPS free resource', () async {
    final raw = await rootBundle.loadString('assets/curriculum.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final resources = Map<String, dynamic>.from(data['resources'] as Map);
    final prompts = <String>{};

    for (final value in data['lessons'] as List) {
      final lesson = Map<String, dynamic>.from(value as Map);
      expect(lesson['task'], isA<String>());
      expect((lesson['task'] as String).trim(), isNotEmpty);
      expect(lesson['minutes'], greaterThan(0));
      expect(prompts.add(lesson['quizQuestion'] as String), isTrue);
      expect(lesson['choices'], hasLength(4));
      expect(lesson['answerIndex'], inInclusiveRange(0, 3));
      expect(lesson['explanation'], isA<String>());

      final resource = Map<String, dynamic>.from(resources[lesson['resource']] as Map);
      expect(lesson['resourceUrl'], resource['url']);
      expect(Uri.parse(resource['url'] as String).scheme, 'https');
      expect((resource['free'] as String).trim(), isNotEmpty);
    }
  });
}
