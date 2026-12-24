import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

/// Reads rows from a SQLite file through the system's own SQLite
/// (winsqlite3.dll on Windows, libsqlite3 on Linux), opened read-only and
/// immutable so the launcher that owns it is never disturbed. Never throws:
/// null when SQLite or the file can't be used.
List<List<String>>? readSqlite(String path, String sql, {String? library}) {
  try {
    final lib = DynamicLibrary.open(
      library ??
          (Platform.isWindows
              ? 'winsqlite3.dll'
              : Platform.isMacOS
              ? 'libsqlite3.dylib'
              : 'libsqlite3.so.0'),
    );
    return _Sqlite(lib).query(path, sql);
  } on Object {
    return null;
  }
}

typedef _MallocN = Pointer<Void> Function(Int32);
typedef _MallocD = Pointer<Void> Function(int);
typedef _FreeN = Void Function(Pointer<Void>);
typedef _FreeD = void Function(Pointer<Void>);
typedef _OpenN = Int32 Function(
  Pointer<Uint8>,
  Pointer<Pointer<Void>>,
  Int32,
  Pointer<Void>,
);
typedef _OpenD = int Function(
  Pointer<Uint8>,
  Pointer<Pointer<Void>>,
  int,
  Pointer<Void>,
);
typedef _PrepN = Int32 Function(
  Pointer<Void>,
  Pointer<Uint8>,
  Int32,
  Pointer<Pointer<Void>>,
  Pointer<Pointer<Void>>,
);
typedef _PrepD = int Function(
  Pointer<Void>,
  Pointer<Uint8>,
  int,
  Pointer<Pointer<Void>>,
  Pointer<Pointer<Void>>,
);
typedef _OneN = Int32 Function(Pointer<Void>);
typedef _OneD = int Function(Pointer<Void>);
typedef _ColN = Int32 Function(Pointer<Void>, Int32);
typedef _ColD = int Function(Pointer<Void>, int);
typedef _TextN = Pointer<Uint8> Function(Pointer<Void>, Int32);
typedef _TextD = Pointer<Uint8> Function(Pointer<Void>, int);

class _Sqlite {
  _Sqlite(DynamicLibrary l)
    : _malloc = l.lookupFunction<_MallocN, _MallocD>('sqlite3_malloc'),
      _free = l.lookupFunction<_FreeN, _FreeD>('sqlite3_free'),
      _open = l.lookupFunction<_OpenN, _OpenD>('sqlite3_open_v2'),
      _prepare = l.lookupFunction<_PrepN, _PrepD>('sqlite3_prepare_v2'),
      _step = l.lookupFunction<_OneN, _OneD>('sqlite3_step'),
      _count = l.lookupFunction<_OneN, _OneD>('sqlite3_column_count'),
      _text = l.lookupFunction<_TextN, _TextD>('sqlite3_column_text'),
      _bytes = l.lookupFunction<_ColN, _ColD>('sqlite3_column_bytes'),
      _finalize = l.lookupFunction<_OneN, _OneD>('sqlite3_finalize'),
      _close = l.lookupFunction<_OneN, _OneD>('sqlite3_close_v2');

  final _MallocD _malloc;
  final _FreeD _free;
  final _OpenD _open;
  final _PrepD _prepare;
  final _OneD _step;
  final _OneD _count;
  final _TextD _text;
  final _ColD _bytes;
  final _OneD _finalize;
  final _OneD _close;

  static const _readOnly = 0x01;
  static const _uri = 0x40;
  static const _row = 100;

  Pointer<Uint8> _str(String s) {
    final b = utf8.encode(s);
    final p = _malloc(b.length + 1).cast<Uint8>();
    p.asTypedList(b.length + 1)
      ..setAll(0, b)
      ..[b.length] = 0;
    return p;
  }

  List<List<String>>? query(String path, String sql) {
    final uri = Uri.file(
      path,
      windows: Platform.isWindows,
    ).replace(queryParameters: {'mode': 'ro', 'immutable': '1'}).toString();
    final name = _str(uri);
    final dbOut = _malloc(sizeOf<Pointer<Void>>()).cast<Pointer<Void>>();
    final stOut = _malloc(sizeOf<Pointer<Void>>()).cast<Pointer<Void>>();
    final q = _str(sql);
    Pointer<Void> db = nullptr;
    try {
      if (_open(name, dbOut, _readOnly | _uri, nullptr) != 0) {
        db = dbOut.value;
        return null;
      }
      db = dbOut.value;
      if (_prepare(db, q, -1, stOut, nullptr) != 0) return null;
      final st = stOut.value;
      try {
        final rows = <List<String>>[];
        final n = _count(st);
        while (_step(st) == _row) {
          rows.add([
            for (var c = 0; c < n; c++)
              () {
                final t = _text(st, c);
                if (t == nullptr) return '';
                final len = _bytes(st, c);
                return utf8.decode(t.asTypedList(len), allowMalformed: true);
              }(),
          ]);
        }
        return rows;
      } finally {
        _finalize(st);
      }
    } finally {
      if (db != nullptr) _close(db);
      _free(name.cast());
      _free(q.cast());
      _free(dbOut.cast());
      _free(stOut.cast());
    }
  }
}
