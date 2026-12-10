import 'package:flutter/material.dart';

import '../../widgets/error_snack.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/services.dart';
import '../../data/repositories.dart';
import '../../domain/models.dart';
import '../../integrations/google_calendar.dart';

/// שחזור: אירוע מקומי חוזר למקומו; אירוע מיומן האייפון / Google נוצר שם מחדש.
Future<void> restoreAny(BuildContext context, CalEvent e) async {
  final services = CalioScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  if (!e.id.startsWith(CalioRepository.remoteTrashPrefix)) {
    services.repo.restoreEvent(e.id);
    return;
  }
  final fresh = CalEvent(
    id: newId(),
    calendarId: e.calendarId,
    title: e.title,
    description: e.description,
    location: e.location,
    allDay: e.allDay,
    startUtc: e.startUtc,
    endUtc: e.endUtc,
    startDate: e.startDate,
    endDateExclusive: e.endDateExclusive,
    timezone: e.timezone,
    updatedAt: DateTime.now().toUtc(),
    reminders: e.reminders,
    meetingUrl: e.meetingUrl,
  );
  try {
    if (e.calendarId.startsWith('${GoogleCalendarService.provider}:')) {
      await services.google.saveToGoogle(fresh);
    } else {
      await services.device.saveToDevice(fresh);
    }
    services.repo.deleteEventHard(e.id);
    messenger.showSnackBar(SnackBar(content: Text('"${e.title}" שוחזר')));
  } catch (err) {
    showErrorSnack(messenger, services, 'השחזור נכשל', err);
  }
}

class TrashPage extends StatelessWidget {
  const TrashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('סל מחזור')),
      body: ListenableBuilder(
        listenable: services.repo,
        builder: (context, _) {
          final events = services.repo.trashedEvents();
          final tasks = services.repo.trashedTasks();
          if (events.isEmpty && tasks.isEmpty) {
            return const Center(child: Text('סל המחזור ריק'));
          }
          return ListView(
            children: [
              for (final e in events)
                ListTile(
                  leading: const Icon(LucideIcons.calendar),
                  title: Text(e.title),
                  subtitle: Text(
                    services.repo.calendar(e.calendarId)?.displayName ??
                        'אירוע',
                  ),
                  trailing: TextButton.icon(
                    onPressed: () => restoreAny(context, e),
                    icon: const Icon(LucideIcons.undo2),
                    label: const Text('שחזור'),
                  ),
                ),
              for (final t in tasks)
                ListTile(
                  leading: const Icon(LucideIcons.listChecks),
                  title: Text(t.title),
                  subtitle: const Text('משימה'),
                  trailing: TextButton.icon(
                    onPressed: () => services.repo.restoreTask(t.id),
                    icon: const Icon(LucideIcons.undo2),
                    label: const Text('שחזור'),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
