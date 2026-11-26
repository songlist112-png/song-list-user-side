import 'package:flutter_test/flutter_test.dart';
import 'dart:io';
import 'package:my_app/core/constants/env.dart';
import 'package:my_app/features/legal/presentation/pages/legal_policy_page.dart';

void main() {
  test(
    'published disclosures contain no placeholders or false instant deletion promise',
    () {
      final sections = [
        ...privacyPolicySections(),
        ...termsOfServiceSections(),
      ];
      expect(
        sections.any((section) => section.body.contains('Placeholder')),
        isFalse,
      );
      final privacy = privacyPolicySections()
          .map((section) => section.body)
          .join(' ');
      expect(privacy, contains('Google'));
      expect(privacy, contains('Supabase'));
      expect(privacy, contains('30 days'));
      expect(privacy, contains(Env.privacyContactEmail));
    },
  );
  test('app contact matches published policy contact', () {
    final publicPolicy = File('public/policies/index.html').readAsStringSync();
    expect(publicPolicy, contains('mailto:${Env.privacyContactEmail}'));
  });
}
