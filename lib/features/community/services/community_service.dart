import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../auth/domain/user_account.dart';
import '../domain/community_profile.dart';

/// Community profile service over the Firestore REST API.
///
/// No Firestore SDK: the desktop app already talks to Firebase Auth over
/// REST, and the same idToken authorizes Firestore REST calls. This keeps
/// the community MVP free (Spark) and dependency-free.
///
/// Flow on first login:
/// 1. GET publicProfiles/{uid} — exists? return it (1 read).
/// 2. Otherwise read stats/counters, then send ONE atomic :commit with
///    counter+1, the private users/{uid} doc and the public profile with
///    the next sequential memberNumber and a server REQUEST_TIME
///    createdAt. No :beginTransaction: that REST call requires server
///    credentials and returns 403 for a Firebase Auth user token
///    (verified live 2026-12-25). Atomicity comes from the commit
///    itself plus currentDocument preconditions (counter updateTime /
///    exists:false); a lost race aborts the whole commit and we retry.
///    Security rules (community/firestore.rules) tie the counter
///    increment to the profile creation via getAfter(), so a client
///    cannot burn numbers or invent a low one.
/// 3. On contention (409 ABORTED) re-read the profile — another device
///    may have created it — and retry, at most [maxAttempts] times.
///
/// When projectId/apiKey are absent (default build), [isMockMode] is true
/// and every call is a no-op returning null: login is never blocked and
/// no fake badge is shown.
class CommunityService {
  final http.Client _client;
  final String projectId;
  final String apiKey;
  final int maxAttempts;

  static const String _firestoreBase = 'https://firestore.googleapis.com/v1';

  CommunityService({
    http.Client? httpClient,
    String? projectId,
    String? apiKey,
    this.maxAttempts = 3,
  })  : _client = httpClient ?? http.Client(),
        projectId = projectId ??
            const String.fromEnvironment('FLRD_FIREBASE_PROJECT_ID',
                defaultValue: ''),
        apiKey = apiKey ??
            const String.fromEnvironment('FIREBASE_API_KEY', defaultValue: '');

  bool get isMockMode => projectId.trim().isEmpty || apiKey.trim().isEmpty;

  String get _documentsBase =>
      '$_firestoreBase/projects/$projectId/databases/(default)/documents';

  String _docName(String path) =>
      'projects/$projectId/databases/(default)/documents/$path';

  Map<String, String> _headers(String idToken) => {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      };

  /// Returns the user's community profile, creating it (with the next
  /// member number) on first login. Returns null in mock mode, without a
  /// usable token, or on any failure — community is decoration, never a
  /// login blocker.
  Future<CommunityProfile?> ensureProfile(UserAccount user) async {
    final idToken = user.idToken;
    if (isMockMode ||
        idToken == null ||
        idToken.isEmpty ||
        idToken.startsWith('mock_')) {
      return null;
    }
    try {
      final existing = await _fetchProfile(user.uid, idToken);
      if (existing != null) return existing;

      for (var attempt = 1; attempt <= maxAttempts; attempt++) {
        final created = await _createProfileAtomically(user, idToken);
        if (created != null) return created;
        // Contention: maybe another device created it meanwhile.
        final after = await _fetchProfile(user.uid, idToken);
        if (after != null) return after;
      }
      return null;
    } catch (e) {
      debugPrint('[CommunityService] ensureProfile failed: $e');
      return null;
    }
  }

  Future<CommunityProfile?> _fetchProfile(String uid, String idToken) async {
    final response = await _client.get(
      Uri.parse('$_documentsBase/publicProfiles/$uid'),
      headers: _headers(idToken),
    );
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw StateError('Firestore GET profile ${response.statusCode}');
    }
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    return _profileFromDocument(uid, json);
  }

  /// One atomic-commit attempt. Returns the created profile, or null
  /// when the commit aborted due to contention (caller retries).
  Future<CommunityProfile?> _createProfileAtomically(
    UserAccount user,
    String idToken,
  ) async {
    // Read the counter; its updateTime becomes the commit precondition,
    // so two simultaneous first logins cannot take the same number.
    final counterResponse = await _client.get(
      Uri.parse('$_documentsBase/stats/counters'),
      headers: _headers(idToken),
    );
    var currentCount = 0;
    String? counterUpdateTime;
    if (counterResponse.statusCode == 200) {
      final doc = jsonDecode(counterResponse.body) as Map<String, dynamic>;
      final fields = doc['fields'] as Map<String, dynamic>? ?? {};
      currentCount = _intField(fields, 'memberCount') ?? 0;
      counterUpdateTime = doc['updateTime'] as String?;
    } else if (counterResponse.statusCode != 404) {
      throw StateError(
          'GET counters ${counterResponse.statusCode}: ${counterResponse.body}');
    }
    // #2-99 are reserved for admin-granted honorary numbers: after the
    // Founder (#1), regular members start at #100.
    final memberNumber =
        currentCount == 0 ? 1 : (currentCount < 100 ? 100 : currentCount + 1);
    final seniority = SeniorityBadge.forMemberNumber(memberNumber);

    final writes = <Map<String, dynamic>>[
      // 1. Counter +1, preconditioned on what we read.
      {
        'update': {
          'name': _docName('stats/counters'),
          'fields': {
            'memberCount': {'integerValue': '$memberNumber'},
          },
        },
        'updateMask': {
          'fieldPaths': ['memberCount'],
        },
        'currentDocument': counterUpdateTime != null
            ? {'updateTime': counterUpdateTime}
            : {'exists': false},
      },
      // 2. Private user doc. No plan/credits fields: absence means the
      //    free community plan; only an admin may add them (rules).
      {
        'update': {
          'name': _docName('users/${user.uid}'),
          'fields': {
            'email': {'stringValue': user.email},
          },
        },
        'currentDocument': {'exists': false},
      },
      {
        'transform': {
          'document': _docName('users/${user.uid}'),
          'fieldTransforms': [
            {'fieldPath': 'createdAt', 'setToServerValue': 'REQUEST_TIME'},
          ],
        },
      },
      // 3. Public profile with the sequential number.
      {
        'update': {
          'name': _docName('publicProfiles/${user.uid}'),
          'fields': {
            'displayName': {'stringValue': user.effectiveName},
            if (user.photoUrl != null && user.photoUrl!.isNotEmpty)
              'photoUrl': {'stringValue': user.photoUrl},
            'memberNumber': {'integerValue': '$memberNumber'},
            'points': {'integerValue': '0'},
            'badges': {
              'arrayValue': {
                'values': [
                  {'stringValue': seniority.id},
                ],
              },
            },
          },
        },
        'currentDocument': {'exists': false},
      },
      {
        'transform': {
          'document': _docName('publicProfiles/${user.uid}'),
          'fieldTransforms': [
            {'fieldPath': 'createdAt', 'setToServerValue': 'REQUEST_TIME'},
          ],
        },
      },
    ];

    final commit = await _client.post(
      Uri.parse('$_documentsBase:commit'),
      headers: _headers(idToken),
      body: jsonEncode({'writes': writes}),
    );
    if (commit.statusCode == 409 ||
        (commit.statusCode == 400 &&
            commit.body.contains('FAILED_PRECONDITION'))) {
      // Lost the race for this number (or profile already exists).
      return null;
    }
    if (commit.statusCode != 200) {
      throw StateError('commit ${commit.statusCode}: ${commit.body}');
    }

    // Re-read to get the server createdAt exactly as stored.
    final created = await _fetchProfile(user.uid, idToken);
    return created ??
        CommunityProfile(
          uid: user.uid,
          displayName: user.effectiveName,
          photoUrl: user.photoUrl,
          memberNumber: memberNumber,
          createdAt: DateTime.now().toUtc(),
          badges: [seniority.id],
        );
  }

  /// Public profile lookup by member number ("Qual seu ID do FLRD?").
  /// Works signed out: publicProfiles are world-readable. Returns null
  /// when the number is unclaimed (including reserved #2-99) or on
  /// failure. [idToken] is optional and only used when available.
  Future<CommunityProfile?> fetchByMemberNumber(int memberNumber,
      {String? idToken}) async {
    if (isMockMode || memberNumber <= 0) return null;
    try {
      final docs = await _runQuery(
        'publicProfiles',
        'memberNumber',
        {'integerValue': '$memberNumber'},
        idToken: idToken,
        limit: 1,
      );
      if (docs.isEmpty) return null;
      final doc = docs.first;
      final uid = (doc['name'] as String).split('/').last;
      return _profileFromDocument(uid, doc);
    } catch (e) {
      debugPrint('[CommunityService] fetchByMemberNumber failed: $e');
      return null;
    }
  }

  /// Number of ups a member received (derived count, no stored counter
  /// a client could inflate).
  Future<int> countUps(String targetUid, {String? idToken}) async {
    if (isMockMode) return 0;
    try {
      final docs = await _runQuery(
        'ups',
        'targetUid',
        {'stringValue': targetUid},
        idToken: idToken,
        limit: 500,
      );
      return docs.length;
    } catch (e) {
      debugPrint('[CommunityService] countUps failed: $e');
      return 0;
    }
  }

  Future<bool> hasGivenUp(UserAccount user, String targetUid) async {
    final idToken = user.idToken;
    if (isMockMode || idToken == null || idToken.startsWith('mock_')) {
      return false;
    }
    try {
      final response = await _client.get(
        Uri.parse('$_documentsBase/ups/${targetUid}_${user.uid}'),
        headers: _headers(idToken),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Gives (or undoes) an up. One per giver per member, enforced by
  /// the document id and rules; no self-up. Returns the new state, or
  /// null on failure / mock mode.
  Future<bool?> toggleUp(UserAccount user, String targetUid) async {
    final idToken = user.idToken;
    if (isMockMode ||
        idToken == null ||
        idToken.isEmpty ||
        idToken.startsWith('mock_') ||
        targetUid == user.uid) {
      return null;
    }
    final upPath = '$_documentsBase/ups/${targetUid}_${user.uid}';
    try {
      if (await hasGivenUp(user, targetUid)) {
        final response =
            await _client.delete(Uri.parse(upPath), headers: _headers(idToken));
        return response.statusCode == 200 ? false : null;
      }
      final commit = await _client.post(
        Uri.parse('$_documentsBase:commit'),
        headers: _headers(idToken),
        body: jsonEncode({
          'writes': [
            {
              'update': {
                'name': _docName('ups/${targetUid}_${user.uid}'),
                'fields': {
                  'targetUid': {'stringValue': targetUid},
                  'giverUid': {'stringValue': user.uid},
                },
              },
              'currentDocument': {'exists': false},
            },
            {
              'transform': {
                'document': _docName('ups/${targetUid}_${user.uid}'),
                'fieldTransforms': [
                  {
                    'fieldPath': 'createdAt',
                    'setToServerValue': 'REQUEST_TIME'
                  },
                ],
              },
            },
          ],
        }),
      );
      return commit.statusCode == 200 ? true : null;
    } catch (e) {
      debugPrint('[CommunityService] toggleUp failed: $e');
      return null;
    }
  }

  /// Updates the owner's public links/projects. Only https URLs are
  /// accepted; at most 6 projects. Empty strings clear the field.
  /// Returns true on success, false on validation/transport failure.
  Future<bool> updatePublicLinks(
    UserAccount user, {
    required String githubUrl,
    required String siteUrl,
    required List<String> projects,
  }) async {
    final idToken = user.idToken;
    if (isMockMode ||
        idToken == null ||
        idToken.isEmpty ||
        idToken.startsWith('mock_')) {
      return false;
    }
    bool valid(String url) =>
        url.isEmpty ||
        (url.startsWith('https://') && url.length <= 200 && !url.contains(' '));
    final cleanProjects =
        projects.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (!valid(githubUrl.trim()) ||
        !valid(siteUrl.trim()) ||
        cleanProjects.length > 6 ||
        cleanProjects.any((e) => !valid(e))) {
      return false;
    }
    try {
      final masks = ['githubUrl', 'siteUrl', 'projects']
          .map((f) => 'updateMask.fieldPaths=$f')
          .join('&');
      final response = await _client.patch(
        Uri.parse('$_documentsBase/publicProfiles/${user.uid}?$masks'),
        headers: _headers(idToken),
        body: jsonEncode({
          'fields': {
            'githubUrl': {'stringValue': githubUrl.trim()},
            'siteUrl': {'stringValue': siteUrl.trim()},
            'projects': {
              'arrayValue': {
                'values': [
                  for (final project in cleanProjects) {'stringValue': project}
                ]
              }
            },
          }
        }),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('[CommunityService] updatePublicLinks failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> _runQuery(
    String collection,
    String field,
    Map<String, dynamic> value, {
    String? idToken,
    int limit = 100,
  }) async {
    final response = await _client.post(
      Uri.parse('$_documentsBase:runQuery'),
      headers: {
        'Content-Type': 'application/json',
        if (idToken != null &&
            idToken.isNotEmpty &&
            !idToken.startsWith('mock_'))
          'Authorization': 'Bearer $idToken',
      },
      body: jsonEncode({
        'structuredQuery': {
          'from': [
            {'collectionId': collection}
          ],
          'where': {
            'fieldFilter': {
              'field': {'fieldPath': field},
              'op': 'EQUAL',
              'value': value,
            }
          },
          'limit': limit,
        }
      }),
    );
    if (response.statusCode != 200) {
      throw StateError('runQuery ${response.statusCode}: ${response.body}');
    }
    final rows = jsonDecode(response.body) as List<dynamic>;
    return rows
        .whereType<Map<String, dynamic>>()
        .where((r) => r['document'] is Map<String, dynamic>)
        .map((r) => r['document'] as Map<String, dynamic>)
        .toList();
  }

  CommunityProfile _profileFromDocument(
    String uid,
    Map<String, dynamic> doc,
  ) {
    final fields = doc['fields'] as Map<String, dynamic>? ?? {};
    final badgesRaw = (fields['badges'] as Map<String, dynamic>?)?['arrayValue']
        as Map<String, dynamic>?;
    final badgeValues = (badgesRaw?['values'] as List<dynamic>? ?? [])
        .map((v) => (v as Map<String, dynamic>)['stringValue'] as String?)
        .whereType<String>()
        .toList();
    final createdAtRaw = (fields['createdAt']
        as Map<String, dynamic>?)?['timestampValue'] as String?;
    return CommunityProfile(
      uid: uid,
      displayName: _stringField(fields, 'displayName') ?? 'FLRD Developer',
      photoUrl: _stringField(fields, 'photoUrl'),
      memberNumber: _intField(fields, 'memberNumber') ?? 0,
      createdAt: createdAtRaw != null
          ? DateTime.parse(createdAtRaw)
          : DateTime.now().toUtc(),
      points: _intField(fields, 'points') ?? 0,
      badges: badgeValues,
      githubUrl: _stringField(fields, 'githubUrl'),
      siteUrl: _stringField(fields, 'siteUrl'),
      projects: _stringListField(fields, 'projects'),
    );
  }

  static String? _stringField(Map<String, dynamic> fields, String key) =>
      (fields[key] as Map<String, dynamic>?)?['stringValue'] as String?;

  static List<String> _stringListField(
      Map<String, dynamic> fields, String key) {
    final raw = (fields[key] as Map<String, dynamic>?)?['arrayValue']
        as Map<String, dynamic>?;
    return (raw?['values'] as List<dynamic>? ?? [])
        .map((v) => (v as Map<String, dynamic>)['stringValue'] as String?)
        .whereType<String>()
        .toList();
  }

  static int? _intField(Map<String, dynamic> fields, String key) {
    final raw =
        (fields[key] as Map<String, dynamic>?)?['integerValue'] as String?;
    return raw == null ? null : int.tryParse(raw);
  }
}
