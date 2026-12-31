import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

import 'backup.dart';

/// Android uses the system's local document provider. On iOS only the
/// encrypted handoff directory is visible to Files. No network provider is
/// invoked by Kutumba to fetch a file.
class BackupFiles {
  static const _channel = MethodChannel('kutumba/trial');
  bool get usesFiles => Platform.isIOS;

  Future<Directory> _folder() async =>
      Directory((await _channel.invokeMethod<String>('backupFolder'))!);

  Future<List<File>> choices() async {
    final folder = await _folder();
    final files = await folder
        .list(followLinks: false)
        .where((e) => e is File && e.path.toLowerCase().endsWith('.kutumba'))
        .cast<File>()
        .toList();
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  Future<Uint8List?> read([File? selected]) async {
    if (!usesFiles) return _channel.invokeMethod<Uint8List>('importBackup');
    if (selected == null) return null;
    if (selected.parent.path != (await _folder()).path ||
        await FileSystemEntity.type(selected.path, followLinks: false) !=
            FileSystemEntityType.file ||
        await selected.length() > maxBackupBytes) {
      throw const FormatException();
    }
    final handle = await selected.open();
    try {
      final size = await handle.length();
      if (size > maxBackupBytes) throw const FormatException();
      final bytes = await handle.read(size);
      if (bytes.length != size || await handle.length() != size) {
        throw const FormatException();
      }
      return bytes;
    } finally {
      await handle.close();
    }
  }

  Future<String?> write(Uint8List bytes) async {
    if (!usesFiles) {
      final ok = await _channel.invokeMethod<bool>('exportBackup', bytes);
      return ok == true ? 'Backup file saved' : null;
    }
    final folder = await _folder();
    final stamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .split('.')
        .first
        .replaceAll(':', '');
    final suffix = Random.secure().nextInt(0x7fffffff).toRadixString(16);
    final name = 'Kutumba-$stamp-$suffix.kutumba';
    final target = File.fromUri(folder.uri.resolve(name));
    final tmp = File('${target.path}.part');
    await tmp.create(exclusive: true);
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      if (await target.exists()) throw const FileSystemException();
      await tmp.rename(target.path);
    } finally {
      if (await tmp.exists()) await tmp.delete();
    }
    return name;
  }
}
