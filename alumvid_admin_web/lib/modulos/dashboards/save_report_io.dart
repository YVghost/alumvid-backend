import 'dart:io';
import 'package:flutter/services.dart';

Future<String?> saveReport(Uint8List bytes, String name, String mime) async {
  if (Platform.isAndroid) {
    return const MethodChannel(
      'com.alumvid.mobile/reports',
    ).invokeMethod<String>('save', {
      'bytes': bytes,
      'name': name,
      'mime': mime,
    });
  }
  final home =
      Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
  if (home == null) throw StateError('No se encontro la carpeta de descargas');
  final dir = Directory('$home/Downloads');
  await dir.create(recursive: true);
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
