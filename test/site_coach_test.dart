import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mba_practice_lab/data/app_store.dart';
import 'package:mba_practice_lab/data/coach.dart';
import 'package:mba_practice_lab/data/news.dart';
import 'package:mba_practice_lab/data/persistence.dart';

AppStore storeWith(MockClient client, {Uri? origin}) {
  final kv = MemoryStore();
  return AppStore(kv,
      news: NewsService(kv,
          client: () => MockClient((_) async => http.Response('', 500))),
      coachClient: client,
      siteOrigin: origin);
}

void main() {
  final site = Uri.parse('https://practicelabmba.netlify.app/home');

  test('uses the site coach when its key is set', () async {
    final seen = <Uri>[];
    final store = storeWith(MockClient((r) async {
      seen.add(r.url);
      return http.Response(jsonEncode({'ok': true, 'model': 'm'}), 200);
    }), origin: site);
    await store.load();
    expect(store.coachServer.isSet, isFalse);
    await store.discoverSiteCoach();
    expect(seen.single.toString(),
        'https://practicelabmba.netlify.app/api/coach/health');
    expect(store.coachServer.url, 'https://practicelabmba.netlify.app/api/coach');
    expect(store.coachBackend().isAi, isTrue);
  });

  test('stays offline without a key or without a site coach', () async {
    for (final res in [
      http.Response(jsonEncode({'ok': false, 'error': 'no key'}), 200),
      http.Response('<!DOCTYPE html><html></html>', 200),
      http.Response('', 404),
    ]) {
      final store = storeWith(MockClient((_) async => res), origin: site);
      await store.load();
      await store.discoverSiteCoach();
      expect(store.coachServer.isSet, isFalse);
      expect(store.coachBackend().isAi, isFalse);
    }
  });

  test('off the web there is nothing to discover', () async {
    var called = false;
    final store = storeWith(MockClient((_) async {
      called = true;
      return http.Response('{}', 200);
    }));
    await store.load();
    await store.discoverSiteCoach();
    expect(called, isFalse);
  });

  test('a coach set in Settings wins over the site coach', () async {
    final store = storeWith(
        MockClient((_) async => http.Response(jsonEncode({'ok': true}), 200)),
        origin: site);
    await store.load();
    await store.saveCoachServer(
        const CoachServerConfig(url: 'https://mine.example'));
    await store.discoverSiteCoach();
    expect(store.coachServer.url, 'https://mine.example');
  });

  test('errors sent in a streamed 200 body are shown', () async {
    final coach = RemoteCoach(
        const CoachServerConfig(url: 'https://x/api/coach'),
        client: MockClient((_) async => http.Response(
            '   ${jsonEncode({'error': 'The coach is busy right now.', 'status': 429})}',
            200)));
    await expectLater(
        coach.postJson('/v1/coach', {}),
        throwsA(isA<CoachException>()
            .having((e) => e.message, 'message', contains('busy'))
            .having((e) => e.offlineHelps, 'offlineHelps', isTrue)));

    final bad = RemoteCoach(const CoachServerConfig(url: 'https://x'),
        client: MockClient((_) async => http.Response(
            jsonEncode({'error': 'mode is wrong', 'status': 400}), 200)));
    await expectLater(bad.postJson('/v1/coach', {}),
        throwsA(isA<CoachException>().having((e) => e.offlineHelps, 'o', isFalse)));

    final ok = RemoteCoach(const CoachServerConfig(url: 'https://x'),
        client: MockClient((_) async =>
            http.Response('     ${jsonEncode({'reply': 'Hi'})}', 200)));
    expect((await ok.postJson('/v1/coach', {}))['reply'], 'Hi');
  });

  test('Test connection explains a missing key', () async {
    final coach = RemoteCoach(const CoachServerConfig(url: 'https://x'),
        client: MockClient((_) async => http.Response(
            jsonEncode({'ok': false, 'error': 'The AI key is not set up on the server yet.'}),
            200)));
    await expectLater(coach.check(),
        throwsA(isA<CoachException>().having((e) => e.message, 'm', contains('AI key'))));
  });
}
