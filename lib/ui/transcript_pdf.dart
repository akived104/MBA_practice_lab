import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../content/catalog.dart';
import '../core/format.dart';
import '../data/progress.dart';

/// The built-in PDF fonts cover Latin-1 only, so symbols are spelled out.
String _ascii(String s) => s
    .replaceAll('₹', 'Rs ')
    .replaceAll('−', '-')
    .replaceAll('–', '-')
    .replaceAll('—', '-')
    .replaceAll('’', "'")
    .replaceAll('‘', "'")
    .replaceAll('“', '"')
    .replaceAll('”', '"')
    .replaceAll('…', '...')
    .replaceAll('×', 'x')
    .replaceAll('≥', '>=')
    .replaceAll('·', '-')
    .replaceAll('✓', 'Yes');

String _pct(double? v) => v == null ? '-' : '${(v * 100).round()}%';

/// A one-to-two page practice transcript: proof of what the learner has
/// practised, with a verification code. It is not a grade or credential.
Future<Uint8List> buildTranscriptPdf(ProgressReport r) async {
  final doc = pw.Document(
      title: 'MBA Practice Lab transcript', author: 'MBA Practice Lab');
  final accent = PdfColor.fromInt(0xFF1F5F8B);
  pw.Widget h(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
        child: pw.Text(_ascii(text),
            style: pw.TextStyle(
                fontSize: 13, fontWeight: pw.FontWeight.bold, color: accent)),
      );
  pw.Widget table(List<List<String>> rows, {List<double>? widths}) =>
      pw.TableHelper.fromTextArray(
        data: [
          for (final row in rows) [for (final c in row) _ascii(c)]
        ],
        headerStyle:
            pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
        cellStyle: const pw.TextStyle(fontSize: 9),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
        cellAlignment: pw.Alignment.centerLeft,
        columnWidths: widths == null
            ? null
            : {
                for (var i = 0; i < widths.length; i++)
                  i: pw.FlexColumnWidth(widths[i])
              },
      );

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(36),
    footer: (ctx) => pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(_ascii('Verification code ${r.verificationCode}'),
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
        pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
      ],
    ),
    build: (ctx) => [
      pw.Container(
        padding: const pw.EdgeInsets.all(14),
        decoration: pw.BoxDecoration(
            color: accent, borderRadius: pw.BorderRadius.circular(6)),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('MBA Practice Lab - Practice transcript',
                style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            pw.Text(
                _ascii('${r.name} - ${r.email} - generated '
                    '${formatDate(r.generatedAt)}'),
                style: const pw.TextStyle(color: PdfColors.white, fontSize: 10)),
          ],
        ),
      ),
      pw.SizedBox(height: 10),
      pw.Text(
          'This transcript records simulated practice in MBA Practice Lab. '
          'It is not a grade, credential or record of real work experience. '
          'The progress index measures practice and reflection, not ability.',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800)),
      h('Summary'),
      table([
        ['Measure', 'Result'],
        ['Progress index', '${r.index} / 100 (${r.level})'],
        ['Simulations completed',
          '${r.scenariosCompleted} of ${r.scenariosAvailable}'],
        ['Subjects practised', '${r.subjectsPractised} of ${r.subjectsAvailable}'],
        ['Rounds locked with a decision journal', '${r.roundsLocked}'],
        ['Post-round reflections', '${r.reflections}'],
        ['Transfer questions correct',
          r.transferAnswered == 0
              ? '-'
              : '${r.transferCorrect} of ${r.transferAnswered}'],
        ['Forecast accuracy (early -> recent)',
          r.calibrationEarly == null
              ? _pct(r.calibrationOverall)
              : '${_pct(r.calibrationEarly)} -> ${_pct(r.calibrationRecent)}'],
        ['Insights posts read', '${r.insightsRead}'],
        ['Coach debriefs', '${r.coachDebriefs}'],
        ['Mock interviews scored',
          r.mockInterviews == 0
              ? '0'
              : '${r.mockInterviews} (best ${r.bestInterviewScore}/5)'],
      ], widths: [3, 2]),
      h('How the progress index is calculated'),
      table([
        ['Component', 'Weight', 'Your score'],
        for (final e in r.components.entries)
          [
            e.key,
            '${(ProgressReport.weights[e.key]! * 100).round()}%',
            _pct(e.value)
          ],
      ], widths: [4, 1, 1.4]),
      h('Subjects'),
      table([
        ['Subject', 'Completed'],
        for (final s in r.subjects)
          [s.subject.name, '${s.completed} of ${s.available}'],
      ], widths: [4, 1.5]),
      if (r.completed.isNotEmpty) ...[
        h('Completed simulations'),
        table([
          ['Simulation', 'Conditions', 'Completed', 'Rounds', 'Transfer'],
          for (final s in r.completed)
            [
              scenarioById(s.scenarioId).title,
              s.conditions == 'alternative' ? 'Alternative' : 'Standard',
              formatDate(s.completedAt ?? s.updatedAt),
              '${s.rounds.length}',
              s.debrief.transferChoice == null ? '-' : 'Answered',
            ],
        ], widths: [3.5, 1.6, 1.6, 1, 1.3]),
      ],
      if (r.rubricAverages.isNotEmpty) ...[
        h('Faculty rubric (released reviews, average level 1-4)'),
        table([
          ['Dimension', 'Average'],
          for (final d in rubric)
            if (r.rubricAverages[d.id] != null)
              [d.name, r.rubricAverages[d.id]!.toStringAsFixed(1)],
        ], widths: [4, 1]),
      ],
      h('Milestones'),
      table([
        ['Milestone', 'Status'],
        for (final m in r.milestones)
          [m.title, m.achieved ? 'Achieved' : 'Not yet'],
      ], widths: [4, 1.5]),
      h('Concepts practised'),
      table([
        ['Concept', 'Status'],
        for (final c in r.concepts.where(
            (c) => c.status != MasteryStatus.notStarted))
          [c.concept.name, masteryLabel(c.status)],
      ], widths: [4, 1.5]),
      pw.SizedBox(height: 14),
      pw.Text(
          'Verification: the code ${r.verificationCode} is a fingerprint of '
          'the completed attempts listed above. With the learner\'s backup '
          'file, anyone can recompute it in the app (Progress > Verify a '
          'transcript). If any attempt is changed, the code changes.',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
    ],
  ));
  return doc.save();
}

String masteryLabel(MasteryStatus s) => switch (s) {
      MasteryStatus.notStarted => 'Not started',
      MasteryStatus.practised => 'In progress',
      MasteryStatus.needsWork => 'Review suggested',
      MasteryStatus.secure => 'Practised',
    };
