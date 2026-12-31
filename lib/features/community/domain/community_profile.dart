import '../../../core/localization/app_strings.dart';

/// Seniority badge derived solely from the member number.
/// This is the unforgeable track: the number is assigned in one atomic
/// Firestore commit and locked by security rules.
///
/// #1 is the Founder. #2-99 are RESERVED: new members start at #100,
/// and a reserved two-digit number is granted manually by the admin
/// to a valuable member, who picks a free number in 2-99. Granting is
/// console/Admin-SDK only; the client can never change its number.
enum SeniorityBadge {
  founder, // #1
  honoraryFounder, // #2-99, reserved, admin-granted
  earlyBuilder, // #100-1,000
  pioneer, // #1,001-10,000
  member; // everyone else

  static SeniorityBadge forMemberNumber(int memberNumber) {
    if (memberNumber <= 1) return SeniorityBadge.founder;
    if (memberNumber <= 99) return SeniorityBadge.honoraryFounder;
    if (memberNumber <= 1000) return SeniorityBadge.earlyBuilder;
    if (memberNumber <= 10000) return SeniorityBadge.pioneer;
    return SeniorityBadge.member;
  }

  /// Stable id stored in Firestore `badges[]`.
  String get id => switch (this) {
        SeniorityBadge.founder => 'founder',
        SeniorityBadge.honoraryFounder => 'honorary_founder',
        SeniorityBadge.earlyBuilder => 'early_builder',
        SeniorityBadge.pioneer => 'pioneer',
        SeniorityBadge.member => 'member',
      };

  String get label => switch (this) {
        SeniorityBadge.founder => tr(
            '🏛️ Fundador',
            '🏛️ Founder',
            '🏛️ Fundador',
          ),
        SeniorityBadge.honoraryFounder => tr(
            '🏛️ Fundador Honorário',
            '🏛️ Honorary Founder',
            '🏛️ Fundador Honorario',
          ),
        SeniorityBadge.earlyBuilder => tr(
            '🚀 Early Builder',
            '🚀 Early Builder',
            '🚀 Early Builder',
          ),
        SeniorityBadge.pioneer => tr(
            '🧭 Pioneiro',
            '🧭 Pioneer',
            '🧭 Pionero',
          ),
        SeniorityBadge.member => tr(
            '🌱 Membro',
            '🌱 Member',
            '🌱 Miembro',
          ),
      };
}

/// Contribution tier derived from points. Thresholds are deliberately
/// spaced so each tier means sustained contribution, not a weekend:
/// Bronze 0, Prata/Silver 100, Ouro/Gold 500, Platina/Platinum 2,000,
/// Diamante/Diamond 10,000.
enum ContributionTier {
  bronze(0),
  silver(100),
  gold(500),
  platinum(2000),
  diamond(10000);

  final int minPoints;
  const ContributionTier(this.minPoints);

  static ContributionTier forPoints(int points) {
    var tier = ContributionTier.bronze;
    for (final candidate in ContributionTier.values) {
      if (points >= candidate.minPoints) tier = candidate;
    }
    return tier;
  }

  String get label => switch (this) {
        ContributionTier.bronze => tr('🥉 Bronze', '🥉 Bronze', '🥉 Bronce'),
        ContributionTier.silver => tr('🥈 Prata', '🥈 Silver', '🥈 Plata'),
        ContributionTier.gold => tr('🥇 Ouro', '🥇 Gold', '🥇 Oro'),
        ContributionTier.platinum =>
          tr('💠 Platina', '💠 Platinum', '💠 Platino'),
        ContributionTier.diamond =>
          tr('💎 Diamante', '💎 Diamond', '💎 Diamante'),
      };

  /// Points still needed for the next tier, or null at the top.
  int? pointsToNext(int points) {
    final next = index + 1;
    if (next >= ContributionTier.values.length) return null;
    final remaining = ContributionTier.values[next].minPoints - points;
    return remaining > 0 ? remaining : 0;
  }
}

/// Public community profile (`publicProfiles/{uid}` in Firestore).
class CommunityProfile {
  final String uid;
  final String displayName;
  final String? photoUrl;
  final int memberNumber;
  final DateTime createdAt;
  final int points;
  final List<String> badges;
  final String? githubUrl;
  final String? siteUrl;
  final List<String> projects;

  const CommunityProfile({
    required this.uid,
    required this.displayName,
    this.photoUrl,
    required this.memberNumber,
    required this.createdAt,
    this.points = 0,
    this.badges = const [],
    this.githubUrl,
    this.siteUrl,
    this.projects = const [],
  });

  SeniorityBadge get seniority => SeniorityBadge.forMemberNumber(memberNumber);

  ContributionTier get tier => ContributionTier.forPoints(points);

  /// Whole years of account age at [now] (anniversary count).
  int accountAgeYears([DateTime? now]) {
    final at = now ?? DateTime.now();
    var years = at.year - createdAt.year;
    final anniversaryPassed = at.month > createdAt.month ||
        (at.month == createdAt.month && at.day >= createdAt.day);
    if (!anniversaryPassed) years--;
    return years < 0 ? 0 : years;
  }

  /// "Membro #37 · desde dez/2026" / "Member #37 · since Dec 2026".
  String get memberSinceLabel {
    const ptMonths = [
      'jan',
      'fev',
      'mar',
      'abr',
      'mai',
      'jun',
      'jul',
      'ago',
      'set',
      'out',
      'nov',
      'dez',
    ];
    const enMonths = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    const esMonths = [
      'ene',
      'feb',
      'mar',
      'abr',
      'may',
      'jun',
      'jul',
      'ago',
      'sep',
      'oct',
      'nov',
      'dic',
    ];
    final pt = ptMonths[createdAt.month - 1];
    final en = enMonths[createdAt.month - 1];
    final es = esMonths[createdAt.month - 1];
    return tr(
      'Membro #$memberNumber · desde $pt/${createdAt.year}',
      'Member #$memberNumber · since $en ${createdAt.year}',
      'Miembro #$memberNumber · desde $es/${createdAt.year}',
    );
  }

  CommunityProfile copyWith({int? points, List<String>? badges}) {
    return CommunityProfile(
      uid: uid,
      displayName: displayName,
      photoUrl: photoUrl,
      memberNumber: memberNumber,
      createdAt: createdAt,
      points: points ?? this.points,
      badges: badges ?? this.badges,
    );
  }
}
