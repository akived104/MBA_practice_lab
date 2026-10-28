import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mba_practice_lab/content/catalog.dart';
import 'package:mba_practice_lab/content/insights.dart';
import 'package:mba_practice_lab/data/app_store.dart';
import 'package:mba_practice_lab/data/models.dart';
import 'package:mba_practice_lab/data/news.dart';
import 'package:mba_practice_lab/data/persistence.dart';
import 'package:mba_practice_lab/data/progress.dart';
import 'package:mba_practice_lab/engine/registry.dart';
import 'package:mba_practice_lab/engine/working_capital_engine.dart';
import 'package:mba_practice_lab/ui/transcript_pdf.dart';

const rss = '''<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0"><channel><title>News</title>
<item><title>RBI holds rates steady - Business Daily</title>
<link>https://example.com/a</link>
<pubDate>Fri, 24 Oct 2026 08:15:00 GMT</pubDate>
<source url="https://example.com">Business Daily</source></item>
<item><title>Markets rally on earnings - Market Wire</title>
<link>https://example.com/b</link>
<pubDate>Sat, 25 Oct 2026 03:00:00 GMT</pubDate>
<source url="https://example.com">Market Wire</source></item>
</channel></rss>''';

Future<AppStore> completedStore(MemoryStore kv) async {
  final store = AppStore(kv);
  await store.load();
  await store.signUp(
      email: 'asha@example.com', name: 'Asha', password: 'secret123');
  await store.saveProfile(UserProfile(name: 'Asha', createdAt: DateTime(2026)));
  final s = await store.startSession(
      scenarioId: WorkingCapitalEngine.id, seed: 42);
  await store.savePlan(s.id,
      const SessionPlan(objective: 'o', assumptions: 'a', strategy: 's'));
  final e = engineFor(s.scenarioId);
  for (var r = 1; r <= e.roundCount; r++) {
    await store.submitRound(
        sessionId: s.id,
        round: r,
        decisions: Map.of(store.session(s.id)!.draftDecisions),
        journal: const JournalEntry(
          objective: 'o',
          informationUsed: ['x'],
          assumptions: 'a',
          rejectedAlternative: 'r',
          expectation: 'e',
          predictedValue: 1500000,
        ));
    await store.savePostReflection(s.id, r,
        const PostReflection(assumptionFailed: 'x', nextAdjustment: 'y'));
  }
  await store.saveDebrief(
      s.id,
      Debrief(
        reflections: {
          for (var i = 0; i < e.debriefQuestions.length; i++) i: 'a'
        },
        memo: List.filled(120, 'word').join(' '),
        transferChoice: e.transfer.correctIndex,
        transferAnswer: 'because',
        doDifferently: 'borrow earlier',
      ));
  await store.completeSession(s.id);
  return store;
}

void main() {
  group('Insights content', () {
    test('every domain has posts and every post a known domain', () {
      for (final d in insightDomains) {
        expect(postsFor(d.id), isNotEmpty, reason: d.id);
      }
      for (final p in insightPosts) {
        expect(insightDomainById(p.domainId), isNotNull, reason: p.id);
        expect(p.points, isNotEmpty, reason: p.id);
      }
      expect(insightPosts.map((p) => p.id).toSet().length,
          insightPosts.length);
    });

    test('concept primers exist for most domains', () {
      final withPrimers = insightDomains.where((d) =>
          concepts.any((c) => d.subjectIds.contains(c.subjectId)));
      expect(withPrimers.length, greaterThanOrEqualTo(7));
    });
  });

  group('News service', () {
    test('parses the feed, strips source suffixes and sorts newest first',
        () {
      final items = NewsService.parse(rss);
      expect(items.map((h) => h.title),
          ['Markets rally on earnings', 'RBI holds rates steady']);
      expect(items.first.source, 'Market Wire');
      expect(items.first.published, DateTime.utc(2026, 10, 25, 3));
    });

    test('caches results and falls back to the cache on failure', () async {
      final kv = MemoryStore();
      var fail = false;
      var calls = 0;
      final service = NewsService(kv,
          client: () => MockClient((req) async {
                calls++;
                expect(req.url.host, 'news.google.com');
                return fail ? http.Response('nope', 500) : http.Response(rss, 200);
              }));
      final first = await service.headlines('finance', 'RBI');
      expect(first.items.length, 2);
      expect(first.error, isNull);
      await service.headlines('finance', 'RBI');
      expect(calls, 1, reason: 'fresh cache is reused');
      fail = true;
      final failed = await service.headlines('finance', 'RBI', refresh: true);
      expect(failed.error, isNotNull);
      expect(failed.items.length, 2, reason: 'stale cache shown');
    });
  });

  group('Progress', () {
    test('report reflects a completed attempt and reading', () async {
      final store = await completedStore(MemoryStore());
      await store.markPostRead(insightPosts.first.id);
      await store.markPostRead(insightPosts.first.id);
      final r = ProgressReport.of(store);
      expect(r.scenariosCompleted, 1);
      expect(r.scenariosAvailable, engines.length);
      expect(r.roundsLocked, engineFor(WorkingCapitalEngine.id).roundCount);
      expect(r.reflections, r.roundsLocked);
      expect(r.transferCorrect, 1);
      expect(r.insightsRead, 1);
      expect(r.index, inInclusiveRange(1, 100));
      expect(r.milestones.first.achieved, isTrue);
      expect(r.calibrationOverall, isNotNull);
    });

    test('the verification code is stable and checkable from a backup',
        () async {
      final store = await completedStore(MemoryStore());
      final r = ProgressReport.of(store);
      expect(r.verificationCode, matches(RegExp(r'^MPL-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$')));
      expect(ProgressReport.of(store).verificationCode, r.verificationCode);
      final v = ProgressReport.verifyBackup(store.exportMyData());
      expect(v, isNotNull);
      expect(v!.$1, r.verificationCode);
      expect(v.$2, 1);
      // Tampering with an attempt changes the code.
      final tampered = store.exportMyData().replaceFirst(
          RegExp(r'"completedAt": "[^"]+"'), '"completedAt": "2020-01-01T00:00:00.000Z"');
      expect(ProgressReport.verifyBackup(tampered)!.$1,
          isNot(r.verificationCode));
      expect(ProgressReport.verifyBackup('not json'), isNull);
    });

    test('the transcript PDF is generated', () async {
      final store = await completedStore(MemoryStore());
      final bytes = await buildTranscriptPdf(ProgressReport.of(store));
      expect(bytes.length, greaterThan(1000));
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });

    test('reading history is per account and survives a restore', () async {
      final store = await completedStore(MemoryStore());
      await store.markPostRead('finance-brief');
      final backup = store.exportMyData();
      await store.logOut();
      await store.signUp(
          email: 'ravi@example.com', name: 'Ravi', password: 'another123');
      expect(store.readPosts, isEmpty);
      await store.restoreBackup(backup);
      expect(store.readPosts.keys, contains('finance-brief'));
    });
  });
}
