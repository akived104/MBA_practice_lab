/// Shared contract for every scenario's rules engine.
///
/// Engines are pure and deterministic: given a state, the decisions for a
/// round, the condition set and the seed, they always produce the same
/// result. All money is in rupees. Engines never depend on Flutter, so they
/// can be moved to a server unchanged (the spec asks for server-side
/// calculation once a backend exists).
library;

import 'dart:convert';

typedef SimState = Map<String, dynamic>;
typedef Decisions = Map<String, dynamic>;

SimState cloneState(SimState s) =>
    (jsonDecode(jsonEncode(s)) as Map).cast<String, dynamic>();

enum DecisionKind { slider, choice, toggle }

class ChoiceOption {
  const ChoiceOption(this.value, this.label, [this.detail = '']);
  final String value;
  final String label;
  final String detail;
}

class DecisionSpec {
  const DecisionSpec({
    required this.id,
    required this.label,
    required this.help,
    required this.kind,
    this.min = 0,
    this.max = 0,
    this.step = 1,
    this.options = const [],
    this.format = MetricFormat.number,
    required this.defaultValue,
    this.concept = '',
    this.group = '',
    this.unit = '',
  });

  final String id;
  final String label;
  final String help;
  final DecisionKind kind;
  final double min;
  final double max;
  final double step;
  final List<ChoiceOption> options;
  final MetricFormat format;
  final Object defaultValue;

  /// Concept id this decision exercises (links back to the concept map).
  final String concept;

  /// Panel heading the control is grouped under (e.g. "Sales", "Purchasing").
  final String group;

  /// Suffix shown after slider values (e.g. "%") when the format has none.
  final String unit;
}

enum Severity { error, warning }

class ValidationIssue {
  const ValidationIssue(this.severity, this.message, {this.field});
  final Severity severity;
  final String message;
  final String? field;
  bool get isError => severity == Severity.error;
}

enum MetricFormat { lakh, crore, units, percent, number, weeks, rupees, score }

class MetricDef {
  const MetricDef(
    this.key,
    this.label,
    this.format, {
    this.higherIsBetter = true,
    this.headline = false,
    this.description = '',
  });
  final String key;
  final String label;
  final MetricFormat format;
  final bool higherIsBetter;
  final bool headline;
  final String description;
}

class LedgerLine {
  const LedgerLine(this.label, this.amount, {this.isTotal = false});
  final String label;
  final double amount;
  final bool isTotal;

  Map<String, dynamic> toJson() =>
      {'label': label, 'amount': amount, 'isTotal': isTotal};
  factory LedgerLine.fromJson(Map<String, dynamic> j) => LedgerLine(
      j['label'] as String, (j['amount'] as num).toDouble(),
      isTotal: j['isTotal'] as bool? ?? false);
}

class FeedbackItem {
  const FeedbackItem(this.text, {this.conceptId});
  final String text;
  final String? conceptId;

  Map<String, dynamic> toJson() => {'text': text, 'conceptId': conceptId};
  factory FeedbackItem.fromJson(Map<String, dynamic> j) =>
      FeedbackItem(j['text'] as String, conceptId: j['conceptId'] as String?);
}

class StakeholderMessage {
  const StakeholderMessage(this.from, this.role, this.text,
      {this.subject = '', this.urgent = false});
  final String from;
  final String role;
  final String text;

  /// Inbox subject line; empty shows the first words of [text].
  final String subject;
  final bool urgent;

  Map<String, dynamic> toJson() => {
        'from': from,
        'role': role,
        'text': text,
        if (subject.isNotEmpty) 'subject': subject,
        if (urgent) 'urgent': true,
      };
  factory StakeholderMessage.fromJson(Map<String, dynamic> j) =>
      StakeholderMessage(
          j['from'] as String, j['role'] as String, j['text'] as String,
          subject: j['subject'] as String? ?? '',
          urgent: j['urgent'] as bool? ?? false);
}

class EvidenceDoc {
  const EvidenceDoc({
    required this.id,
    required this.title,
    required this.type,
    required this.body,
    this.table = const [],
    this.code = '',
  });
  final String id;
  final String title;

  /// Report code for ERP-style screens (e.g. "FI-01"). Documents with a
  /// code are shown together in the ERP reports view.
  final String code;

  /// Report, email, statement, market data, customer data...
  final String type;
  final String body;

  /// Optional rows; first row is the header.
  final List<List<String>> table;
}

class RoundBrief {
  const RoundBrief({
    required this.title,
    required this.situation,
    required this.tests,
    required this.evidence,
    this.messages = const [],
    this.headlines = const [],
  });
  final String title;
  final String situation;

  /// What the round is designed to test (shown in the debrief, not before).
  final String tests;
  final List<EvidenceDoc> evidence;
  final List<StakeholderMessage> messages;

  /// Short simulated news items shown as a market ticker.
  final List<String> headlines;
}

class RoundResult {
  RoundResult({
    required this.state,
    required this.metrics,
    required this.ledger,
    required this.outcome,
    required this.concept,
    required this.messages,
    this.warnings = const [],
  });

  final SimState state;
  final Map<String, double> metrics;

  /// Cash (or flow) reconciliation for the round.
  final List<LedgerLine> ledger;
  final List<FeedbackItem> outcome;
  final List<FeedbackItem> concept;
  final List<StakeholderMessage> messages;
  final List<String> warnings;

  Map<String, dynamic> toJson() => {
        'state': state,
        'metrics': metrics,
        'ledger': ledger.map((e) => e.toJson()).toList(),
        'outcome': outcome.map((e) => e.toJson()).toList(),
        'concept': concept.map((e) => e.toJson()).toList(),
        'messages': messages.map((e) => e.toJson()).toList(),
        'warnings': warnings,
      };

  factory RoundResult.fromJson(Map<String, dynamic> j) => RoundResult(
        state: (j['state'] as Map).cast<String, dynamic>(),
        metrics: (j['metrics'] as Map)
            .map((k, v) => MapEntry(k as String, (v as num).toDouble())),
        ledger: (j['ledger'] as List)
            .map((e) => LedgerLine.fromJson((e as Map).cast()))
            .toList(),
        outcome: (j['outcome'] as List)
            .map((e) => FeedbackItem.fromJson((e as Map).cast()))
            .toList(),
        concept: (j['concept'] as List)
            .map((e) => FeedbackItem.fromJson((e as Map).cast()))
            .toList(),
        messages: (j['messages'] as List)
            .map((e) => StakeholderMessage.fromJson((e as Map).cast()))
            .toList(),
        warnings: (j['warnings'] as List? ?? const []).cast<String>(),
      );
}

class TransferQuestion {
  const TransferQuestion({
    required this.situation,
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanation,
    required this.prompt,
  });
  final String situation;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;

  /// Written follow-up asking the student to justify the choice.
  final String prompt;
}

/// The condition sets every engine supports. "standard" is the controlled
/// event schedule; "alternative" is used to test transfer and robustness.
const conditionLabels = {
  'standard': 'Standard conditions',
  'alternative': 'Alternative conditions',
};

abstract class ScenarioEngine {
  String get scenarioId;

  /// Bumped whenever rules or parameters change. Stored on every session.
  String get version;
  int get roundCount;
  String get roundUnit; // "Month", "Week"...

  List<MetricDef> get metrics;

  /// Metric the decision journal asks the student to predict each round.
  String get predictionMetric;

  /// Plain-language list of model rules and assumptions shown in the brief.
  List<String> get assumptions;

  /// Order of events inside a round, shown in the brief.
  List<String> get orderOfEvents;

  List<String> get debriefQuestions;
  TransferQuestion get transfer;

  /// Heading for the round's ledger on the results screen.
  String get ledgerTitle => 'Profit reconciliation';

  /// Money format for the ledger lines.
  MetricFormat get ledgerFormat => MetricFormat.lakh;
  String get memoPrompt;

  SimState initialState(String conditions, int seed);

  /// Metrics describing the starting position, before round 1.
  Map<String, double> openingMetrics(SimState state);

  RoundBrief roundBrief(SimState state, int round, String conditions);

  List<DecisionSpec> decisionSpecs(SimState state, int round, String conditions);

  List<ValidationIssue> validate(
      SimState state, Decisions d, int round, String conditions);

  RoundResult simulate(
      SimState state, Decisions d, int round, String conditions, int seed);

  /// Rule-based reasoning hints that compare the journal to what happened.
  List<FeedbackItem> reasoningHints({
    required SimState before,
    required Decisions decisions,
    required RoundResult result,
    required double? predicted,
    required String assumptions,
  });

  Decisions defaultDecisions(SimState state, int round, String conditions,
      {Decisions? previous}) {
    final out = <String, dynamic>{};
    for (final s in decisionSpecs(state, round, conditions)) {
      final prev = previous?[s.id];
      if (prev != null &&
          s.kind == DecisionKind.choice &&
          s.options.any((o) => o.value == prev)) {
        out[s.id] = prev;
      } else if (prev is num && s.kind == DecisionKind.slider) {
        out[s.id] = prev.clamp(s.min, s.max).toDouble();
      } else {
        out[s.id] = s.defaultValue;
      }
    }
    return out;
  }
}

double numOf(Decisions d, String key, [double fallback = 0]) {
  final v = d[key];
  if (v is num) return v.toDouble();
  return fallback;
}

bool boolOf(Decisions d, String key) => d[key] == true;

String strOf(Decisions d, String key, String fallback) {
  final v = d[key];
  return v is String ? v : fallback;
}

double d0(dynamic v) => (v as num).toDouble();
