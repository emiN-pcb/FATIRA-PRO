import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';

Future<Database?> openPlatformDatabase() async {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  final dir = await getApplicationDocumentsDirectory();
  final dbDir = Directory(p.join(dir.path, 'FATIRA'));
  if (!await dbDir.exists()) {
    await dbDir.create(recursive: true);
  }
  final dbPath = p.join(dbDir.path, 'fatira.db');

  return openDatabase(
    dbPath,
    version: 1,
    onCreate: (db, version) async {
      await db.execute('''
        CREATE TABLE sirketler (
          id TEXT PRIMARY KEY,
          firma_kodu TEXT NOT NULL,
          ad TEXT NOT NULL,
          renk_index INTEGER NOT NULL DEFAULT 0,
          updated_at TEXT NOT NULL,
          deleted INTEGER NOT NULL DEFAULT 0
        )
      ''');
      await db.execute('''
        CREATE TABLE plakalar (
          id TEXT PRIMARY KEY,
          firma_kodu TEXT NOT NULL,
          plaka TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted INTEGER NOT NULL DEFAULT 0
        )
      ''');
      await db.execute('''
        CREATE TABLE islemler (
          id TEXT PRIMARY KEY,
          firma_kodu TEXT NOT NULL,
          tur TEXT NOT NULL,
          kategori TEXT NOT NULL DEFAULT '',
          sirket_id TEXT,
          plaka_id TEXT,
          tarih TEXT NOT NULL,
          tutar REAL NOT NULL,
          aciklama TEXT NOT NULL DEFAULT '',
          updated_at TEXT NOT NULL,
          deleted INTEGER NOT NULL DEFAULT 0
        )
      ''');
      await db.execute('''
        CREATE TABLE hatirlaticilar (
          id TEXT PRIMARY KEY,
          firma_kodu TEXT NOT NULL,
          plaka_id TEXT,
          baslik TEXT NOT NULL,
          tur TEXT NOT NULL,
          bitis_tarihi TEXT NOT NULL,
          notlar TEXT NOT NULL DEFAULT '',
          updated_at TEXT NOT NULL,
          deleted INTEGER NOT NULL DEFAULT 0
        )
      ''');
      await db.execute('CREATE INDEX idx_islemler_fk_tarih ON islemler(firma_kodu, tarih)');
    },
  );
}
