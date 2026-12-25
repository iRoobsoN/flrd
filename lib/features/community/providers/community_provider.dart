import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_provider.dart';
import '../domain/community_profile.dart';
import '../services/community_service.dart';

final communityServiceProvider = Provider<CommunityService>((ref) {
  return CommunityService();
});

/// Community profile of the logged-in user, created on first login.
/// Null when logged out, in mock mode, or on failure — the UI simply
/// hides the badge card in those cases.
final communityProfileProvider = FutureProvider<CommunityProfile?>((ref) async {
  final user = ref.watch(authProvider).user;
  if (user == null) return null;
  final service = ref.watch(communityServiceProvider);
  return service.ensureProfile(user);
});
