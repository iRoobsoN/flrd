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
  final watched = ref.watch(authProvider).user;
  if (watched == null) return null;
  final user =
      await ref.read(authProvider.notifier).ensureFreshSession() ?? watched;
  final service = ref.watch(communityServiceProvider);
  return service.ensureProfile(user);
});
