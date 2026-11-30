import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'database.g.dart';

/// Local (on-device) database. Mirrors the server tables the device needs.
/// `dirty` = changed locally and not yet accepted by the server (see design §8).

@DataClassName('ChildRow')
class Children extends Table {
  TextColumn get id => text()();
  TextColumn get nickname => text().withLength(min: 1, max: 30)();
  TextColumn get ageRange => text()();
  TextColumn get avatarId => text()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('PreferencesRow')
class ChildPreferences extends Table {
  TextColumn get childId => text().references(Children, #id, onDelete: KeyAction.cascade)();
  TextColumn get instructions => text()();
  TextColumn get soundEffects => text()();
  TextColumn get animations => text()();
  TextColumn get difficulty => text()();
  IntColumn get choiceCount => integer().nullable()();
  TextColumn get feedback => text()();
  TextColumn get interaction => text()();
  BoolColumn get autoAdapt => boolean()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {childId};
}

@DataClassName('SessionRow')
class PlaySessions extends Table {
  @override
  String get tableName => 'sessions';

  TextColumn get id => text()();
  TextColumn get childId => text().references(Children, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime().nullable()();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AttemptRow')
class Attempts extends Table {
  TextColumn get id => text()();
  TextColumn get childId => text().references(Children, #id, onDelete: KeyAction.cascade)();
  TextColumn get sessionId => text().nullable()();
  TextColumn get activityId => text()();
  IntColumn get activityVersion => integer()();
  TextColumn get difficulty => text()();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime()();
  TextColumn get outcome => text()();
  TextColumn get assistance => text()();
  IntColumn get itemsTotal => integer()();
  IntColumn get itemsIndependent => integer()();
  BoolColumn get choicesReduced => boolean().withDefault(const Constant(false))();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SyncStateRow')
class SyncState extends Table {
  IntColumn get id => integer()();
  IntColumn get lastCursor => integer().nullable()();
  DateTimeColumn get lastSuccessAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [Children, ChildPreferences, PlaySessions, Attempts, SyncState])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'abilitykids'));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
