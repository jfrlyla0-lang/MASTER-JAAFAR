import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class LocalDatabase {
  LocalDatabase._();

  static final LocalDatabase instance = LocalDatabase._();

  static const _databaseName = 'master_jaafar.db';
  static const _databaseVersion = 1;

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;

    final databasesPath = await getDatabasesPath();
    final dbPath = p.join(databasesPath, _databaseName);

    _database = await openDatabase(
      dbPath,
      version: _databaseVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE teams (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            country TEXT,
            updated_at TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE matches (
            id TEXT PRIMARY KEY,
            competition_id TEXT,
            home_team_id TEXT NOT NULL,
            away_team_id TEXT NOT NULL,
            kickoff_utc TEXT NOT NULL,
            status TEXT NOT NULL,
            home_score INTEGER,
            away_score INTEGER,
            source TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE forecasts (
            id TEXT PRIMARY KEY,
            match_id TEXT NOT NULL,
            market TEXT NOT NULL,
            selection TEXT NOT NULL,
            probability REAL NOT NULL,
            created_at TEXT NOT NULL,
            model_version TEXT NOT NULL,
            input_snapshot TEXT NOT NULL,
            settled INTEGER NOT NULL DEFAULT 0,
            outcome INTEGER,
            FOREIGN KEY(match_id) REFERENCES matches(id)
          )
        ''');

        await db.execute(
          'CREATE INDEX idx_matches_kickoff ON matches(kickoff_utc)',
        );

        await db.execute(
          'CREATE INDEX idx_forecasts_match ON forecasts(match_id)',
        );
      },
    );

    return _database!;
  }
}
