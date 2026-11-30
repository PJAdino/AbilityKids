import 'package:abilitykids/data/db/database.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> addChild(String id) => db.into(db.children).insert(
    ChildrenCompanion.insert(id: id, nickname: 'Ami', ageRange: '3-4', avatarId: 'lion', updatedAt: DateTime.now()),
  );

  test('new rows start dirty (pending sync)', () async {
    await addChild('c1');
    final row = await db.select(db.children).getSingle();
    expect(row.dirty, isTrue);
    expect(row.deletedAt, isNull);
  });

  test('attempts cascade-delete with their child', () async {
    await addChild('c1');
    final now = DateTime.now();
    await db.into(db.attempts).insert(
      AttemptsCompanion.insert(
        id: 'a1',
        childId: 'c1',
        activityId: 'animal_find_01',
        activityVersion: 1,
        difficulty: 'supported',
        startedAt: now,
        endedAt: now,
        outcome: 'completed',
        assistance: 'hint',
        itemsTotal: 3,
        itemsIndependent: 2,
      ),
    );
    expect(await db.select(db.attempts).get(), hasLength(1));
    await (db.delete(db.children)..where((c) => c.id.equals('c1'))).go();
    expect(await db.select(db.attempts).get(), isEmpty);
  });

  test('attempt for an unknown child is refused', () async {
    final now = DateTime.now();
    expect(
      () => db.into(db.attempts).insert(
        AttemptsCompanion.insert(
          id: 'a1',
          childId: 'missing',
          activityId: 'x',
          activityVersion: 1,
          difficulty: 'standard',
          startedAt: now,
          endedAt: now,
          outcome: 'completed',
          assistance: 'independent',
          itemsTotal: 1,
          itemsIndependent: 1,
          sessionId: const Value(null),
        ),
      ),
      throwsA(isA<SqliteException>()),
    );
  });
}
