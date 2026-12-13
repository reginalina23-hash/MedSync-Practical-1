// database/database_helper.dart

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

import '../models/medication.dart';
import '../models/reminder.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();

  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;

    _database = await _initDB('medsync.db');
    return _database!;
  }

  Future<Database> _initDB(String fileName) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, fileName);

    return await openDatabase(
      path,
      version: 4,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _createDB,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            "ALTER TABLE medications ADD COLUMN end_date TEXT NOT NULL DEFAULT ''",
          );
          await db.execute(
            'ALTER TABLE medications ADD COLUMN active INTEGER NOT NULL DEFAULT 1',
          );
        }

        if (oldVersion < 3) {
          await db.execute('''
            CREATE TABLE dose_logs (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              medication_id INTEGER NOT NULL,
              scheduled_date TEXT NOT NULL,
              reminder_time TEXT NOT NULL,
              is_taken INTEGER NOT NULL DEFAULT 0,
              taken_at TEXT,
              FOREIGN KEY (medication_id)
                REFERENCES medications (id)
                ON DELETE CASCADE,
              UNIQUE (medication_id, scheduled_date, reminder_time)
            )
          ''');
        }

        if (oldVersion < 4) {
          await _createUsersTable(db);
        }
      },
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE medications (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        dosage TEXT NOT NULL,
        frequency TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL DEFAULT '',
        active INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE reminders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        medication_id INTEGER NOT NULL,
        reminder_time TEXT NOT NULL,
        is_enabled INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (medication_id)
          REFERENCES medications (id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE dose_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        medication_id INTEGER NOT NULL,
        scheduled_date TEXT NOT NULL,
        reminder_time TEXT NOT NULL,
        is_taken INTEGER NOT NULL DEFAULT 0,
        taken_at TEXT,
        FOREIGN KEY (medication_id)
          REFERENCES medications (id)
          ON DELETE CASCADE,
        UNIQUE (medication_id, scheduled_date, reminder_time)
      )
    ''');

    await _createUsersTable(db);
  }

  Future<void> _createUsersTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        full_name TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        phone TEXT NOT NULL DEFAULT '',
        password_hash TEXT NOT NULL,
        password_salt TEXT NOT NULL
      )
    ''');
  }

  // Generate a random salt for password protection.
  String _generateSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(
      16,
      (_) => random.nextInt(256),
    );

    return base64UrlEncode(bytes);
  }

  // Create a salted password hash.
  String _hashPassword(String password, String salt) {
    final bytes = utf8.encode('$salt$password');
    return sha256.convert(bytes).toString();
  }

  // REGISTER: Save a new user account.
  Future<int> registerUser({
    required String fullName,
    required String email,
    required String phone,
    required String password,
  }) async {
    final db = await database;

    final normalizedEmail = email.trim().toLowerCase();

    final existingUser = await db.query(
      'users',
      where: 'email = ?',
      whereArgs: [normalizedEmail],
      limit: 1,
    );

    if (existingUser.isNotEmpty) {
      throw StateError('An account with this email already exists.');
    }

    final salt = _generateSalt();
    final passwordHash = _hashPassword(password, salt);

    return await db.insert('users', {
      'full_name': fullName.trim(),
      'email': normalizedEmail,
      'phone': phone.trim(),
      'password_hash': passwordHash,
      'password_salt': salt,
    });
  }

  // LOGIN: Check the saved email and password.
  Future<Map<String, Object?>?> authenticateUser({
    required String email,
    required String password,
  }) async {
    final db = await database;

    final result = await db.query(
      'users',
      where: 'email = ?',
      whereArgs: [email.trim().toLowerCase()],
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    final user = result.first;
    final salt = user['password_salt'] as String;
    final savedHash = user['password_hash'] as String;

    final enteredHash = _hashPassword(password, salt);

    if (enteredHash != savedHash) {
      return null;
    }

    final safeUser = Map<String, Object?>.from(user);
    safeUser.remove('password_hash');
    safeUser.remove('password_salt');

    return safeUser;
  }

  // READ: Get a user's account details.
  Future<Map<String, Object?>?> getUserById(int id) async {
    final db = await database;

    final result = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    final safeUser = Map<String, Object?>.from(result.first);
    safeUser.remove('password_hash');
    safeUser.remove('password_salt');

    return safeUser;
  }

  // CREATE: Add medication and its reminder times.
  Future<int> insertMedication(Medication medication) async {
    final db = await database;

    return await db.transaction((txn) async {
      final medicationId = await txn.insert(
        'medications',
        medication.toMap()..remove('id'),
      );

      for (final time in medication.times) {
        await txn.insert('reminders', {
          'medication_id': medicationId,
          'reminder_time': time,
          'is_enabled': 1,
        });
      }

      return medicationId;
    });
  }

  // READ: Get all medications and their reminder times.
  Future<List<Medication>> getMedications() async {
    final db = await database;

    final medicationRows = await db.query('medications');
    final List<Medication> medications = [];

    for (final row in medicationRows) {
      final reminderRows = await db.query(
        'reminders',
        where: 'medication_id = ?',
        whereArgs: [row['id']],
      );

      final times = reminderRows
          .map((reminder) => reminder['reminder_time'] as String)
          .toList();

      medications.add(
        Medication.fromMap(row, times: times),
      );
    }

    return medications;
  }

  // UPDATE: Update medication and replace its reminder times.
  Future<int> updateMedication(Medication medication) async {
    final db = await database;

    if (medication.id == null) {
      throw ArgumentError('Medication ID is required.');
    }

    return await db.transaction((txn) async {
      final result = await txn.update(
        'medications',
        medication.toMap()..remove('id'),
        where: 'id = ?',
        whereArgs: [medication.id],
      );

      await txn.delete(
        'reminders',
        where: 'medication_id = ?',
        whereArgs: [medication.id],
      );

      for (final time in medication.times) {
        await txn.insert('reminders', {
          'medication_id': medication.id,
          'reminder_time': time,
          'is_enabled': 1,
        });
      }

      return result;
    });
  }

  // DELETE: Delete medication and its related records.
  Future<int> deleteMedication(int id) async {
    final db = await database;

    return await db.delete(
      'medications',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // CREATE: Add a reminder.
  Future<int> insertReminder(Reminder reminder) async {
    final db = await database;

    return await db.insert(
      'reminders',
      reminder.toMap()..remove('id'),
    );
  }

  // READ: Get reminders for one medication.
  Future<List<Reminder>> getReminders(int medicationId) async {
    final db = await database;

    final result = await db.query(
      'reminders',
      where: 'medication_id = ?',
      whereArgs: [medicationId],
    );

    return result.map((map) => Reminder.fromMap(map)).toList();
  }

  // CREATE/UPDATE: Mark a medication dose as taken.
  Future<void> markDoseTaken(
    int medicationId,
    String scheduledDate,
    String reminderTime,
  ) async {
    final db = await database;

    await db.insert(
      'dose_logs',
      {
        'medication_id': medicationId,
        'scheduled_date': scheduledDate,
        'reminder_time': reminderTime,
        'is_taken': 1,
        'taken_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // READ: Check whether a medication dose has been taken.
  Future<bool> isDoseTaken(
    int medicationId,
    String scheduledDate,
    String reminderTime,
  ) async {
    final db = await database;

    final result = await db.query(
      'dose_logs',
      columns: ['is_taken'],
      where: 'medication_id = ? AND scheduled_date = ? AND reminder_time = ?',
      whereArgs: [medicationId, scheduledDate, reminderTime],
      limit: 1,
    );

    if (result.isEmpty) {
      return false;
    }

    return result.first['is_taken'] == 1;
  }

  // READ: Get all dose records for a specific date.
  Future<List<Map<String, Object?>>> getDoseLogs(
    String scheduledDate,
  ) async {
    final db = await database;

    return await db.query(
      'dose_logs',
      where: 'scheduled_date = ?',
      whereArgs: [scheduledDate],
    );
  }

  // UPDATE: Update a reminder.
  Future<int> updateReminder(Reminder reminder) async {
    final db = await database;

    return await db.update(
      'reminders',
      reminder.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [reminder.id],
    );
  }

  // DELETE: Delete a reminder.
  Future<int> deleteReminder(int id) async {
    final db = await database;

    return await db.delete(
      'reminders',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> close() async {
    final db = await database;
    await db.close();
    _database = null;
  }
}
