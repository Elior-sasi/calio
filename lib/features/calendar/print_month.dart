import 'package:flutter/material.dart' show BuildContext;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import 'day_items.dart';

/// הדפסה / PDF של חודש: לוח בעברית מימין לשמאל, עם התאריך העברי והאירועים.
/// נפתח בגיליון ההדפסה של הטלפון (שם גם "שמירה כ-PDF" ושיתוף).
Future<void> printMonth(BuildContext context, int year, int month) async {
  final s = CalioScope.of(context);
  final regular = await PdfGoogleFonts.notoSansHebrewRegular();
  final bold = await PdfGoogleFonts.notoSansHebrewBold();
  final first = CivilDate(year, month, 1);
  final start = first.addDays(-first.weekday);
  final days = DateTime.utc(year, month + 1, 0).day;
  final rows = ((first.weekday + days) / 7).ceil();

  List<String> lines(CivilDate d) => [
        for (final i in itemsForDay(s, d))
          switch (i) {
            EventItem(:final event) => event.allDay
                ? event.title
                : '${hhmm(event.startUtc!.toLocal())} ${event.title}',
            HolidayItem(:final title) => title,
            ShabbatItem() => itemTitle(i),
            TaskItem(:final task) => '☐ ${task.title}',
          }
      ];

  final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      title: monthYearHe(year, month));
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4.landscape,
    margin: const pw.EdgeInsets.all(20),
    textDirection: pw.TextDirection.rtl,
    build: (_) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(children: [
          pw.Text(monthYearHe(year, month),
              style:
                  pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(width: 12),
          pw.Text(hebrewMonthRange(year, month),
              style:
                  const pw.TextStyle(fontSize: 14, color: PdfColors.grey700)),
        ]),
        pw.SizedBox(height: 8),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey200),
              children: [
                for (final l in weekdayNamesHe)
                  pw.Padding(
                      padding: const pw.EdgeInsets.all(4),
                      child: pw.Text(l,
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
              ],
            ),
            for (var w = 0; w < rows; w++)
              pw.TableRow(children: [
                for (var i = 0; i < 7; i++)
                  () {
                    final d = start.addDays(w * 7 + i);
                    final inMonth = d.month == month;
                    return pw.Container(
                      height: rows > 5 ? 74 : 88,
                      padding: const pw.EdgeInsets.all(3),
                      child: !inMonth
                          ? pw.SizedBox()
                          : pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Row(children: [
                                  pw.Text('${d.day}',
                                      style: pw.TextStyle(
                                          fontWeight: pw.FontWeight.bold,
                                          fontSize: 11)),
                                  pw.SizedBox(width: 4),
                                  if (s.settings.showHebrewDate)
                                    pw.Text(
                                        gematria(HebrewDate.fromCivil(d).day),
                                        style: const pw.TextStyle(
                                            fontSize: 8,
                                            color: PdfColors.grey700)),
                                ]),
                                for (final t in lines(d).take(rows > 5 ? 4 : 5))
                                  pw.Text(t,
                                      maxLines: 1,
                                      overflow: pw.TextOverflow.clip,
                                      style: const pw.TextStyle(fontSize: 7.5)),
                              ],
                            ),
                    );
                  }(),
              ]),
          ],
        ),
      ],
    ),
  ));
  await Printing.layoutPdf(
      name: 'Calio ${monthYearHe(year, month)}',
      onLayout: (_) async => doc.save());
}
