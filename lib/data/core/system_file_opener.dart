import 'dart:io';

import 'package:injectable/injectable.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/failures.dart';
import '../../domain/repositories/attachment_repository.dart';

/// Opens files with the device's default app: `open_filex` on Android and
/// iOS (which need a content URI or a document interaction), the shell's
/// file association on desktop.
@LazySingleton(as: FileOpener)
class SystemFileOpener implements FileOpener {
  @override
  Future<void> open(String path) async {
    if (!await File(path).exists()) {
      throw const NotFoundFailure('attached file');
    }
    final bool opened;
    if (Platform.isAndroid || Platform.isIOS) {
      final result = await OpenFilex.open(path);
      opened = result.type == ResultType.done;
    } else {
      opened = await launchUrl(Uri.file(path));
    }
    if (!opened) {
      throw const ValidationFailure(
        'No app on this device can open that file.',
      );
    }
  }
}
