import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class TextFile {
  const TextFile({required this.name, required this.contents});

  final String name;
  final String contents;
}

/// Platform file dialogs and bounded UTF-8 transfers, isolated from widgets.
class TextFileService {
  const TextFileService();

  Future<TextFile?> pick({
    required String title,
    required List<String> extensions,
    required int maxBytes,
    required String tooLargeMessage,
  }) async {
    final file = await FilePicker.pickFile(
      dialogTitle: title,
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (file == null) return null;
    final length = await file.length();
    if (length != null && length > maxBytes) {
      throw FormatException(tooLargeMessage);
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > maxBytes) throw FormatException(tooLargeMessage);
    return TextFile(name: file.name, contents: utf8.decode(bytes));
  }

  Future<bool> save({
    required String title,
    required String name,
    required String contents,
    required String mimeType,
    int? maxBytes,
    String tooLargeMessage = 'файл слишком велик.',
  }) async {
    final bytes = Uint8List.fromList(utf8.encode(contents));
    if (maxBytes != null && bytes.length > maxBytes) {
      throw FormatException(tooLargeMessage);
    }
    return await FilePicker.saveFile(
          dialogTitle: title,
          fileName: name,
          bytes: bytes,
          mimeType: mimeType,
        ) !=
        null;
  }
}
