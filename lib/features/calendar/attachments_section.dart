import 'dart:io';

import 'package:file_selector/file_selector.dart' as fs;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/services.dart';
import '../../data/repositories.dart';
import '../../domain/models.dart';

/// קבצים מצורפים לאירוע: תמונות, PDF, מסמכים. נשמרים במכשיר בלבד.
class AttachmentsSection extends StatelessWidget {
  final CalEvent event;
  const AttachmentsSection({super.key, required this.event});

  String get _key => CalioRepository.metaKey(event);

  Future<void> _add(BuildContext context, String kind) async {
    final repo = CalioScope.of(context).repo;
    String? src, name;
    if (kind == 'file') {
      final f = await fs.openFile();
      src = f?.path;
      name = f?.name;
    } else {
      final x = await ImagePicker().pickImage(
        source: kind == 'camera' ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 85,
      );
      src = x?.path;
      name = x?.name;
    }
    if (src == null || name == null) return;
    final dir = Directory(
      '${(await getApplicationDocumentsDirectory()).path}/attachments',
    );
    await dir.create(recursive: true);
    final id = newId();
    final dest = '${dir.path}/${id}_$name';
    await File(src).copy(dest);
    repo.addAttachment(_key, EventAttachment(id, name, dest));
  }

  void _open(BuildContext context, EventAttachment a) =>
      openAttachment(context, a);

  @override
  Widget build(BuildContext context) {
    final repo = CalioScope.of(context).repo;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final list = repo.attachments(_key);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'קבצים מצורפים',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            for (final a in list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: a.isImage
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.file(
                          File(a.path),
                          width: 44,
                          height: 44,
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                          errorBuilder: (_, __, ___) =>
                              const Icon(LucideIcons.image),
                        ),
                      )
                    : const Icon(LucideIcons.fileText),
                title: Text(a.name, maxLines: 2),
                onTap: () => _open(context, a),
                trailing: IconButton(
                  tooltip: 'הסרת ${a.name}',
                  icon: const Icon(LucideIcons.x),
                  onPressed: () => repo.removeAttachment(a.id),
                ),
              ),
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(LucideIcons.camera, size: 18),
                  label: const Text('צילום'),
                  onPressed: () => _add(context, 'camera'),
                ),
                ActionChip(
                  avatar: const Icon(LucideIcons.image, size: 18),
                  label: const Text('תמונה'),
                  onPressed: () => _add(context, 'gallery'),
                ),
                ActionChip(
                  avatar: const Icon(LucideIcons.paperclip, size: 18),
                  label: const Text('קובץ'),
                  onPressed: () => _add(context, 'file'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// פתיחת קובץ מצורף: תמונה במסך מלא עם הגדלה, קובץ אחר דרך השיתוף.
void openAttachment(BuildContext context, EventAttachment a) {
  if (a.isImage) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(a.name),
            actions: [
              IconButton(
                tooltip: 'שיתוף',
                icon: const Icon(LucideIcons.share2),
                onPressed: () => SharePlus.instance.share(
                  ShareParams(files: [XFile(a.path)]),
                ),
              ),
            ],
          ),
          body: InteractiveViewer(
            child: Center(
              child: Image.file(File(a.path), semanticLabel: a.name),
            ),
          ),
        ),
      ),
    );
  } else {
    SharePlus.instance.share(ShareParams(files: [XFile(a.path)]));
  }
}
