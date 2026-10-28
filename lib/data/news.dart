import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import 'persistence.dart';

class Headline {
  const Headline({
    required this.title,
    required this.source,
    required this.link,
    this.published,
  });
  final String title;
  final String source;
  final String link;
  final DateTime? published;

  Map<String, dynamic> toJson() => {
        'title': title,
        'source': source,
        'link': link,
        'published': published?.toIso8601String(),
      };
  factory Headline.fromJson(Map<String, dynamic> j) => Headline(
        title: j['title'] as String,
        source: j['source'] as String? ?? '',
        link: j['link'] as String,
        published: j['published'] == null
            ? null
            : DateTime.tryParse(j['published'] as String),
      );
}

class NewsResult {
  const NewsResult(this.items, {this.fetchedAt, this.error});
  final List<Headline> items;
  final DateTime? fetchedAt;

  /// Set when the latest fetch failed; [items] may then be a cached copy.
  final String? error;
}

/// Live headlines from the Google News RSS search feed, cached locally.
///
/// Browsers block cross-origin reads of the feed, so on the web build the
/// fetch usually fails and the UI offers to open the search in a new tab.
class NewsService {
  NewsService(this._kv, {http.Client Function()? client})
      : _client = client ?? http.Client.new;

  final KeyValueStore _kv;
  final http.Client Function() _client;
  static const maxAge = Duration(hours: 3);

  static Uri feedUrl(String query) =>
      Uri.https('news.google.com', '/rss/search', {
        'q': '$query when:7d',
        'hl': 'en-IN',
        'gl': 'IN',
        'ceid': 'IN:en',
      });

  static Uri searchUrl(String query) =>
      Uri.https('news.google.com', '/search', {
        'q': '$query when:7d',
        'hl': 'en-IN',
        'gl': 'IN',
        'ceid': 'IN:en',
      });

  Future<NewsResult?> cached(String domainId) async {
    final raw = await _kv.read('news:$domainId');
    if (raw == null) return null;
    try {
      final j = (jsonDecode(raw) as Map).cast<String, dynamic>();
      return NewsResult(
        (j['items'] as List)
            .map((e) => Headline.fromJson((e as Map).cast()))
            .toList(),
        fetchedAt: DateTime.parse(j['fetchedAt'] as String),
      );
    } catch (_) {
      return null;
    }
  }

  Future<NewsResult> headlines(String domainId, String query,
      {bool refresh = false}) async {
    final cache = await cached(domainId);
    if (!refresh &&
        cache != null &&
        DateTime.now().difference(cache.fetchedAt!) < maxAge) {
      return cache;
    }
    final client = _client();
    try {
      final res = await client
          .get(feedUrl(query))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        throw Exception('HTTP ${res.statusCode}');
      }
      final items = parse(utf8.decode(res.bodyBytes)).take(12).toList();
      final now = DateTime.now();
      await _kv.write(
          'news:$domainId',
          jsonEncode({
            'fetchedAt': now.toIso8601String(),
            'items': items.map((e) => e.toJson()).toList(),
          }));
      return NewsResult(items, fetchedAt: now);
    } catch (e) {
      return NewsResult(cache?.items ?? const [],
          fetchedAt: cache?.fetchedAt,
          error: 'Live headlines could not be loaded here.');
    } finally {
      client.close();
    }
  }

  static List<Headline> parse(String xml) {
    final doc = XmlDocument.parse(xml);
    final out = <Headline>[];
    for (final item in doc.findAllElements('item')) {
      String text(String name) =>
          item.getElement(name)?.innerText.trim() ?? '';
      var title = text('title');
      final source = text('source');
      // Google News appends " - Source" to titles.
      if (source.isNotEmpty && title.endsWith(' - $source')) {
        title = title.substring(0, title.length - source.length - 3);
      }
      final link = text('link');
      if (title.isEmpty || link.isEmpty) continue;
      out.add(Headline(
        title: title,
        source: source,
        link: link,
        published: _parseDate(text('pubDate')),
      ));
    }
    out.sort((a, b) => (b.published ?? DateTime(1970))
        .compareTo(a.published ?? DateTime(1970)));
    return out;
  }

  static const _months = {
    'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6,
    'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12,
  };

  /// Parses RFC 822 dates such as "Fri, 24 Oct 2026 08:15:00 GMT".
  static DateTime? _parseDate(String s) {
    final m = RegExp(r'(\d{1,2}) (\w{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2})')
        .firstMatch(s);
    if (m == null) return null;
    final month = _months[m.group(2)];
    if (month == null) return null;
    return DateTime.utc(int.parse(m.group(3)!), month, int.parse(m.group(1)!),
        int.parse(m.group(4)!), int.parse(m.group(5)!),
        int.parse(m.group(6)!));
  }
}
