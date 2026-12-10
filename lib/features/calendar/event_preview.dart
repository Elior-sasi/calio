import 'dart:io';

import '../../widgets/date_picker_scale.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart' show dangerColor;
import '../../widgets/glass.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../app/settings.dart';
import '../../data/repositories.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../../domain/recurrence.dart';
import '../../domain/text_actions.dart';
import '../../integrations/links.dart';
import '../../integrations/privacy_lock.dart';
import '../../widgets/description_text.dart';
import '../../widgets/event_map.dart';
import '../../widgets/event_weather.dart';
import '../../integrations/share.dart';
import 'attachments_section.dart';
import 'checklist_section.dart';
import 'pinned_countdown.dart';
import 'day_items.dart';
import 'stickers.dart';
import 'illustrations.dart';
import 'event_actions.dart';
import 'event_editor.dart';
import 'multi_date_picker.dart';

/// פתיחת אירוע: תצוגה מקדימה (כמו בגוגל), ועריכה בכפתור.
/// אירוע פרטי נעול נפתח ישר למסך הנעילה.
Future<void> openEvent(BuildContext context, CalEvent e) {
  if (originalOfMasked(e) != null) return _editor(context, e);
  return showGlassSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => EventPreview(event: e, hostContext: context),
  );
}

Future<void> _editor(BuildContext context, CalEvent e, [String? action]) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EventEditorPage(existing: e, initialAction: action),
        fullscreenDialog: true,
      ),
    );

class EventPreview extends StatelessWidget {
  final CalEvent event;
  final BuildContext hostContext;
  const EventPreview({
    super.key,
    required this.event,
    required this.hostContext,
  });

  @override
  Widget build(BuildContext context) {
    final s = CalioScope.of(context);
    final e = event;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cal = s.repo.calendar(e.calendarId);
    // מדבקה: של האירוע, או אימוג׳י בתחילת/סוף השם (מאפליקציה אחרת), או של היומן
    final (titleSticker, plainTitle) = splitLeadingSticker(e.title);
    final sticker =
        e.sticker ?? titleSticker ?? s.repo.calendarSticker(e.calendarId);
    final writable = cal?.writable ?? true;
    final sd =
        e.allDay ? e.startDate! : CivilDate.fromDateTime(e.startUtc!.toLocal());
    final ed = e.allDay
        ? e.endDateExclusive!.addDays(-1)
        : CivilDate.fromDateTime(e.endUtc!.toLocal());
    final cats = categoriesOf(s, e);
    // כמו בסמסונג: שורה עם סמל, וקו דק מתחת לכל שורה
    final divider = BorderSide(color: scheme.outline.withValues(alpha: 0.2));
    Widget row(IconData icon, Widget child) => Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(border: Border(bottom: divider)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: scheme.onSurfaceVariant),
              const SizedBox(width: 14),
              Expanded(child: child),
            ],
          ),
        );
    void act(String a) {
      Navigator.pop(context);
      _editor(hostContext, e, a);
    }

    void edit() {
      Navigator.pop(context);
      _editor(hostContext, e);
    }

    // התחתית: רק חצי מהשוליים של פס הבית - בלי רווח ריק גדול מתחת לסרגל
    final homeBar = MediaQuery.viewPaddingOf(context).bottom;
    return SafeArea(
      bottom: false,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        minChildSize: 0.3,
        maxChildSize: 0.92,
        // שורת הפעולות קבועה בתחתית החלון ותמיד גלויה (גם בטקסט גדול, כשהפרטים
        // ארוכים מהמסך) - הפרטים נגללים מעליה
        builder: (context, scroll) => Column(
          children: [
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                children: [
                  // איור לפי שם האירוע (קישוטי)
                  // מדבקה במרכז ומדבקות קטנות ברקע: שנבחרה, או לפי הנושא שזוהה
                  if (s.settings.showIllustrations)
                    if (sticker ?? themeFor(e.title)?.emoji case final st?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: EventIllustration(
                          sticker: st,
                          color: tunedColor(
                            e.color ??
                                (isBirthdayCalendar(cal)
                                    ? birthdayColor
                                    : null) ??
                                cal?.color ??
                                0xFF419CF5,
                            s.settings.colorIntensity,
                          ),
                          height: 96,
                          radius: 16,
                        ),
                      ),
                  Container(
                    padding: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(border: Border(bottom: divider)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, tc) {
                              // יום הולדת: בשורה אחת "יום הולדת עברי 27 · שם";
                              // אם לא נכנס - שתי שורות בלי נקודה תלויה בסוף השורה
                              var title = isBirthdayCalendar(cal)
                                  ? birthdayPreviewTitle(e.title)
                                  : plainTitle;
                              if (isBirthdayCalendar(cal) &&
                                  title.contains(' · ')) {
                                final tp = TextPainter(
                                  text: TextSpan(
                                    text: title,
                                    style: theme.textTheme.headlineSmall,
                                  ),
                                  textDirection: TextDirection.rtl,
                                  textScaler: MediaQuery.textScalerOf(context),
                                  maxLines: 1,
                                )..layout();
                                if (tp.width > tc.maxWidth) {
                                  title = title.replaceFirst(' · ', '\n');
                                }
                                tp.dispose();
                              }
                              return Semantics(
                                header: true,
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      // בלי איור למעלה: המדבקה ליד השם
                                      if (sticker != null &&
                                          !s.settings.showIllustrations)
                                        WidgetSpan(
                                          alignment:
                                              PlaceholderAlignment.middle,
                                          child: Padding(
                                            padding: const EdgeInsetsDirectional
                                                .only(
                                              end: 8,
                                            ),
                                            child: StickerImage(
                                              sticker,
                                              size: 36,
                                            ),
                                          ),
                                        ),
                                      // יום הולדת מהאייפון: "נהוראי גניש 27 · עברי" במקום
                                      // "יום הולדת 27 של נהוראי גניש בלוח השנה העברי"
                                      TextSpan(text: title),
                                    ],
                                  ),
                                  style: theme.textTheme.headlineSmall,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  row(
                    LucideIcons.clock,
                    Text(
                      [
                        // שתי שורות (כמו בסמסונג): תאריך ותאריך עברי, ומתחת השעה
                        dayDetailHe(
                          sd,
                          today: s.calendar.today,
                          hebrew: s.settings.showHebrewDate
                              ? HebrewDate.fromCivil(sd).format(withYear: false)
                              : null,
                        ),
                        if (ed != sd)
                          'עד ${dayDetailHe(ed, today: s.calendar.today)}',
                        [
                          e.allDay
                              ? 'כל היום'
                              : '${hhmm(e.startUtc!.toLocal())}-${hhmm(e.endUtc!.toLocal())}',
                          // ספירה לאחור (כמו בסמסונג): "עוד 12 ימים" / "מחר" / "היום"
                          if (sd.fixed >= s.calendar.today.fixed &&
                              sd.fixed - s.calendar.today.fixed <= 365)
                            countdownText(sd, s.calendar.today),
                        ].join(' · '),
                        // בחו״ל: גם השעה בשעון הבית (כמו "אזור זמן" בסמסונג)
                        if (!e.allDay)
                          if (homeTimeLine(s.settings, e) case final h?) h,
                        if (e.isRecurring)
                          Recurrence.decode(e.rrule)!
                              .describe(e.occurrenceDate),
                      ].join('\n'),
                    ),
                  ),
                  if (cal != null)
                    row(
                      LucideIcons.calendar,
                      // צבע האירוע ליד שם היומן (השם כתוב - לא צבע בלבד)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 14,
                            height: 14,
                            margin: const EdgeInsetsDirectional.only(
                              top: 6,
                              end: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Color(
                                e.color ??
                                    (isBirthdayCalendar(cal)
                                        ? birthdayColor
                                        : null) ??
                                    cal.color,
                              ),
                              shape: BoxShape.circle,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              [
                                calendarName(cal),
                                if (!writable) 'לקריאה בלבד',
                              ].join('\n'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (e.tentative || cats.isNotEmpty)
                    row(
                      LucideIcons.tag,
                      Text(
                        [
                          if (e.tentative) 'לא ודאי',
                          ...cats.map((c) => c.name),
                        ].join(' · '),
                      ),
                    ),
                  if (e.location != null && e.location!.trim().isNotEmpty)
                    row(
                      LucideIcons.mapPin,
                      InkWell(
                        onTap: () =>
                            showNavigationChooser(context, e.location!),
                        onLongPress: () => copyToClipboard(
                          context,
                          e.location!,
                          'המיקום הועתק',
                        ),
                        child: Text(
                          placeDisplay(s.settings, e.location!),
                          semanticsLabel: 'מיקום: ${e.location!}. ניווט',
                          style: TextStyle(
                            color: scheme.primary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  if (e.location != null && e.location!.trim().isNotEmpty)
                    EventMap(place: e.location!),
                  if (e.location != null &&
                      e.location!.trim().isNotEmpty &&
                      EventWeather.applies(sd, s.calendar.today))
                    EventWeather(
                      repo: s.repo,
                      place: e.location!,
                      day: sd,
                      today: s.calendar.today,
                    ),
                  if (e.joinUrl != null)
                    row(
                      LucideIcons.video,
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FilledButton.tonal(
                          onPressed: () => Links.open(e.joinUrl!),
                          child: Text(
                            'הצטרפות ב-${meetingServiceName(e.joinUrl!)}',
                          ),
                        ),
                      ),
                    ),
                  if (e.attendees.isNotEmpty)
                    row(
                      LucideIcons.users,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final a in e.attendees)
                            Semantics(
                              onLongPressHint: 'העתקת האימייל',
                              child: InkWell(
                                onLongPress: () => copyToClipboard(
                                  context,
                                  a.email,
                                  'האימייל הועתק',
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    '${a.display} · ${a.statusLabel}',
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (e.reminders.isNotEmpty)
                    row(
                      LucideIcons.bell,
                      Text(
                        (e.reminders.toList()..sort())
                            .map(
                              (m) => reminderLabel(
                                m,
                                e.allDay,
                                start: e.allDay ? null : e.startUtc!.toLocal(),
                              ),
                            )
                            .join('\n'),
                      ),
                    ),
                  if (s.repo.linkedContact(CalioRepository.metaKey(e))
                      case final lc?)
                    row(
                      LucideIcons.user,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(lc.name),
                          if (lc.phone != null)
                            ActionButtons(
                              actions: [
                                TextAction(TextActionKind.phone, lc.phone!),
                              ],
                            ),
                        ],
                      ),
                    ),
                  // תמונות וקבצים מצורפים (כמו בסמסונג): ממוזערות, לחיצה מגדילה
                  if (s.repo.attachments(CalioRepository.metaKey(e))
                      case final atts when atts.isNotEmpty)
                    row(
                      LucideIcons.paperclip,
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final a in atts)
                            Semantics(
                              button: true,
                              label: a.isImage
                                  ? 'תמונה ${a.name}'
                                  : 'קובץ ${a.name}',
                              excludeSemantics: true,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => openAttachment(context, a),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: a.isImage
                                      ? Image.file(
                                          File(a.path),
                                          width: 72,
                                          height: 72,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              const SizedBox(
                                            width: 72,
                                            height: 72,
                                            child: Icon(LucideIcons.image),
                                          ),
                                        )
                                      : Container(
                                          width: 72,
                                          height: 72,
                                          color: scheme.surfaceContainerHighest,
                                          padding: const EdgeInsets.all(4),
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              const Icon(LucideIcons.fileText),
                                              Text(
                                                a.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (e.description != null && e.description!.trim().isNotEmpty)
                    row(
                      Icons.notes,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DescriptionText(e.description!),
                          ActionButtons(
                            actions: TextActions.find(
                              DescriptionText.forActions(e.description!),
                            ),
                          ),
                        ],
                      ),
                    ),
                  // דחייה מהירה: עוד שעה / מחר / שבוע הבא (אירוע לא חוזר)
                  if (writable && e.seriesId == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              'דחייה',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final (label, by, key) in [
                                if (!e.allDay)
                                  (
                                    'עוד שעה',
                                    const Duration(hours: 1),
                                    'postpone-hour',
                                  ),
                                (
                                  'מחר',
                                  const Duration(days: 1),
                                  'postpone-day',
                                ),
                                (
                                  'שבוע הבא',
                                  const Duration(days: 7),
                                  'postpone-week',
                                ),
                              ])
                                ActionChip(
                                  key: ValueKey(key),
                                  avatar: const Icon(
                                    LucideIcons.clock,
                                    size: 18,
                                  ),
                                  label: Text(label),
                                  onPressed: () async {
                                    final nav = Navigator.of(context);
                                    final messenger = ScaffoldMessenger.maybeOf(
                                      context,
                                    );
                                    await s.shiftEvent(e, by);
                                    nav.maybePop();
                                    messenger?.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '"${e.title}" נדחה: $label',
                                        ),
                                      ),
                                    );
                                  },
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  // רשימת תיוג ("מה להביא")
                  if (!e.isPrivate)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: ChecklistSection(repo: s.repo, event: e),
                    ),
                  // נוצר / שונה לאחרונה (כמו בסמסונג), רק לאירוע של Calio
                  if (s.repo.calendar(e.calendarId)?.provider == 'local')
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        [
                          if (s.repo.createdAt('event', e.seriesId ?? e.id)
                              case final c?)
                            'נוצר: ${dayLongHe(CivilDate.fromDateTime(c.toLocal()))} ${hhmm(c.toLocal())}',
                          'שונה לאחרונה: ${dayLongHe(CivilDate.fromDateTime(e.updatedAt.toLocal()))} ${hhmm(e.updatedAt.toLocal())}',
                        ].join('\n'),
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  // ספירה לאחור באפור (כמו בסמסונג: "5 ימים נותרו")
                  if (sd.isAfter(s.calendar.today))
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        sd.fixed - s.calendar.today.fixed == 1
                            ? 'מחר'
                            : 'עוד ${sd.fixed - s.calendar.today.fixed} ימים',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: scheme.outline.withValues(alpha: 0.2)),
                ),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                8,
                20,
                homeBar > 22 ? homeBar - 14 : 8,
              ),
              // כל השמות באותו גודל: אם הרחב שבהם לא נכנס ברוחב הכפתור, כולם
              // מוקטנים באותו יחס (לא כל אחד בגודל אחר)
              child: LayoutBuilder(
                builder: (context, c) {
                  final mq = MediaQuery.of(context);
                  final labels = [
                    'שכפול',
                    writable ? 'עריכה' : 'פרטים',
                    'שיתוף',
                    if (writable) 'מחיקה',
                    'עוד',
                  ];
                  // עד 70% מרוחב הכפתור - רווח ברור ושווה בין השמות גם בטקסט מוגדל
                  final itemW = c.maxWidth / labels.length * 0.7;
                  var widest = 0.0;
                  for (final l in labels) {
                    final tp = TextPainter(
                      text: TextSpan(
                        text: l,
                        style: DefaultTextStyle.of(context).style.merge(
                              const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                      ),
                      textDirection: TextDirection.rtl,
                      textScaler: mq.textScaler,
                    )..layout();
                    if (tp.width > widest) widest = tp.width;
                    tp.dispose();
                  }
                  final f = widest <= itemW ? 1.0 : itemW / widest;
                  return MediaQuery(
                    data: mq.copyWith(
                      textScaler: f >= 1
                          ? mq.textScaler
                          : TextScaler.linear(mq.textScaler.scale(1) * f),
                    ),
                    // סרגל פעולות (כמו בסמסונג): שכפול, עריכה, שיתוף, מחיקה, עוד
                    child: Row(
                      children: [
                        _ActionItem(
                          icon: LucideIcons.copy,
                          label: 'שכפול',
                          onTap: () => act('dup'),
                        ),
                        _ActionItem(
                          key: const ValueKey('preview-edit'),
                          icon: writable ? LucideIcons.pencil : Icons.copy,
                          label: writable ? 'עריכה' : 'פרטים',
                          onTap: edit,
                        ),
                        _ActionItem(
                          icon: LucideIcons.share2,
                          label: 'שיתוף',
                          // וואטסאפ לאיש קשר, קובץ הזמנה או טקסט
                          onTap: () => sendInvite(context, e),
                        ),
                        if (writable)
                          _ActionItem(
                            icon: LucideIcons.trash2,
                            label: 'מחיקה',
                            danger: true,
                            onTap: () => act('delete'),
                          ),
                        _ActionItem(
                          icon: LucideIcons.ellipsisVertical,
                          label: 'עוד',
                          onTap: () {
                            Navigator.pop(context);
                            showEventQuickActions(hostContext, e);
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// פעולה מסוכנת (מחיקה) - באדום, כמו בסמסונג
  final bool danger;
  const _ActionItem({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // הסמל גדל עם הטקסט (לא סמל קטן מעל שם גדול)
                  Icon(
                    icon,
                    size: MediaQuery.textScalerOf(context)
                        .scale(22)
                        .clamp(22.0, 32.0),
                    color: danger ? dangerColor(context) : null,
                  ),
                  const SizedBox(height: 4),
                  // רווח בין השמות - לא נצמדים זה לזה ("שכפולעריכה")
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        // אדום בלבד, באותו משקל כמו השאר - שורה אחידה;
                        // קטן ודק מהטקסט הרגיל - שמות קצרים עם רווח ביניהם
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: danger ? dangerColor(context) : null,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

/// לחיצה ארוכה על אירוע ברשימה (כמו בסמסונג): העתקה או העברה ליום אחר.
Future<void> showEventQuickActions(BuildContext context, CalEvent e) async {
  final s = CalioScope.of(context);
  final cal = s.repo.calendar(e.calendarId);
  final canMove = EventActions.canMoveDays(e, cal);
  final choice = await showGlassSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        // רשימה ארוכה (או טקסט מוגדל) - נגללת במקום להיחתך
        child: ListTileTheme.merge(
          // שורות צפופות יותר - הכל נכנס בלי גלילה בטקסט רגיל ומוגדל
          visualDensity: const VisualDensity(vertical: -2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  isBirthdayCalendar(cal)
                      ? birthdayPreviewTitle(e.title)
                      : e.title,
                  style: Theme.of(c).textTheme.titleMedium,
                  maxLines: 2,
                ),
              ),
              ListTile(
                leading: const Icon(LucideIcons.clipboardCopy),
                title: const Text('העתקת טקסט'),
                onTap: () => Navigator.pop(c, 'text'),
              ),
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('העתקה ליום אחר'),
                onTap: () => Navigator.pop(c, 'copy'),
              ),
              if (canMove)
                ListTile(
                  leading: const Icon(LucideIcons.arrowLeftRight),
                  title: const Text('העברה ליום אחר'),
                  onTap: () => Navigator.pop(c, 'move'),
                ),
              ListTile(
                leading: const Icon(LucideIcons.calendarPlus),
                title: const Text('העתקה למחר'),
                onTap: () => Navigator.pop(c, 'tomorrow'),
              ),
              ListTile(
                key: const ValueKey('quick-pin'),
                leading: const Icon(Icons.push_pin_outlined),
                title: Text(
                  isPinned(CalioScope.of(c).repo, e)
                      ? 'ביטול ההצמדה'
                      : 'הצמדה לראש הלוח (ספירה לאחור)',
                ),
                onTap: () => Navigator.pop(c, 'pin'),
              ),
              ListTile(
                key: const ValueKey('copy-multi'),
                leading: const Icon(LucideIcons.calendarRange),
                title: const Text('העתקה לכמה ימים'),
                onTap: () => Navigator.pop(c, 'multi'),
              ),
              // מחיקה - באדום ומופרדת; נמחק מיד עם "ביטול" בהודעה
              if (cal?.writable ?? true) ...[
                const Divider(height: 8),
                ListTile(
                  key: const ValueKey('quick-delete'),
                  leading: Icon(LucideIcons.trash2, color: dangerColor(c)),
                  title: Text(
                    'מחיקה',
                    style: TextStyle(
                      color: dangerColor(c),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () => Navigator.pop(c, 'delete'),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'delete') {
    await _editor(context, e, 'delete');
    return;
  }
  if (choice == 'pin') {
    final repo = CalioScope.of(context).repo;
    if (e.countdown) {
      // ספירה לאחור מהעורך - מבטלים שם
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('הספירה לאחור הופעלה בעריכת האירוע - מבטלים שם'),
        ),
      );
      return;
    }
    final v = !isPinned(repo, e);
    setPinned(repo, e, v);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(v ? '"${e.title}" הוצמד לראש הלוח' : 'ההצמדה בוטלה'),
      ),
    );
    return;
  }
  if (choice == 'text') {
    copyToClipboard(context, ShareService.buildShareText(e), 'הטקסט הועתק');
    return;
  }
  final from =
      e.allDay ? e.startDate! : CivilDate.fromDateTime(e.startUtc!.toLocal());
  if (choice == 'multi') {
    final dates = await pickMultipleDates(context, from);
    if (dates == null || dates.isEmpty || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    var ok = 0;
    for (final d in dates.toList()..sort((a, b) => a.fixed - b.fixed)) {
      if (!context.mounted) break;
      if (await EventActions.copyShifted(
        context,
        e,
        Duration(days: d.fixed - from.fixed),
        quiet: true,
      )) {
        ok++;
      }
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '"${e.title}" הועתק ל-$ok ימים'
          '${ok < dates.length ? ' (${dates.length - ok} נכשלו)' : ''}',
        ),
      ),
    );
    return;
  }
  CivilDate? to;
  if (choice == 'tomorrow') {
    to = from.addDays(1);
  } else {
    final d = await showDatePicker(
      builder: datePickerScale,
      context: context,
      initialDate: from.addDays(1).toLocalDateTime(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2200),
      helpText: choice == 'move' ? 'העברה לתאריך' : 'העתקה לתאריך',
    );
    if (d == null) return;
    to = CivilDate.fromDateTime(d);
  }
  if (!context.mounted) return;
  final days = Duration(days: to.fixed - from.fixed);
  if (choice == 'move') {
    await EventActions.shift(context, e, start: days, end: days);
  } else {
    await EventActions.copyShifted(context, e, days);
  }
}

/// כפתורי פעולה: התקשרות / וואטסאפ / מייל / קישור.
class ActionButtons extends StatelessWidget {
  final List<TextAction> actions;
  const ActionButtons({super.key, required this.actions});

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    final buttons = <Widget>[];
    for (final a in actions.take(6)) {
      switch (a.kind) {
        case TextActionKind.phone:
          buttons.add(
            FilledButton.tonalIcon(
              onPressed: () => Links.open(a.uri.toString()),
              icon: const Icon(LucideIcons.phone, size: 18),
              label: Text('התקשרות ${a.value}'),
            ),
          );
          if (a.whatsappNumber != null && !a.value.startsWith('*')) {
            buttons.add(
              FilledButton.tonalIcon(
                onPressed: () =>
                    Links.open('https://wa.me/${a.whatsappNumber}'),
                icon: const Icon(LucideIcons.messageCircle, size: 18),
                label: const Text('וואטסאפ'),
              ),
            );
          }
        case TextActionKind.email:
          buttons.add(
            FilledButton.tonalIcon(
              onPressed: () => Links.open(a.uri.toString()),
              icon: const Icon(LucideIcons.mail, size: 18),
              label: Text('מייל ל-${a.value}'),
            ),
          );
        case TextActionKind.link:
          buttons.add(
            FilledButton.tonalIcon(
              onPressed: () => Links.open(a.uri.toString()),
              icon: const Icon(LucideIcons.externalLink, size: 18),
              label: Text(
                'פתיחת ${a.value.length > 28 ? '${a.value.substring(0, 28)}…' : a.value}',
              ),
            ),
          );
      }
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(spacing: 8, runSpacing: 8, children: buttons),
    );
  }
}

/// העתקה ללוח, עם הודעה קצרה (גם ל-VoiceOver).
void copyToClipboard(BuildContext context, String text, String done) {
  Clipboard.setData(ClipboardData(text: text));
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
}

/// "בשעון ישראל: 10:00-11:00" כשאזור הזמן של המכשיר שונה מזה של הבית.
String? homeTimeLine(AppSettings settings, CalEvent e) {
  try {
    final loc = tz.getLocation(settings.homeTimezone);
    final hs = tz.TZDateTime.from(e.startUtc!, loc);
    final he = tz.TZDateTime.from(e.endUtc!, loc);
    if (hs.timeZoneOffset == e.startUtc!.toLocal().timeZoneOffset) return null;
    String f(DateTime d) =>
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final name = settings.homeTimezone == 'Asia/Jerusalem'
        ? 'ישראל'
        : settings.homeTimezone;
    return 'בשעון $name: ${f(hs)}-${f(he)}';
  } catch (_) {
    return null;
  }
}
