import 'dart:typed_data';

import '../../widgets/date_picker_scale.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import 'print_templates.dart';

/// הדפסה / PDF: נפתח מסך לבחירת תבנית, טווח, צבע וכיוון דף.
Future<void> printMonth(BuildContext context, int year, int month) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PrintPage(initial: CivilDate(year, month, 1)),
      ),
    );

PrintFonts? _fonts;
Future<PrintFonts> loadPrintFonts() async => _fonts ??= PrintFonts.fromBytes([
      for (final f in PrintFonts.files)
        await rootBundle.load('assets/fonts/pdf/$f'),
    ]);

class PrintPage extends StatefulWidget {
  final CivilDate initial;
  const PrintPage({super.key, required this.initial});

  @override
  State<PrintPage> createState() => _PrintPageState();
}

class _PrintPageState extends State<PrintPage> {
  late PrintTemplate _tpl;
  late CivilDate _start = widget.initial;
  final _counts = <PrintUnit, int>{
    PrintUnit.months: 1,
    PrintUnit.days: 1,
    PrintUnit.years: 1,
  };
  bool _color = true;
  final _landscape = <PrintTemplate, bool>{};
  bool _includeDone = false;
  bool _busy = false;
  bool _inited = false;

  static const _maxCount = {
    PrintUnit.months: 12,
    PrintUnit.days: 31,
    PrintUnit.years: 3,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_inited) return;
    _inited = true;
    final repo = CalioScope.of(context).repo;
    _tpl = PrintTemplate.values
            .where((t) => t.name == repo.setting('print_template'))
            .firstOrNull ??
        PrintTemplate.month;
    _color = repo.setting('print_color') != '0';
    // ביומי מתחילים מהיום שנבחר ביומן, לא מתחילת החודש
    final sel = CalioScope.of(context).calendar.selected;
    if (sel.year == _start.year && sel.month == _start.month) _start = sel;
  }

  PrintUnit get _unit => _tpl.unit;
  int get _count => _counts[_unit]!;
  bool get _isLandscape => _landscape[_tpl] ?? _tpl.defaultLandscape;

  PrintOptions get _options => PrintOptions(
        template: _tpl,
        start: _start,
        count: _count,
        color: _color,
        landscape: _isLandscape,
        includeDone: _includeDone,
      );

  IconData _icon(PrintTemplate t) => switch (t) {
        PrintTemplate.month => LucideIcons.calendarDays,
        PrintTemplate.list => LucideIcons.list,
        PrintTemplate.week => LucideIcons.columns3,
        PrintTemplate.year => LucideIcons.grid3x3,
        PrintTemplate.day => LucideIcons.clock,
        PrintTemplate.tasks => LucideIcons.listChecks,
      };

  String get _startLabel => switch (_unit) {
        PrintUnit.months => monthYearHe(_start.year, _start.month),
        PrintUnit.days => dayLongHe(_start),
        PrintUnit.years => '${_start.year}',
      };

  String _countLabel(int n) => switch (_unit) {
        PrintUnit.months => n == 1 ? 'חודש אחד' : '$n חודשים',
        PrintUnit.days => n == 1 ? 'יום אחד' : '$n ימים',
        PrintUnit.years => n == 1 ? 'שנה אחת' : '$n שנים',
      };

  void _shift(int dir) => setState(() {
        _start = switch (_unit) {
          PrintUnit.days => _start.addDays(dir),
          PrintUnit.years => CivilDate(_start.year + dir, 1, 1),
          PrintUnit.months => () {
              final d = DateTime.utc(_start.year, _start.month + dir, 1);
              return CivilDate(d.year, d.month, 1);
            }(),
        };
      });

  void _setCount(int n) =>
      setState(() => _counts[_unit] = n.clamp(1, _maxCount[_unit]!));

  Future<void> _pickDay() async {
    final d = await showDatePicker(
      builder: datePickerScale,
      context: context,
      initialDate: _start.toLocalDateTime(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _start = CivilDate.fromDateTime(d));
  }

  Future<Uint8List> _build() async {
    final s = CalioScope.of(context);
    s.repo.setSetting('print_template', _tpl.name);
    s.repo.setSetting('print_color', _color ? '1' : '0');
    return buildPrintPdf(s, _options, await loadPrintFonts());
  }

  String get _fileName => 'Calio ${_tpl.label} ${_options.title}'.replaceAll(
        RegExp(r'[/\\:]'),
        '-',
      );

  Future<void> _run(bool share) async {
    setState(() => _busy = true);
    try {
      final bytes = await _build();
      if (share) {
        await Printing.sharePdf(bytes: bytes, filename: '$_fileName.pdf');
      } else {
        await Printing.layoutPdf(name: _fileName, onLayout: (_) async => bytes);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('לא הצלחתי להכין את הקובץ: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _section(String t) => Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
          child: Text(
            t,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final heb = HebrewDate.fromCivil(_start);
    return Scaffold(
      appBar: AppBar(title: const Text('הדפסה / PDF')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _section('תבנית'),
          for (final t in PrintTemplate.values)
            Semantics(
              selected: t == _tpl,
              inMutuallyExclusiveGroup: true,
              child: ListTile(
                key: ValueKey('tpl-${t.name}'),
                minVerticalPadding: 10,
                leading: Icon(_icon(t)),
                title: Text(t.label),
                subtitle: Text(t.description),
                selected: t == _tpl,
                trailing: t == _tpl
                    ? Icon(LucideIcons.check, color: scheme.primary)
                    : const SizedBox(width: 24),
                onTap: () => setState(() => _tpl = t),
              ),
            ),
          _section('טווח'),
          ListTile(
            key: const ValueKey('print-start'),
            title: Text(_unit == PrintUnit.days ? 'מתאריך' : 'החל מ-'),
            subtitle: Text(
              _unit == PrintUnit.years
                  ? _startLabel
                  : '$_startLabel · ${heb.monthName}',
            ),
            onTap: _unit == PrintUnit.days ? _pickDay : null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'הקודם',
                  icon: const Icon(LucideIcons.chevronRight),
                  onPressed: () => _shift(-1),
                ),
                IconButton(
                  tooltip: 'הבא',
                  icon: const Icon(LucideIcons.chevronLeft),
                  onPressed: () => _shift(1),
                ),
              ],
            ),
          ),
          Semantics(
            label: 'כמה להדפיס',
            value: _countLabel(_count),
            increasedValue:
                _count < _maxCount[_unit]! ? _countLabel(_count + 1) : null,
            decreasedValue: _count > 1 ? _countLabel(_count - 1) : null,
            onIncrease:
                _count < _maxCount[_unit]! ? () => _setCount(_count + 1) : null,
            onDecrease: _count > 1 ? () => _setCount(_count - 1) : null,
            child: ExcludeSemantics(
              child: ListTile(
                key: const ValueKey('print-count'),
                title: const Text('כמה להדפיס'),
                subtitle: Text(_countLabel(_count)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'פחות',
                      icon: const Icon(LucideIcons.minus),
                      onPressed:
                          _count > 1 ? () => _setCount(_count - 1) : null,
                    ),
                    IconButton(
                      tooltip: 'יותר',
                      icon: const Icon(LucideIcons.plus),
                      onPressed: _count < _maxCount[_unit]!
                          ? () => _setCount(_count + 1)
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
          _section('מראה'),
          SwitchListTile(
            key: const ValueKey('print-color'),
            title: const Text('צבעוני'),
            subtitle: const Text('כבוי: שחור-לבן, חוסך דיו'),
            value: _color,
            onChanged: (v) => setState(() => _color = v),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('כיוון הדף', style: Theme.of(context).textTheme.bodyLarge),
                const SizedBox(height: 6),
                SegmentedButton<bool>(
                  key: const ValueKey('print-orientation'),
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, label: Text('לאורך')),
                    ButtonSegment(value: true, label: Text('לרוחב')),
                  ],
                  selected: {_isLandscape},
                  onSelectionChanged: (v) =>
                      setState(() => _landscape[_tpl] = v.first),
                ),
              ],
            ),
          ),
          if (_tpl == PrintTemplate.tasks || _tpl == PrintTemplate.day)
            SwitchListTile(
              key: const ValueKey('print-done'),
              title: const Text('לכלול משימות שהושלמו'),
              value: _includeDone,
              onChanged: (v) => setState(() => _includeDone = v),
            ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  key: const ValueKey('print-go'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: _busy ? null : () => _run(false),
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(LucideIcons.printer),
                  label: Text(_busy ? 'מכין…' : 'הדפסה או שמירה כ-PDF'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const ValueKey('print-share'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: _busy ? null : () => _run(true),
                  icon: const Icon(LucideIcons.share2),
                  label: const Text('שיתוף PDF'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
