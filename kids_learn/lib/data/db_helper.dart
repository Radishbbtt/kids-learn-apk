import 'dart:async';

import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/models.dart';

/// 本地 SQLite 数据层。所有查询均使用参数绑定，防止 SQL 注入。
class DbHelper {
  static final DbHelper _instance = DbHelper._internal();
  factory DbHelper() => _instance;
  DbHelper._internal();

  Database? _db;

  static const _dbName = 'kids_learn.db';
  static const _dbVersion = 2;

  Future<Database> get database async {
    final db = _db;
    if (db != null && db.isOpen) return db;
    _db = await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final dir = await getDatabasesPath();
    final path = join(dir, _dbName);
    return openDatabase(
      path,
      version: _dbVersion,
      onConfigure: (db) async {
        // SQLite 默认关闭外键约束，必须显式开启，级联删除才会生效
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();
    batch.execute('''
      CREATE TABLE grades (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        number INTEGER NOT NULL UNIQUE,
        name TEXT NOT NULL,
        stage TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    batch.execute('''
      CREATE TABLE subjects (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        icon TEXT DEFAULT '📚',
        color TEXT DEFAULT '#534AB7',
        is_preset INTEGER DEFAULT 0,
        sort_order INTEGER DEFAULT 0,
        grade_id INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (grade_id) REFERENCES grades(id) ON DELETE CASCADE
      )
    ''');
    batch.execute('''
      CREATE TABLE questions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        subject_id INTEGER NOT NULL,
        stem TEXT NOT NULL,
        answer TEXT DEFAULT '',
        analysis TEXT DEFAULT '',
        image_path TEXT,
        mark TEXT DEFAULT 'wrong',
        error_reason TEXT,
        source TEXT DEFAULT 'ocr_manual',
        mastery REAL DEFAULT 0.0,
        parent_question_id INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (subject_id) REFERENCES subjects(id) ON DELETE CASCADE,
        FOREIGN KEY (parent_question_id) REFERENCES questions(id) ON DELETE SET NULL
      )
    ''');
    batch.execute('''
      CREATE TABLE knowledge_points (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        subject_id INTEGER NOT NULL,
        parent_id INTEGER,
        source_tag TEXT DEFAULT '',
        FOREIGN KEY (subject_id) REFERENCES subjects(id) ON DELETE CASCADE
      )
    ''');
    batch.execute('''
      CREATE TABLE question_kp (
        question_id INTEGER NOT NULL,
        kp_id INTEGER NOT NULL,
        confidence REAL DEFAULT 1.0,
        PRIMARY KEY (question_id, kp_id),
        FOREIGN KEY (question_id) REFERENCES questions(id) ON DELETE CASCADE,
        FOREIGN KEY (kp_id) REFERENCES knowledge_points(id) ON DELETE CASCADE
      )
    ''');
    batch.execute('''
      CREATE TABLE review_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        question_id INTEGER NOT NULL,
        review_stage INTEGER DEFAULT 1,
        next_review_at TEXT,
        last_review_at TEXT,
        self_score INTEGER,
        done INTEGER DEFAULT 0,
        FOREIGN KEY (question_id) REFERENCES questions(id) ON DELETE CASCADE
      )
    ''');
    batch.execute('''
      CREATE TABLE profile_cache (
        subject_id INTEGER PRIMARY KEY,
        snapshot_json TEXT DEFAULT '{}',
        strong_kps TEXT DEFAULT '[]',
        weak_kps TEXT DEFAULT '[]',
        suggestions TEXT DEFAULT '[]',
        computed_at TEXT NOT NULL,
        FOREIGN KEY (subject_id) REFERENCES subjects(id) ON DELETE CASCADE
      )
    ''');
    batch.execute(
        'CREATE INDEX idx_questions_subject ON questions(subject_id)');
    batch.execute(
        'CREATE INDEX idx_questions_mark ON questions(mark)');
    batch.execute(
        'CREATE INDEX idx_review_next ON review_records(next_review_at)');
    batch.execute('''
      CREATE TABLE app_config (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    batch.execute('CREATE INDEX idx_subjects_grade ON subjects(grade_id)');
    batch.execute('CREATE INDEX idx_questions_parent ON questions(parent_question_id)');
    await batch.commit(noResult: true);
    await _seedPresetGrades(db);
    await _seedPresetSubjects(db);
  }

  /// v1 -> v2 迁移：保留全部既有题目与科目数据，仅增量加表/加列。
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS grades (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          number INTEGER NOT NULL UNIQUE,
          name TEXT NOT NULL,
          stage TEXT NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');
      await _seedPresetGrades(db);
      if (!await _hasColumn(db, 'subjects', 'grade_id')) {
        await db.execute('ALTER TABLE subjects ADD COLUMN grade_id INTEGER');
      }
      if (!await _hasColumn(db, 'questions', 'parent_question_id')) {
        await db.execute('ALTER TABLE questions ADD COLUMN parent_question_id INTEGER');
      }
      await db.execute('''
        CREATE TABLE IF NOT EXISTS app_config (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_subjects_grade ON subjects(grade_id)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_questions_parent ON questions(parent_question_id)');
    }
  }

  Future<bool> _hasColumn(Database db, String table, String column) async {
    final cols = await db.rawQuery('PRAGMA table_info($table)');
    return cols.any((c) => c['name'] == column);
  }

  Future<void> _seedPresetGrades(Database db) async {
    final count = (await db.rawQuery('SELECT COUNT(*) AS c FROM grades')).first['c'] as int;
    if (count > 0) return;
    final now = DateTime.now().toIso8601String();
    for (final g in Grade.presetGrades(now)) {
      await db.insert('grades', g.toMap(), conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  Future<void> _seedPresetSubjects(Database db) async {
    final now = DateTime.now().toIso8601String();
    const presets = [
      ('语文', '📖', '#D85A30'),
      ('数学', '🔢', '#534AB7'),
      ('英语', '🔤', '#185FA5'),
      ('物理', '⚛️', '#0F6E56'),
      ('化学', '🧪', '#BA7517'),
      ('生物', '🧬', '#639922'),
      ('政治', '📜', '#993C1D'),
      ('历史', '🏛️', '#854F0B'),
      ('地理', '🌍', '#1D9E75'),
    ];
    var order = 0;
    for (final (name, icon, color) in presets) {
      await db.insert('subjects', Subject(
        name: name,
        icon: icon,
        color: color,
        isPreset: 1,
        sortOrder: order++,
        createdAt: now,
      ).toMap());
    }
  }

  // ---------- grades ----------
  Future<List<Grade>> getGrades() async {
    final db = await database;
    final rows = await db.query('grades', orderBy: 'number ASC');
    return rows.map(Grade.fromMap).toList();
  }

  Future<Grade?> getGradeByNumber(int number) async {
    final db = await database;
    final rows = await db.query('grades', where: 'number = ?', whereArgs: [number], limit: 1);
    return rows.isEmpty ? null : Grade.fromMap(rows.first);
  }

  Future<Grade?> getGradeById(int id) async {
    final db = await database;
    final rows = await db.query('grades', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Grade.fromMap(rows.first);
  }

  // ---------- subjects ----------
  /// gradeId == null 返回全部；否则返回「该年级专属 + 通用科目」。
  Future<List<Subject>> getSubjects({int? gradeId}) async {
    final db = await database;
    final rows = gradeId == null
        ? await db.query('subjects', orderBy: 'sort_order ASC, id ASC')
        : await db.rawQuery(
            'SELECT * FROM subjects WHERE grade_id = ? OR grade_id IS NULL '
            'ORDER BY (grade_id IS NULL) ASC, sort_order ASC, id ASC',
            [gradeId]);
    return rows.map(Subject.fromMap).toList();
  }

  /// 仅某年级自己的专属科目（用于年级管理页）。
  Future<List<Subject>> getGradeSubjects(int gradeId) async {
    final db = await database;
    final rows = await db.query('subjects',
        where: 'grade_id = ?', whereArgs: [gradeId],
        orderBy: 'sort_order ASC, id ASC');
    return rows.map(Subject.fromMap).toList();
  }

  Future<int> insertSubject(Subject s) async {
    final db = await database;
    return db.insert('subjects', s.toMap());
  }

  Future<int> updateSubject(Subject s) async {
    final db = await database;
    return db.update('subjects', s.toMap(), where: 'id = ?', whereArgs: [s.id]);
  }

  Future<int> deleteSubject(int id) async {
    final db = await database;
    return db.transaction((txn) async {
      // 显式清理子表，避免不同 sqflite/sqlite 版本外键行为差异导致孤儿数据
      final qids = (await txn.query('questions', columns: ['id'],
          where: 'subject_id = ?', whereArgs: [id]))
          .map((r) => r['id'] as int).toList();
      for (final qid in qids) {
        await txn.delete('review_records', where: 'question_id = ?', whereArgs: [qid]);
        await txn.delete('question_kp', where: 'question_id = ?', whereArgs: [qid]);
      }
      await txn.rawUpdate(
          'UPDATE questions SET parent_question_id = NULL WHERE parent_question_id IN '
          '(SELECT id FROM questions WHERE subject_id = ?)', [id]);
      await txn.delete('questions', where: 'subject_id = ?', whereArgs: [id]);
      await txn.delete('knowledge_points', where: 'subject_id = ?', whereArgs: [id]);
      await txn.delete('profile_cache', where: 'subject_id = ?', whereArgs: [id]);
      return txn.delete('subjects', where: 'id = ? AND is_preset = 0', whereArgs: [id]);
    });
  }

  // ---------- questions ----------
  Future<int> insertQuestion(Question q) async {
    final db = await database;
    return db.transaction((txn) async {
      final qid = await txn.insert('questions', q.toMap());
      for (final kpId in q.kpIds) {
        await txn.insert('question_kp', {
          'question_id': qid,
          'kp_id': kpId,
          'confidence': 1.0,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      // 录入即建首轮复习记录（1 天后）
      final next = DateTime.now().add(const Duration(days: 1)).toIso8601String();
      await txn.insert('review_records', ReviewRecord(
        questionId: qid,
        reviewStage: 1,
        nextReviewAt: next,
      ).toMap());
      return qid;
    });
  }

  Future<int> updateQuestion(Question q) async {
    final db = await database;
    return db.update('questions', q.toMap(), where: 'id = ?', whereArgs: [q.id]);
  }

  Future<int> deleteQuestion(int id) async {
    final db = await database;
    return db.transaction((txn) async {
      await txn.rawUpdate(
          'UPDATE questions SET parent_question_id = NULL WHERE parent_question_id = ?', [id]);
      return txn.delete('questions', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<List<Question>> getQuestions({
    int? subjectId,
    String? mark,
    String? errorReason,
    int? kpId,
    String? fromDate,
    String? toDate,
    bool onlyUnmastered = false,
    String orderBy = 'created_at DESC',
  }) async {
    final db = await database;
    final where = <String>[];
    final args = <dynamic>[];
    if (subjectId != null) { where.add('subject_id = ?'); args.add(subjectId); }
    if (mark != null) { where.add('mark = ?'); args.add(mark); }
    if (errorReason != null) { where.add('error_reason = ?'); args.add(errorReason); }
    if (fromDate != null) { where.add('created_at >= ?'); args.add(fromDate); }
    if (toDate != null) { where.add('created_at <= ?'); args.add(toDate); }
    if (onlyUnmastered) { where.add('mastery < 0.6'); }
    if (kpId != null) {
      where.add('id IN (SELECT question_id FROM question_kp WHERE kp_id = ?)');
      args.add(kpId);
    }
    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    // orderBy 只允许受控值，避免注入
    const allowedOrder = {'created_at DESC', 'created_at ASC', 'mastery ASC', 'mastery DESC'};
    final safeOrder = allowedOrder.contains(orderBy) ? orderBy : 'created_at DESC';
    final rows = await db.rawQuery(
      'SELECT * FROM questions $whereSql ORDER BY $safeOrder', args);
    final questions = <Question>[];
    for (final row in rows) {
      final q = Question.fromMap(row);
      final kpRows = await db.rawQuery('''
        SELECT k.* FROM knowledge_points k
        JOIN question_kp qk ON qk.kp_id = k.id
        WHERE qk.question_id = ?
      ''', [q.id]);
      questions.add(Question(
        id: q.id, subjectId: q.subjectId, stem: q.stem, answer: q.answer,
        analysis: q.analysis, imagePath: q.imagePath, mark: q.mark,
        errorReason: q.errorReason, source: q.source, mastery: q.mastery,
        parentQuestionId: q.parentQuestionId,
        createdAt: q.createdAt,
        kps: kpRows.map(KnowledgePoint.fromMap).toList(),
      ));
    }
    return questions;
  }

  /// 查询某母题下已生成的全部相似题（按录入时间倒序）。
  Future<List<Question>> getSimilarQuestions(int parentQuestionId) async {
    final db = await database;
    final rows = await db.query('questions',
        where: 'parent_question_id = ?', whereArgs: [parentQuestionId],
        orderBy: 'created_at DESC, id DESC');
    final result = <Question>[];
    for (final row in rows) {
      final q = Question.fromMap(row);
      final kpRows = await db.rawQuery('''
        SELECT k.* FROM knowledge_points k
        JOIN question_kp qk ON qk.kp_id = k.id
        WHERE qk.question_id = ?
      ''', [q.id]);
      result.add(Question(
        id: q.id, subjectId: q.subjectId, stem: q.stem, answer: q.answer,
        analysis: q.analysis, imagePath: q.imagePath, mark: q.mark,
        errorReason: q.errorReason, source: q.source, mastery: q.mastery,
        parentQuestionId: q.parentQuestionId, createdAt: q.createdAt,
        kps: kpRows.map(KnowledgePoint.fromMap).toList(),
      ));
    }
    return result;
  }

  // ---------- app_config（OCR/接口配置持久化） ----------
  Future<String?> getConfig(String key) async {
    final db = await database;
    final rows = await db.query('app_config', where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setConfig(String key, String value) async {
    final db = await database;
    await db.insert('app_config', {
      'key': key,
      'value': value,
      'updated_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> deleteConfig(String key) async {
    final db = await database;
    return db.delete('app_config', where: 'key = ?', whereArgs: [key]);
  }

  // ---------- knowledge points ----------
  Future<int> insertKnowledgePoint(KnowledgePoint kp) async {
    final db = await database;
    // 同科目同名去重
    final existing = await db.query('knowledge_points',
        where: 'name = ? AND subject_id = ?', whereArgs: [kp.name, kp.subjectId]);
    if (existing.isNotEmpty) return existing.first['id'] as int;
    return db.insert('knowledge_points', kp.toMap());
  }

  Future<List<KnowledgePoint>> getKnowledgePoints(int subjectId) async {
    final db = await database;
    final rows = await db.query('knowledge_points',
        where: 'subject_id = ?', whereArgs: [subjectId], orderBy: 'name ASC');
    return rows.map(KnowledgePoint.fromMap).toList();
  }

  // ---------- review records ----------
  Future<List<ReviewRecord>> getDueReviews({String? beforeDate}) async {
    final db = await database;
    final cutoff = beforeDate ?? DateTime.now().toIso8601String();
    final rows = await db.query('review_records',
        where: 'done = 0 AND next_review_at <= ?',
        whereArgs: [cutoff], orderBy: 'next_review_at ASC');
    return rows.map(ReviewRecord.fromMap).toList();
  }

  Future<int> completeReview(ReviewRecord r, int selfScore) async {
    final db = await database;
    final stages = [1, 3, 7, 15];
    final nextStage = r.reviewStage >= 15 ? 15 : stages[stages.indexOf(r.reviewStage) + 1];
    final days = r.reviewStage >= 15 ? 15 : nextStage;
    final next = DateTime.now().add(Duration(days: days)).toIso8601String();
    final done = r.reviewStage >= 15 ? 1 : 0;
    return db.transaction((txn) async {
      await txn.update('review_records', {
        'done': done,
        'last_review_at': DateTime.now().toIso8601String(),
        'next_review_at': next,
        'review_stage': nextStage,
        'self_score': selfScore,
      }, where: 'id = ?', whereArgs: [r.id]);
      // 自评同步到题目掌握度（简单线性映射）
      await txn.update('questions', {'mastery': (selfScore / 100).clamp(0.0, 1.0)},
          where: 'id = ?', whereArgs: [r.questionId]);
      return done;
    });
  }
}
