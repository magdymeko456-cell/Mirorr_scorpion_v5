import 'package:flutter_test/flutter_test.dart';
import 'package:mirror_scorpion_v4/core/inspiration/inspiration_safety.dart';

void main() {
  group('InspirationSafety', () {
    test('composes a calm joy message without encouragement of arrogance', () {
      final result = InspirationSafety.composeLocalInspiration('أنا سعيد ونجحت');

      expect(result, contains('الشكر'));
      expect(result, contains('لا الغرور'));
    });

    test('composes a grounded supportive response for stress', () {
      final result = InspirationSafety.composeLocalInspiration('أنا مرهق ومقلق');

      expect(result, contains('نفساً هادئاً'));
      expect(result, contains('شخص موثوق'));
    });

    test('routes clear crisis wording to immediate human help', () {
      final result = InspirationSafety.assessMoodText('لا أريد أن أعيش اليوم');

      expect(result.level, InspirationSafetyLevel.crisis);
      expect(result.message, contains('خدمات الطوارئ'));
    });

    test('keeps ordinary opt-in mood input supportive', () {
      final result = InspirationSafety.assessMoodText('أحتاج إلى بداية هادئة اليوم');

      expect(result.level, InspirationSafetyLevel.supportive);
      expect(result.message, contains('لا توجد مراقبة'));
    });

    test('blocks a story draft containing a disallowed cue', () {
      final result = InspirationSafety.assessStoryDraft('هذه قصة فيها تنمر على شخص آخر');

      expect(result.allowedForDraft, isFalse);
    });
  });
}
