import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../content/catalog.dart';
import '../../content/insights.dart';
import '../../core/format.dart';
import '../../data/news.dart';
import '../store_scope.dart';
import '../widgets/common.dart';
import 'concept_screen.dart';
import 'scenario_detail_screen.dart';

const _interestDomain = {
  'Finance': 'finance',
  'Consulting': 'strategy',
  'Marketing': 'marketing',
  'Operations': 'operations',
  'Product': 'product',
  'Entrepreneurship': 'startups',
  'General management': 'erp',
};

/// Insights: curated posts per domain, live headlines and links to the
/// concepts and simulations that practise them.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  String? _domain;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final interests = store.profile?.careerInterests ?? const [];
    _domain ??= interests
            .map((i) => _interestDomain[i])
            .firstWhere((d) => d != null, orElse: () => null) ??
        'finance';
    final domain = insightDomainById(_domain!)!;
    final posts = postsFor(domain.id);
    final read = store.readPosts;
    final primers =
        concepts.where((c) => domain.subjectIds.contains(c.subjectId));
    final practise =
        scenarios.where((s) => domain.subjectIds.contains(s.subjectId));
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: PageBody(
        children: [
          Text('Tools, trends and interview briefs by domain',
              style: t.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in insightDomains)
                ChoiceChip(
                  label: Text(d.name),
                  selected: d.id == domain.id,
                  onSelected: (_) => setState(() => _domain = d.id),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
              '${read.length} of ${insightPosts.length} posts read · '
              '${posts.where((p) => read.containsKey(p.id)).length} of '
              '${posts.length} in ${domain.name}',
              style: t.textTheme.bodySmall),
          const SizedBox(height: 8),
          for (final p in posts)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: Icon(p.kind == InsightKind.tools
                    ? Icons.handyman_outlined
                    : Icons.record_voice_over_outlined),
                title: Text(p.title),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.dek),
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, runSpacing: 4, children: [
                        Pill(p.kind == InsightKind.tools
                            ? 'Tools'
                            : 'Interview brief'),
                        Pill('${p.minutes} min read',
                            icon: Icons.schedule),
                        if (read.containsKey(p.id))
                          Pill('Read',
                              icon: Icons.check,
                              color: t.colorScheme.secondaryContainer),
                      ]),
                    ],
                  ),
                ),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => InsightPostScreen(postId: p.id))),
              ),
            ),
          _Headlines(key: ValueKey(domain.id), domain: domain),
          if (primers.isNotEmpty)
            SectionCard(
              title: 'Concept primers',
              subtitle: 'Short explanations you can use in an answer',
              child: Column(
                children: [
                  for (final c in primers)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(c.name),
                      subtitle: Text(c.summary,
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  ConceptScreen(conceptId: c.id))),
                    ),
                ],
              ),
            ),
          if (practise.isNotEmpty)
            SectionCard(
              title: 'Practise it',
              child: Column(
                children: [
                  for (final s in practise)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.play_circle_outline),
                      title: Text(s.title),
                      subtitle: Text('${s.role} · ${s.durationLabel}'),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  ScenarioDetailScreen(scenarioId: s.id))),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Headlines extends StatefulWidget {
  const _Headlines({super.key, required this.domain});
  final InsightDomain domain;

  @override
  State<_Headlines> createState() => _HeadlinesState();
}

class _HeadlinesState extends State<_Headlines> {
  Future<NewsResult>? _future;

  void _load({bool refresh = false}) {
    _future = context.storeRead.news
        .headlines(widget.domain.id, widget.domain.newsQuery,
            refresh: refresh);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_future == null) _load();
  }

  Future<void> _open(String url) async {
    final ok = await launchUrl(Uri.parse(url),
        mode: LaunchMode.externalApplication);
    if (!ok && mounted) showMessage(context, 'Could not open the link.');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final search = NewsService.searchUrl(widget.domain.newsQuery).toString();
    return SectionCard(
      title: 'Live headlines · ${widget.domain.name}',
      subtitle: 'Last 7 days from Google News · links open the publisher',
      trailing: IconButton(
        tooltip: 'Refresh headlines',
        icon: const Icon(Icons.refresh),
        onPressed: () => setState(() => _load(refresh: true)),
      ),
      child: FutureBuilder<NewsResult>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final r = snap.data ?? const NewsResult([]);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final h in r.items.take(8))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const Icon(Icons.article_outlined),
                  title: Text(h.title),
                  subtitle: Text([
                    if (h.source.isNotEmpty) h.source,
                    if (h.published != null) formatDate(h.published!.toLocal()),
                  ].join(' · ')),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => _open(h.link),
                ),
              if (r.items.isEmpty || r.error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    r.items.isEmpty
                        ? 'Live headlines are not available in this view '
                            '(browsers block reading news feeds directly). '
                            'Open them in a new tab instead.'
                        : 'Showing headlines saved '
                            '${formatDateTime(r.fetchedAt!)}; the latest '
                            'could not be loaded.',
                    style: t.textTheme.bodySmall,
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Open the latest in Google News'),
                  onPressed: () => _open(search),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class InsightPostScreen extends StatefulWidget {
  const InsightPostScreen({super.key, required this.postId});
  final String postId;

  @override
  State<InsightPostScreen> createState() => _InsightPostScreenState();
}

class _InsightPostScreenState extends State<InsightPostScreen> {
  bool _marked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_marked) {
      _marked = true;
      final store = context.storeRead;
      Future.microtask(() => store.markPostRead(widget.postId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = postById(widget.postId)!;
    final domain = insightDomainById(p.domainId)!;
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(domain.name)),
      body: PageBody(
        maxWidth: 760,
        children: [
          Text(p.title, style: t.textTheme.headlineSmall),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 4, children: [
            Pill(p.kind == InsightKind.tools ? 'Tools' : 'Interview brief'),
            Pill('${p.minutes} min read', icon: Icons.schedule),
            Pill('As of $insightsAsOf', icon: Icons.event),
          ]),
          const SizedBox(height: 12),
          Text(p.intro, style: t.textTheme.bodyLarge),
          const SizedBox(height: 12),
          if (p.tools.isNotEmpty)
            SectionCard(
              title: 'Tools to know',
              child: Column(
                children: [
                  for (final tool in p.tools)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: const Icon(Icons.build_circle_outlined),
                      title: Text(tool.name,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(tool.use),
                    ),
                ],
              ),
            ),
          if (p.points.isNotEmpty)
            SectionCard(
              title: p.kind == InsightKind.brief
                  ? 'Talking points'
                  : 'What interviewers look for',
              child: BulletList(p.points),
            ),
          if (p.questions.isNotEmpty)
            SectionCard(
              title: 'Questions to prepare',
              child: BulletList(p.questions, icon: Icons.help_outline),
            ),
          if (p.follow.isNotEmpty)
            SectionCard(
              title: 'Where to follow it',
              child: BulletList(p.follow, icon: Icons.bookmark_outline),
            ),
          Card(
            color: t.colorScheme.surfaceContainerHigh,
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: Text(insightsNotice),
            ),
          ),
        ],
      ),
    );
  }
}
