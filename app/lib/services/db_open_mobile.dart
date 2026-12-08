import 'package:path/path.dart' as p;
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;

/// Phone (Android/iOS): encrypted SQLite (SQLCipher). Key secure storage se aati hai.
Future<Database> openAppDb(String name, String key, int version, OnDatabaseCreateFn onCreate,
    OnDatabaseVersionChangeFn onUpgrade) async {
  final path = p.join(await cipher.getDatabasesPath(), name);
  return cipher.openDatabase(path, password: key, version: version, onCreate: onCreate, onUpgrade: onUpgrade);
}
