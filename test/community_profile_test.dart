import 'package:flutter_test/flutter_test.dart';
import 'package:flrd/core/localization/app_strings.dart';
import 'package:flrd/features/community/domain/community_profile.dart';

void main() {
  group('SeniorityBadge thresholds', () {
    test('founder is #1 only', () {
      expect(SeniorityBadge.forMemberNumber(1), SeniorityBadge.founder);
    });
    test('reserved 2-99 are honorary founder', () {
      expect(SeniorityBadge.forMemberNumber(2), SeniorityBadge.honoraryFounder);
      expect(
          SeniorityBadge.forMemberNumber(99), SeniorityBadge.honoraryFounder);
    });
    test('early builder 100-1000', () {
      expect(SeniorityBadge.forMemberNumber(100), SeniorityBadge.earlyBuilder);
      expect(SeniorityBadge.forMemberNumber(1000), SeniorityBadge.earlyBuilder);
    });
    test('pioneer 1001-10000, member after', () {
      expect(SeniorityBadge.forMemberNumber(1001), SeniorityBadge.pioneer);
      expect(SeniorityBadge.forMemberNumber(10000), SeniorityBadge.pioneer);
      expect(SeniorityBadge.forMemberNumber(10001), SeniorityBadge.member);
    });
  });

  group('ContributionTier thresholds', () {
    test('bronze/silver/gold/platinum/diamond boundaries', () {
      expect(ContributionTier.forPoints(0), ContributionTier.bronze);
      expect(ContributionTier.forPoints(99), ContributionTier.bronze);
      expect(ContributionTier.forPoints(100), ContributionTier.silver);
      expect(ContributionTier.forPoints(500), ContributionTier.gold);
      expect(ContributionTier.forPoints(2000), ContributionTier.platinum);
      expect(ContributionTier.forPoints(10000), ContributionTier.diamond);
      expect(ContributionTier.forPoints(999999), ContributionTier.diamond);
    });
    test('pointsToNext', () {
      expect(ContributionTier.bronze.pointsToNext(0), 100);
      expect(ContributionTier.gold.pointsToNext(750), 1250);
      expect(ContributionTier.diamond.pointsToNext(10000), isNull);
    });
  });

  group('CommunityProfile', () {
    final profile = CommunityProfile(
      uid: 'u1',
      displayName: 'Robson',
      memberNumber: 37,
      createdAt: DateTime.utc(2026, 12, 25),
    );

    test('seniority and tier derive from number/points', () {
      expect(profile.seniority, SeniorityBadge.honoraryFounder);
      expect(profile.tier, ContributionTier.bronze);
      expect(profile.copyWith(points: 600).tier, ContributionTier.gold);
    });

    test('account age counts anniversaries only', () {
      expect(profile.accountAgeYears(DateTime.utc(2027, 12, 24)), 0);
      expect(profile.accountAgeYears(DateTime.utc(2027, 12, 25)), 1);
      expect(profile.accountAgeYears(DateTime.utc(2029, 1, 1)), 2);
    });

    test('member since label pt/en', () {
      AppStrings.current = AppLanguage.pt;
      expect(profile.memberSinceLabel, 'Membro #37 · desde dez/2026');
      AppStrings.current = AppLanguage.en;
      expect(profile.memberSinceLabel, 'Member #37 · since Dec 2026');
    });
  });
}
