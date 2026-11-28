import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/services.dart';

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
          return ListView(children: [
            for (final e in events)
              ListTile(
                leading: const Icon(LucideIcons.calendar),
                title: Text(e.title),
                subtitle: const Text('אירוע'),
                trailing: TextButton.icon(
                  onPressed: () => services.repo.restoreEvent(e.id),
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
          ]);
        },
      ),
    );
  }
}
