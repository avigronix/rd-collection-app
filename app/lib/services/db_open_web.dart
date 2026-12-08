import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Sirf Chrome me development test ke liye: bina encryption wala web SQLite (app kabhi web par ship nahi hota).
Future<Database> openAppDb(String name, String key, int version, OnDatabaseCreateFn onCreate,
    OnDatabaseVersionChangeFn onUpgrade) {
  return databaseFactoryFfiWeb.openDatabase(name,
      options: OpenDatabaseOptions(version: version, onCreate: onCreate, onUpgrade: onUpgrade));
}
