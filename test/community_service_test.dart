import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flrd/features/auth/domain/user_account.dart';
import 'package:flrd/features/community/services/community_service.dart';

const _user = UserAccount(
  uid: 'uid-1',
  email: 'robson@example.com',
  displayName: 'Robson',
  idToken: 'real-token',
);

Map<String, dynamic> _profileDoc(int number) => {
      'name':
          'projects/flrd-community/databases/(default)/documents/publicProfiles/uid-1',
      'fields': {
        'displayName': {'stringValue': 'Robson'},
        'memberNumber': {'integerValue': '$number'},
        'points': {'integerValue': '0'},
        'badges': {
          'arrayValue': {
            'values': [
              {'stringValue': 'founder'},
            ],
          },
        },
        'createdAt': {'timestampValue': '2026-12-25T15:00:00Z'},
      },
      'updateTime': '2026-12-25T15:00:00Z',
    };

CommunityService _service(http.Client client) => CommunityService(
      httpClient: client,
      projectId: 'flrd-community',
      apiKey: 'test-key',
    );

void main() {
  test('mock mode is a no-op and never calls http', () async {
    var calls = 0;
    final service = CommunityService(
      httpClient: MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      }),
      projectId: '',
      apiKey: '',
    );
    expect(service.isMockMode, isTrue);
    expect(await service.ensureProfile(_user), isNull);
    expect(calls, 0);
  });

  test('mock token is a no-op even with config', () async {
    var calls = 0;
    final service = _service(MockClient((_) async {
      calls++;
      return http.Response('{}', 200);
    }));
    final mockUser = _user.copyWith(idToken: 'mock_jwt_token_community');
    expect(await service.ensureProfile(mockUser), isNull);
    expect(calls, 0);
  });

  test('existing profile is returned with a single GET', () async {
    final paths = <String>[];
    final service = _service(MockClient((request) async {
      paths.add(request.url.path);
      return http.Response(jsonEncode(_profileDoc(37)), 200);
    }));
    final profile = await service.ensureProfile(_user);
    expect(profile?.memberNumber, 37);
    expect(profile?.badges, ['founder']);
    expect(paths.length, 1);
  });

  test('first login creates profile in one atomic commit with next number',
      () async {
    var profileGets = 0;
    Map<String, dynamic>? commitBody;
    final service = _service(MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/publicProfiles/uid-1')) {
        profileGets++;
        if (profileGets == 1) return http.Response('{}', 404);
        return http.Response(jsonEncode(_profileDoc(100)), 200);
      }
      if (path.endsWith('/stats/counters')) {
        return http.Response(
          jsonEncode({
            'fields': {
              'memberCount': {'integerValue': '41'},
            },
            'updateTime': '2026-12-25T14:00:00Z',
          }),
          200,
        );
      }
      if (path.endsWith(':commit')) {
        commitBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('{}', 200);
      }
      return http.Response('unexpected $path', 500);
    }));

    final profile = await service.ensureProfile(_user);
    expect(profile?.memberNumber, 100);

    final writes = commitBody!['writes'] as List<dynamic>;
    expect(commitBody!.containsKey('transaction'), isFalse);
    // Counter preconditioned on the updateTime we read.
    final counterWrite = writes[0] as Map<String, dynamic>;
    expect(counterWrite['currentDocument'],
        {'updateTime': '2026-12-25T14:00:00Z'});
    expect(
      ((counterWrite['update'] as Map)['fields'] as Map)['memberCount'],
      {'integerValue': '100'},
    );
    // Profile create is exists:false with server-time createdAt transform.
    final profileWrite = writes[3] as Map<String, dynamic>;
    expect(profileWrite['currentDocument'], {'exists': false});
    final transform = writes[4] as Map<String, dynamic>;
    expect(
      ((transform['transform'] as Map)['fieldTransforms'] as List).single,
      {'fieldPath': 'createdAt', 'setToServerValue': 'REQUEST_TIME'},
    );
    // Private doc carries no privileged plan/credit fields.
    final privateFields =
        ((writes[1] as Map)['update'] as Map)['fields'] as Map;
    expect(privateFields.keys, ['email']);
  });

  test('contention (409) retries and succeeds', () async {
    var commits = 0;
    var profileGets = 0;
    final service = _service(MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/publicProfiles/uid-1')) {
        profileGets++;
        // Initial check + re-check after abort: still missing.
        // Final re-read after successful commit: exists as #100.
        if (commits >= 2) {
          return http.Response(jsonEncode(_profileDoc(100)), 200);
        }
        return http.Response('{}', 404);
      }
      if (path.endsWith('/stats/counters')) {
        return http.Response(
          jsonEncode({
            'fields': {
              'memberCount': {'integerValue': '6'},
            },
            'updateTime': '2026-12-25T14:00:00Z',
          }),
          200,
        );
      }
      if (path.endsWith(':commit')) {
        commits++;
        return http.Response('{}', commits == 1 ? 409 : 200);
      }
      return http.Response('unexpected $path', 500);
    }));

    final profile = await service.ensureProfile(_user);
    expect(profile?.memberNumber, 100);
    expect(commits, 2);
    expect(profileGets, greaterThanOrEqualTo(2));
  });

  test('fetchByMemberNumber parses runQuery result', () async {
    final service = _service(MockClient((request) async {
      expect(request.url.path.endsWith(':runQuery'), isTrue);
      return http.Response(
          jsonEncode([
            {'document': _profileDoc(135), 'readTime': '2026-12-25T15:00:00Z'}
          ]),
          200);
    }));
    final profile = await service.fetchByMemberNumber(135);
    expect(profile?.memberNumber, 135);
    expect(profile?.uid, 'uid-1');
  });

  test('fetchByMemberNumber returns null for unclaimed number', () async {
    final service = _service(MockClient((_) async {
      return http.Response(jsonEncode([{}]), 200);
    }));
    expect(await service.fetchByMemberNumber(7), isNull);
  });

  test('toggleUp creates up doc, self-up is refused', () async {
    var commits = 0;
    final service = _service(MockClient((request) async {
      if (request.method == 'GET') return http.Response('{}', 404);
      if (request.url.path.endsWith(':commit')) {
        commits++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final write = (body['writes'] as List).first as Map;
        expect(
            (write['update'] as Map)['name'], contains('ups/target-9_uid-1'));
        return http.Response('{}', 200);
      }
      return http.Response('unexpected', 500);
    }));
    expect(await service.toggleUp(_user, 'target-9'), isTrue);
    expect(commits, 1);
    expect(await service.toggleUp(_user, 'uid-1'), isNull);
  });

  test('updatePublicLinks patches links and rejects non-https', () async {
    var patches = 0;
    final service = _service(MockClient((request) async {
      expect(request.method, 'PATCH');
      patches++;
      return http.Response('{}', 200);
    }));
    expect(
        await service.updatePublicLinks(_user,
            githubUrl: 'https://github.com/iRoobsoN',
            siteUrl: '',
            projects: ['https://github.com/iRoobsoN/flrd']),
        isTrue);
    expect(patches, 1);
    expect(
        await service.updatePublicLinks(_user,
            githubUrl: 'http://inseguro', siteUrl: '', projects: []),
        isFalse);
    expect(patches, 1);
  });

  test('persistent failure returns null instead of throwing', () async {
    final service = _service(MockClient((_) async {
      return http.Response('boom', 500);
    }));
    expect(await service.ensureProfile(_user), isNull);
  });
}
