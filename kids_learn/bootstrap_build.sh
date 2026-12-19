#!/usr/bin/env bash
# ============================================================
# 小学习题宝 - 自包含工程生成 + APK 构建脚本
# ------------------------------------------------------------
# 本脚本内嵌了全部 Flutter 源码。只要有 Flutter SDK（含 Android
# SDK + JDK 17），运行一个文件即可生成完整工程并构建 Release APK。
#
# 用法：
#   bash bootstrap_build.sh [目标目录]        # 默认 kids_learn
#   bash bootstrap_build.sh /path/to/project  # 指定目录
#
# 只生成工程、不构建：
#   BUILD_APK=0 bash bootstrap_build.sh
# ============================================================
set -euo pipefail

ROOT="${1:-kids_learn}"
BUILD_APK="${BUILD_APK:-1}"
mkdir -p "$ROOT/lib/models" "$ROOT/lib/data" "$ROOT/lib/services" \
         "$ROOT/lib/state" "$ROOT/lib/screens" "$ROOT/.github/workflows"

w() { cat > "$ROOT/$1"; }

w pubspec.yaml <<'EOF_KIDS_LEARN'
name: kids_learn
description: 儿童学习软件 - 拍照录题、错题本、学情画像
publish_to: 'none'
version: 1.0.0+1

environment:
  sdk: '>=3.0.0 <4.0.0'

dependencies:
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.6
  sqflite: ^2.3.3+1
  path: ^1.9.0
  provider: ^6.1.2
  image_picker: ^1.1.2
  fl_chart: ^0.69.0

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^4.0.0

flutter:
  uses-material-design: true
EOF_KIDS_LEARN

w lib/main.dart <<'EOF_KIDS_LEARN'
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'state/app_state.dart';
import 'screens/home_screen.dart';
import 'screens/scan_screen.dart';
import 'screens/wrong_book_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/profile_screen.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KidsLearnApp());
}

class KidsLearnApp extends StatelessWidget {
  const KidsLearnApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppState()..loadAll(),
      child: MaterialApp(
        title: '小学习题宝',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: const MainShell(),
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  final _pages = const [
    HomeScreen(),
    ScanScreen(),
    WrongBookScreen(),
    StatsScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: _pages[_index]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: '首页'),
          NavigationDestination(icon: Icon(Icons.document_scanner_outlined), selectedIcon: Icon(Icons.document_scanner), label: '扫描'),
          NavigationDestination(icon: Icon(Icons.book_outlined), selectedIcon: Icon(Icons.book), label: '错题本'),
          NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights), label: '画像'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: '我的'),
        ],
      ),
    );
  }
}
EOF_KIDS_LEARN

w lib/theme.dart <<'EOF_KIDS_LEARN'
import 'package:flutter/material.dart';

/// 护眼配色：米白背景 + 柔和主色，圆角卡片，适合儿童阅读。
class AppTheme {
  static const bg = Color(0xFFF7F5EF);        // 米白护眼背景
  static const surface = Color(0xFFFFFFFF);
  static const primary = Color(0xFF534AB7);   // 柔和紫
  static const primarySoft = Color(0xFFEEEDFE);
  static const accentGreen = Color(0xFF0F6E56);
  static const accentGreenSoft = Color(0xFFE1F5EE);
  static const accentCoral = Color(0xFF993C1D);
  static const accentCoralSoft = Color(0xFFFAECE7);
  static const textMain = Color(0xFF2C2C2A);
  static const textMuted = Color(0xFF5F5E5A);

  static ThemeData get light => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: primary,
          surface: surface,
        ),
        scaffoldBackgroundColor: bg,
        appBarTheme: const AppBarTheme(
          backgroundColor: bg,
          foregroundColor: textMain,
          elevation: 0,
          centerTitle: true,
          titleTextStyle: TextStyle(
            fontSize: 18, fontWeight: FontWeight.w500, color: textMain),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: surface,
          indicatorColor: primarySoft,
        ),
      );

  /// 十六进制字符串转 Color（科目自定义色）
  static Color fromHex(String hex) {
    final v = hex.replaceAll('#', '');
    return Color(int.parse('FF$v', radix: 16));
  }
}
EOF_KIDS_LEARN

w lib/models/models.dart <<'EOF_KIDS_LEARN'
// 数据模型：与 ER 图中的 6 张表一一对应。

class Subject {
  final int? id;
  final String name;
  final String icon;      // emoji 或图标键
  final String color;     // 十六进制颜色字符串
  final int isPreset;     // 1=预置不可删
  final int sortOrder;
  final String createdAt;

  Subject({
    this.id,
    required this.name,
    this.icon = '📚',
    this.color = '#534AB7',
    this.isPreset = 0,
    this.sortOrder = 0,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'icon': icon,
        'color': color,
        'is_preset': isPreset,
        'sort_order': sortOrder,
        'created_at': createdAt,
      };

  factory Subject.fromMap(Map<String, dynamic> m) => Subject(
        id: m['id'] as int?,
        name: m['name'] as String,
        icon: m['icon'] as String? ?? '📚',
        color: m['color'] as String? ?? '#534AB7',
        isPreset: (m['is_preset'] as int?) ?? 0,
        sortOrder: (m['sort_order'] as int?) ?? 0,
        createdAt: m['created_at'] as String,
      );
}

enum QuestionMark { wrong, good, review }

extension QuestionMarkX on QuestionMark {
  String get dbValue => switch (this) {
        QuestionMark.wrong => 'wrong',
        QuestionMark.good => 'good',
        QuestionMark.review => 'review',
      };
  String get label => switch (this) {
        QuestionMark.wrong => '错题',
        QuestionMark.good => '好题',
        QuestionMark.review => '待复习',
      };
  static QuestionMark fromDb(String v) => switch (v) {
        'good' => QuestionMark.good,
        'review' => QuestionMark.review,
        _ => QuestionMark.wrong,
      };
}

enum ErrorReason { calc, concept, reading, clueless }

extension ErrorReasonX on ErrorReason {
  String get dbValue => switch (this) {
        ErrorReason.calc => 'calc',
        ErrorReason.concept => 'concept',
        ErrorReason.reading => 'reading',
        ErrorReason.clueless => 'clueless',
      };
  String get label => switch (this) {
        ErrorReason.calc => '计算失误',
        ErrorReason.concept => '概念不清',
        ErrorReason.reading => '审题偏差',
        ErrorReason.clueless => '完全不会',
      };
  static ErrorReason? fromDb(String? v) => switch (v) {
        'calc' => ErrorReason.calc,
        'concept' => ErrorReason.concept,
        'reading' => ErrorReason.reading,
        'clueless' => ErrorReason.clueless,
        _ => null,
      };
}

class Question {
  final int? id;
  final int subjectId;
  final String stem;
  final String answer;
  final String analysis;
  final String? imagePath;
  final QuestionMark mark;
  final ErrorReason? errorReason;
  final String source;        // ocr_manual / question_bank
  final double mastery;       // 0..1
  final String createdAt;
  final List<int> kpIds;      // 关联知识点（非表字段）
  final List<KnowledgePoint> kps; // 关联对象（非表字段）

  Question({
    this.id,
    required this.subjectId,
    required this.stem,
    this.answer = '',
    this.analysis = '',
    this.imagePath,
    this.mark = QuestionMark.wrong,
    this.errorReason,
    this.source = 'ocr_manual',
    this.mastery = 0.0,
    required this.createdAt,
    this.kpIds = const [],
    this.kps = const [],
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'subject_id': subjectId,
        'stem': stem,
        'answer': answer,
        'analysis': analysis,
        'image_path': imagePath,
        'mark': mark.dbValue,
        'error_reason': errorReason?.dbValue,
        'source': source,
        'mastery': mastery,
        'created_at': createdAt,
      };

  factory Question.fromMap(Map<String, dynamic> m) => Question(
        id: m['id'] as int?,
        subjectId: m['subject_id'] as int,
        stem: m['stem'] as String,
        answer: m['answer'] as String? ?? '',
        analysis: m['analysis'] as String? ?? '',
        imagePath: m['image_path'] as String?,
        mark: QuestionMarkX.fromDb(m['mark'] as String? ?? 'wrong'),
        errorReason: ErrorReasonX.fromDb(m['error_reason'] as String?),
        source: m['source'] as String? ?? 'ocr_manual',
        mastery: (m['mastery'] as num?)?.toDouble() ?? 0.0,
        createdAt: m['created_at'] as String,
      );
}

class KnowledgePoint {
  final int? id;
  final String name;
  final int subjectId;
  final int? parentId;
  final String sourceTag;

  KnowledgePoint({
    this.id,
    required this.name,
    required this.subjectId,
    this.parentId,
    this.sourceTag = '',
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'subject_id': subjectId,
        'parent_id': parentId,
        'source_tag': sourceTag,
      };

  factory KnowledgePoint.fromMap(Map<String, dynamic> m) => KnowledgePoint(
        id: m['id'] as int?,
        name: m['name'] as String,
        subjectId: m['subject_id'] as int,
        parentId: m['parent_id'] as int?,
        sourceTag: m['source_tag'] as String? ?? '',
      );
}

class ReviewRecord {
  final int? id;
  final int questionId;
  final int reviewStage;      // 1/3/7/15
  final String? nextReviewAt;
  final String? lastReviewAt;
  final int? selfScore;       // 0..100
  final int done;

  ReviewRecord({
    this.id,
    required this.questionId,
    this.reviewStage = 1,
    this.nextReviewAt,
    this.lastReviewAt,
    this.selfScore,
    this.done = 0,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'question_id': questionId,
        'review_stage': reviewStage,
        'next_review_at': nextReviewAt,
        'last_review_at': lastReviewAt,
        'self_score': selfScore,
        'done': done,
      };

  factory ReviewRecord.fromMap(Map<String, dynamic> m) => ReviewRecord(
        id: m['id'] as int?,
        questionId: m['question_id'] as int,
        reviewStage: (m['review_stage'] as int?) ?? 1,
        nextReviewAt: m['next_review_at'] as String?,
        lastReviewAt: m['last_review_at'] as String?,
        selfScore: m['self_score'] as int?,
        done: (m['done'] as int?) ?? 0,
      );
}

// OCR 识别结果
class OcrResult {
  final String text;
  final String latex;
  final List<String> regions; // 多题切分后的每道题文本

  OcrResult({
    required this.text,
    this.latex = '',
    this.regions = const [],
  });
}

// 题库搜题结果
class QuestionMatch {
  final String answer;
  final String analysis;
  final List<String> kpTags;

  QuestionMatch({
    required this.answer,
    this.analysis = '',
    this.kpTags = const [],
  });
}
EOF_KIDS_LEARN

w lib/data/db_helper.dart <<'EOF_KIDS_LEARN'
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
  static const _dbVersion = 1;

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
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();
    batch.execute('''
      CREATE TABLE subjects (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        icon TEXT DEFAULT '📚',
        color TEXT DEFAULT '#534AB7',
        is_preset INTEGER DEFAULT 0,
        sort_order INTEGER DEFAULT 0,
        created_at TEXT NOT NULL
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
        created_at TEXT NOT NULL,
        FOREIGN KEY (subject_id) REFERENCES subjects(id) ON DELETE CASCADE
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
    await batch.commit(noResult: true);
    await _seedPresetSubjects(db);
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

  // ---------- subjects ----------
  Future<List<Subject>> getSubjects() async {
    final db = await database;
    final rows = await db.query('subjects', orderBy: 'sort_order ASC, id ASC');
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
    return db.delete('questions', where: 'id = ?', whereArgs: [id]);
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
        createdAt: q.createdAt,
        kps: kpRows.map(KnowledgePoint.fromMap).toList(),
      ));
    }
    return questions;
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
EOF_KIDS_LEARN

w lib/services/providers.dart <<'EOF_KIDS_LEARN'
import 'dart:developer' as developer;

import '../models/models.dart';

/// OCR 识别层抽象。切换供应商只需实现此接口并在 ProviderFactory 注册。
abstract class OcrProvider {
  String get name;
  Future<OcrResult> recognize(String imagePath);
}

/// 题库搜题层抽象。
abstract class QuestionBankProvider {
  String get name;
  Future<QuestionMatch?> search(String stem);
  Future<List<QuestionMatch>> similar(List<String> kpTags, {String? excludeStem});
}

/// ---------------- Mock 实现（MVP 可运行，无需 key） ----------------

class MockOcrProvider implements OcrProvider {
  @override
  String get name => 'Mock OCR';

  @override
  Future<OcrResult> recognize(String imagePath) async {
    // 模拟网络延迟
    await Future<void>.delayed(const Duration(milliseconds: 400));
    developer.log('[MockOCR] recognize $imagePath', name: 'ocr');
    return OcrResult(
      text: '解方程：x² + 2x − 3 = 0，并写出求解过程。',
      latex: r'$x^2 + 2x - 3 = 0$',
      regions: ['解方程：x² + 2x − 3 = 0'],
    );
  }
}

class MockQuestionBankProvider implements QuestionBankProvider {
  @override
  String get name => 'Mock QuestionBank';

  @override
  Future<QuestionMatch?> search(String stem) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    developer.log('[MockQB] search "$stem"', name: 'qb');
    return QuestionMatch(
      answer: 'x = 1 或 x = −3',
      analysis: '因式分解：(x−1)(x+3)=0，故 x=1 或 x=−3。',
      kpTags: ['一元二次方程', '因式分解'],
    );
  }

  @override
  Future<List<QuestionMatch>> similar(List<String> kpTags, {String? excludeStem}) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return [
      QuestionMatch(answer: 'x = 2 或 x = −4', analysis: '十字相乘法', kpTags: kpTags),
      QuestionMatch(answer: 'x = 3 或 x = −1', analysis: '配方法', kpTags: kpTags),
    ];
  }
}

/// ---------------- 真实实现骨架（填入 key 后启用） ----------------
/// 注意：key 不得写死在前端。生产环境应通过自建后端中转，
/// 前端只调用后端转发接口。此处仅展示参数结构与调用位置。

class TencentOcrProvider implements OcrProvider {
  final String Function() secretId;   // 从设置页/安全存储读取
  final String Function() secretKey;
  final String backendBaseUrl;        // 自建中转服务地址

  TencentOcrProvider({
    required this.secretId,
    required this.secretKey,
    required this.backendBaseUrl,
  });

  @override
  String get name => '腾讯云 OCR';

  @override
  Future<OcrResult> recognize(String imagePath) async {
    // TODO: 将图片上传至 backendBaseUrl/ocr，由后端签名调用腾讯云 FormulaOCR
    // 请求体: { image: base64, secretId, secretKey, type: 'formula| printed' }
    // 响应体: { text, latex, regions }
    throw UnimplementedError(
        '请配置后端中转服务后再启用腾讯云 OCR，MVP 阶段请使用 MockOcrProvider');
  }
}

class XkwQuestionBankProvider implements QuestionBankProvider {
  final String backendBaseUrl;

  XkwQuestionBankProvider({required this.backendBaseUrl});

  @override
  String get name => '学科网题库';

  @override
  Future<QuestionMatch?> search(String stem) async {
    // TODO: 调用 backendBaseUrl/qb/search，由后端签名调用学科网搜题接口
    throw UnimplementedError(
        '请配置后端中转服务后再启用学科网题库，MVP 阶段请使用 MockQuestionBankProvider');
  }

  @override
  Future<List<QuestionMatch>> similar(List<String> kpTags, {String? excludeStem}) async {
    // TODO: 调用 backendBaseUrl/qb/similar
    throw UnimplementedError('请配置后端中转服务后再启用');
  }
}

/// 工厂：根据配置返回 provider 实例。切换供应商只改这里。
class ProviderFactory {
  static OcrProvider ocr({bool useMock = true}) =>
      useMock ? MockOcrProvider() : throw UnimplementedError('需注入后端配置');

  static QuestionBankProvider questionBank({bool useMock = true}) =>
      useMock ? MockQuestionBankProvider() : throw UnimplementedError('需注入后端配置');
}
EOF_KIDS_LEARN

w lib/state/app_state.dart <<'EOF_KIDS_LEARN'
import 'package:flutter/foundation.dart';

import '../data/db_helper.dart';
import '../models/models.dart';
import '../services/providers.dart';

class AppState extends ChangeNotifier {
  final DbHelper _db = DbHelper();
  final OcrProvider _ocr = ProviderFactory.ocr();
  final QuestionBankProvider _qb = ProviderFactory.questionBank();

  List<Subject> subjects = [];
  List<Question> questions = [];
  List<KnowledgePoint> kps = [];
  List<ReviewRecord> dueReviews = [];
  bool loading = false;
  String? error;

  Future<void> loadAll() async {
    _setLoading(true);
    try {
      subjects = await _db.getSubjects();
      questions = await _db.getQuestions();
      if (subjects.isNotEmpty) kps = await _db.getKnowledgePoints(subjects.first.id!);
      dueReviews = await _db.getDueReviews();
      error = null;
    } catch (e) {
      error = e.toString();
    } finally {
      _setLoading(false);
    }
  }

  void _setLoading(bool v) { loading = v; notifyListeners(); }

  // ---------- 科目 ----------
  Future<void> addSubject(String name, {String icon = '📚', String color = '#534AB7'}) async {
    await _db.insertSubject(Subject(
      name: name, icon: icon, color: color,
      createdAt: DateTime.now().toIso8601String(),
      sortOrder: subjects.length,
    ));
    await loadAll();
  }

  Future<void> updateSubject(Subject s) async { await _db.updateSubject(s); await loadAll(); }

  Future<void> deleteSubject(int id) async { await _db.deleteSubject(id); await loadAll(); }

  // ---------- 录题 ----------
  /// 主链路：拍照 -> OCR -> 题库搜题 -> 结构化结果（供 UI 二次编辑）
  Future<Question> scanToQuestion(String imagePath, int subjectId) async {
    final ocr = await _ocr.recognize(imagePath);
    final match = await _qb.search(ocr.text);
    final kpIds = <int>[];
    for (final tag in match?.kpTags ?? <String>[]) {
      final kp = KnowledgePoint(name: tag, subjectId: subjectId, sourceTag: 'qb');
      kpIds.add(await _db.insertKnowledgePoint(kp));
    }
    return Question(
      subjectId: subjectId,
      stem: ocr.text,
      answer: match?.answer ?? '',
      analysis: match?.analysis ?? '',
      imagePath: imagePath,
      mark: QuestionMark.wrong,
      source: 'ocr_manual',
      createdAt: DateTime.now().toIso8601String(),
      kpIds: kpIds,
    );
  }

  Future<void> saveQuestion(Question q) async {
    await _db.insertQuestion(q);
    await loadAll();
  }

  Future<void> deleteQuestion(int id) async { await _db.deleteQuestion(id); await loadAll(); }

  Future<List<Question>> queryQuestions({
    int? subjectId, String? mark, String? errorReason, int? kpId,
    String? fromDate, String? toDate, bool onlyUnmastered = false,
  }) => _db.getQuestions(
        subjectId: subjectId, mark: mark, errorReason: errorReason,
        kpId: kpId, fromDate: fromDate, toDate: toDate,
        onlyUnmastered: onlyUnmastered,
      );

  Future<List<QuestionMatch>> similar(String stem) async {
    final tags = <String>[];
    for (final q in questions) {
      if (q.stem == stem) { tags.addAll(q.kps.map((k) => k.name)); break; }
    }
    return _qb.similar(tags, excludeStem: stem);
  }

  // ---------- 复习 ----------
  Future<void> completeReview(ReviewRecord r, int selfScore) async {
    await _db.completeReview(r, selfScore);
    await loadAll();
  }

  // ---------- 统计（MVP 简单版） ----------
  Map<String, dynamic> statsFor(int subjectId) {
    final qs = questions.where((q) => q.subjectId == subjectId).toList();
    final total = qs.length;
    final wrong = qs.where((q) => q.mark == QuestionMark.wrong).length;
    final mastered = qs.where((q) => q.mastery >= 0.6).length;
    final reasonCounts = <String, int>{
      'calc': 0, 'concept': 0, 'reading': 0, 'clueless': 0, 'none': 0,
    };
    for (final q in qs) {
      final key = q.errorReason?.dbValue ?? 'none';
      reasonCounts[key] = (reasonCounts[key] ?? 0) + 1;
    }
    final kpMastery = <String, double>{};
    for (final q in qs) {
      for (final kp in q.kps) {
        final old = kpMastery[kp.name] ?? 0.0;
        kpMastery[kp.name] = (old + q.mastery) / 2;
      }
    }
    return {
      'total': total,
      'wrong': wrong,
      'mastered': mastered,
      'accuracy': total == 0 ? 0.0 : mastered / total,
      'reasonCounts': reasonCounts,
      'kpMastery': kpMastery,
    };
  }
}
EOF_KIDS_LEARN

w lib/screens/home_screen.dart <<'EOF_KIDS_LEARN'
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'scan_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('小学习题宝')),
      body: state.loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: state.loadAll,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _buildStreakCard(context, state),
                  const SizedBox(height: 20),
                  const Text('我的科目',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 12),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 1.0,
                    ),
                    itemCount: state.subjects.length + 1,
                    itemBuilder: (ctx, i) {
                      if (i == state.subjects.length) return _buildAddTile(ctx, state);
                      return _buildSubjectTile(ctx, state, state.subjects[i]);
                    },
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildStreakCard(BuildContext context, AppState state) {
    final due = state.dueReviews.length;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.accentGreenSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.auto_stories, size: 40, color: AppTheme.accentGreen),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('今日学习打卡',
                    style: TextStyle(fontSize: 14, color: AppTheme.textMuted)),
                const SizedBox(height: 4),
                Text('有 $due 道题待复习',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () => _gotoReview(context),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accentGreen, foregroundColor: Colors.white),
            child: const Text('去复习'),
          ),
        ],
      ),
    );
  }

  void _gotoReview(BuildContext context) {
    // 切到错题本.Tab（这里通过通知父级切换，MVP 用简单 snackbar 提示）
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请切换到底部「错题本」查看待复习题目')));
  }

  Widget _buildSubjectTile(BuildContext context, AppState state, Subject s) {
    final color = AppTheme.fromHex(s.color);
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ScanScreen(preselectedSubjectId: s.id),
      )),
      onLongPress: () => _showSubjectMenu(context, state, s),
      child: Card(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(s.icon, style: const TextStyle(fontSize: 36)),
            const SizedBox(height: 8),
            Text(s.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
            const SizedBox(height: 4),
            Text('${state.questions.where((q) => q.subjectId == s.id).length} 题',
                style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
          ],
        ),
      ),
    );
  }

  Widget _buildAddTile(BuildContext context, AppState state) {
    return GestureDetector(
      onTap: () => _showAddDialog(context, state),
      child: Card(
        color: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.textMuted, width: 1.5),
              ),
              child: const Icon(Icons.add, color: AppTheme.textMuted, size: 24),
            ),
            const SizedBox(height: 8),
            const Text('自定义科目',
                style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
          ],
        ),
      ),
    );
  }

  void _showAddDialog(BuildContext context, AppState state) {
    final nameCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新增科目'),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: '如：科学'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              state.addSubject(name);
              Navigator.pop(ctx);
            },
            child: const Text('添加'),
          ),
        ],
      ),
    );
  }

  void _showSubjectMenu(BuildContext context, AppState state, Subject s) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit),
              title: Text('重命名「${s.name}」'),
              onTap: () {
                Navigator.pop(ctx);
                _showRenameDialog(context, state, s);
              },
            ),
            if (s.isPreset == 0)
              ListTile(
                leading: const Icon(Icons.delete, color: AppTheme.accentCoral),
                title: const Text('删除科目', style: TextStyle(color: AppTheme.accentCoral)),
                onTap: () {
                  Navigator.pop(ctx);
                  state.deleteSubject(s.id!);
                },
              )
            else
              const ListTile(
                leading: Icon(Icons.lock_outline),
                title: Text('预置科目不可删除'),
              ),
          ],
        ),
      ),
    );
  }

  void _showRenameDialog(BuildContext context, AppState state, Subject s) {
    final ctrl = TextEditingController(text: s.name);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名科目'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () {
              final name = ctrl.text.trim();
              if (name.isEmpty) return;
              state.updateSubject(Subject(
                id: s.id, name: name, icon: s.icon, color: s.color,
                isPreset: s.isPreset, sortOrder: s.sortOrder, createdAt: s.createdAt,
              ));
              Navigator.pop(ctx);
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }
}
EOF_KIDS_LEARN

w lib/screens/scan_screen.dart <<'EOF_KIDS_LEARN'
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';

class ScanScreen extends StatefulWidget {
  final int? preselectedSubjectId;
  const ScanScreen({super.key, this.preselectedSubjectId});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final ImagePicker _picker = ImagePicker();
  String? _imagePath;
  Question? _draft;
  bool _processing = false;
  int? _subjectId;
  final _stemCtrl = TextEditingController();
  final _answerCtrl = TextEditingController();
  final _analysisCtrl = TextEditingController();
  QuestionMark _mark = QuestionMark.wrong;
  ErrorReason? _reason;

  @override
  void initState() {
    super.initState();
    _subjectId = widget.preselectedSubjectId;
  }

  @override
  void dispose() {
    _stemCtrl.dispose();
    _answerCtrl.dispose();
    _analysisCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final x = await _picker.pickImage(source: source, imageQuality: 80);
      if (x == null) return;
      setState(() {
        _imagePath = x.path;
        _draft = null;
      });
      await _recognize(x.path);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('选图失败：$e')));
    }
  }

  Future<void> _recognize(String path) async {
    final state = context.read<AppState>();
    if (_subjectId == null) {
      if (state.subjects.isEmpty) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('请先到首页添加科目')));
        return;
      }
      _subjectId = state.subjects.first.id;
    }
    setState(() => _processing = true);
    try {
      final q = await state.scanToQuestion(path, _subjectId!);
      setState(() {
        _draft = q;
        _stemCtrl.text = q.stem;
        _answerCtrl.text = q.answer;
        _analysisCtrl.text = q.analysis;
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('识别失败：$e')));
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  void _showSourceSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('拍照'),
              onTap: () { Navigator.pop(ctx); _pickImage(ImageSource.camera); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('从相册选择'),
              onTap: () { Navigator.pop(ctx); _pickImage(ImageSource.gallery); },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final stem = _stemCtrl.text.trim();
    if (stem.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('题干不能为空')));
      return;
    }
    final state = context.read<AppState>();
    final q = Question(
      subjectId: _subjectId!,
      stem: stem,
      answer: _answerCtrl.text.trim(),
      analysis: _analysisCtrl.text.trim(),
      imagePath: _imagePath,
      mark: _mark,
      errorReason: _reason,
      source: 'ocr_manual',
      createdAt: DateTime.now().toIso8601String(),
      kpIds: _draft?.kpIds ?? const [],
    );
    await state.saveQuestion(q);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已入库到错题本')));
      setState(() {
        _draft = null;
        _imagePath = null;
        _stemCtrl.clear();
        _answerCtrl.clear();
        _analysisCtrl.clear();
        _reason = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('拍照扫描录题')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildSubjectSelector(state),
          const SizedBox(height: 12),
          _buildImageArea(),
          const SizedBox(height: 16),
          if (_processing)
            const Center(
              padding: EdgeInsets.all(24),
              child: Column(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('正在识别题目…', style: TextStyle(color: AppTheme.textMuted)),
                ],
              ),
            )
          else if (_draft != null) _buildEditor(),
          if (_draft != null) const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildSubjectSelector(AppState state) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x1A000000)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: _subjectId,
          hint: const Text('选择科目'),
          isExpanded: true,
          items: state.subjects.map((s) => DropdownMenuItem<int>(
            value: s.id!,
            child: Text('${s.icon} ${s.name}'),
          )).toList(),
          onChanged: (v) => setState(() => _subjectId = v),
        ),
      ),
    );
  }

  Widget _buildImageArea() {
    return GestureDetector(
      onTap: _showSourceSheet,
      child: Container(
        height: 180,
        decoration: BoxDecoration(
          color: _imagePath == null ? AppTheme.primarySoft : AppTheme.bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.primary, width: 1.5),
        ),
        child: _imagePath == null
            ? const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_a_photo, size: 48, color: AppTheme.primary),
                  SizedBox(height: 12),
                  Text('点击拍照或选图', style: TextStyle(fontSize: 15, color: AppTheme.primary)),
                ],
              )
            : ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.file(File(_imagePath!), fit: BoxFit.contain),
              ),
      ),
    );
  }

  Widget _buildEditor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('识别结果（可二次编辑）',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
        const SizedBox(height: 10),
        TextField(
          controller: _stemCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: '题干（含公式）',
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _answerCtrl,
          decoration: const InputDecoration(labelText: '答案', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _analysisCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: '解析', border: OutlineInputBorder(), alignLabelWithHint: true),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            _buildTag(_draft!.kps.map((k) => k.name).toList()),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Text('标记：', style: TextStyle(color: AppTheme.textMuted)),
            _markChip(QuestionMark.wrong, AppTheme.accentCoralSoft, AppTheme.accentCoral),
            const SizedBox(width: 6),
            _markChip(QuestionMark.good, AppTheme.primarySoft, AppTheme.primary),
            const SizedBox(width: 6),
            _markChip(QuestionMark.review, AppTheme.accentGreenSoft, AppTheme.accentGreen),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: ErrorReason.values
              .map((r) => ChoiceChip(
                    label: Text(r.label),
                    selected: _reason == r,
                    onSelected: (v) => setState(() => _reason = v ? r : null),
                  ))
              .toList(),
        ),
        const SizedBox(height: 20),
        ElevatedButton.icon(
          onPressed: _save,
          icon: const Icon(Icons.save),
          label: const Text('确认入库'),
        ),
      ],
    );
  }

  Widget _buildTag(List<String> tags) {
    if (tags.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      children: tags.map((t) => Chip(
        label: Text(t, style: const TextStyle(fontSize: 12)),
        backgroundColor: AppTheme.primarySoft,
      )).toList(),
    );
  }

  Widget _markChip(QuestionMark m, Color bg, Color fg) {
    return ChoiceChip(
      label: Text(m.label, style: TextStyle(fontSize: 12, color: _mark == m ? Colors.white : fg)),
      selected: _mark == m,
      selectedColor: fg,
      backgroundColor: bg,
      onSelected: (v) => setState(() => _mark = m),
    );
  }
}
EOF_KIDS_LEARN

w lib/screens/wrong_book_screen.dart <<'EOF_KIDS_LEARN'
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';

class WrongBookScreen extends StatefulWidget {
  const WrongBookScreen({super.key});

  @override
  State<WrongBookScreen> createState() => _WrongBookScreenState();
}

class _WrongBookScreenState extends State<WrongBookScreen> {
  int? _subjectId;
  String? _mark;
  ErrorReason? _reason;
  bool _onlyUnmastered = false;
  String _orderBy = 'created_at DESC';
  List<Question> _list = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final state = context.read<AppState>();
    final rows = await state.queryQuestions(
      subjectId: _subjectId,
      mark: _mark,
      errorReason: _reason?.dbValue,
      onlyUnmastered: _onlyUnmastered,
    );
    // 本地排序（orderBy 受控）
    if (_orderBy == 'mastery ASC') {
      rows.sort((a, b) => a.mastery.compareTo(b.mastery));
    } else if (_orderBy == 'mastery DESC') {
      rows.sort((a, b) => b.mastery.compareTo(a.mastery));
    }
    if (mounted) setState(() { _list = rows; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('错题本'),
        actions: [
          IconButton(icon: const Icon(Icons.filter_list), onPressed: _showFilterSheet),
        ],
      ),
      body: Column(
        children: [
          _buildDueBanner(state),
          _buildFilterChips(state),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _list.isEmpty
                    ? const Center(
                        child: Text('没有符合条件的题目',
                            style: TextStyle(color: AppTheme.textMuted)))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        itemCount: _list.length,
                        itemBuilder: (ctx, i) => _buildQuestionCard(_list[i]),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildDueBanner(AppState state) {
    final due = state.dueReviews.length;
    if (due == 0) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.accentCoralSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.notifications_active, color: AppTheme.accentCoral),
          const SizedBox(width: 12),
          Expanded(child: Text('有 $due 道题到了复习时间',
              style: const TextStyle(color: AppTheme.accentCoral))),
          TextButton(onPressed: _showDueSheet, child: const Text('查看')),
        ],
      ),
    );
  }

  Widget _buildFilterChips(AppState state) {
    final subjectName = _subjectId == null
        ? '全部科目'
        : state.subjects.firstWhere((s) => s.id == _subjectId,
            orElse: () => Subject(name: '?', createdAt: '')).name;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            FilterChip(
              label: Text(subjectName),
              selected: _subjectId != null,
              onSelected: (_) => _showFilterSheet(),
            ),
            const SizedBox(width: 8),
            FilterChip(
              label: Text(_reason?.label ?? '全部原因'),
              selected: _reason != null,
              onSelected: (_) => _showFilterSheet(),
            ),
            const SizedBox(width: 8),
            FilterChip(
              label: Text(_mark == null ? '全部标记' : QuestionMarkX.fromDb(_mark!).label),
              selected: _mark != null,
              onSelected: (_) => _showFilterSheet(),
            ),
            const SizedBox(width: 8),
            FilterChip(
              label: const Text('仅未掌握'),
              selected: _onlyUnmastered,
              onSelected: (v) { setState(() => _onlyUnmastered = v); _load(); },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuestionCard(Question q) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: q.mark == QuestionMark.wrong
                        ? AppTheme.accentCoralSoft : AppTheme.primarySoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(q.mark.label,
                      style: TextStyle(fontSize: 11, color: q.mark == QuestionMark.wrong
                          ? AppTheme.accentCoral : AppTheme.primary)),
                ),
                if (q.errorReason != null) ...[
                  const SizedBox(width: 8),
                  Text(q.errorReason!.label,
                      style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                ],
                const Spacer(),
                Text('掌握度 ${(q.mastery * 100).round()}%',
                    style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
              ],
            ),
            const SizedBox(height: 10),
            Text(q.stem, maxLines: 3, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, height: 1.5)),
            if (q.kps.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 6, children: q.kps.map((k) => Chip(
                label: Text(k.name, style: const TextStyle(fontSize: 11)),
                visualDensity: VisualDensity.compact,
              )).toList()),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () => _showDetail(q),
                  icon: const Icon(Icons.replay, size: 16),
                  label: const Text('重做'),
                ),
                TextButton.icon(
                  onPressed: () => _deleteQuestion(q),
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text('删除'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showDetail(Question q) {
    final answerVisible = ValueNotifier<bool>(false);
    final scoreCtrl = TextEditingController(text: '80');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20,
            MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('重做练习', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
              const SizedBox(height: 12),
              Text(q.stem, style: const TextStyle(fontSize: 14, height: 1.6)),
              const SizedBox(height: 16),
              Container(
                height: 80,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTheme.bg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0x1A000000)),
                ),
                child: const Text('在此作答（纸上或心算）',
                    style: TextStyle(color: AppTheme.textMuted)),
              ),
              const SizedBox(height: 12),
              ValueListenableBuilder<bool>(
                valueListenable: answerVisible,
                builder: (_, visible, __) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => answerVisible.value = !visible,
                      icon: Icon(visible ? Icons.visibility_off : Icons.visibility),
                      label: Text(visible ? '隐藏答案' : '对答案'),
                    ),
                    if (visible) ...[
                      const SizedBox(height: 10),
                      Text('答案：${q.answer.isEmpty ? '（未录入）' : q.answer}',
                          style: const TextStyle(fontSize: 14)),
                      const SizedBox(height: 6),
                      Text('解析：${q.analysis.isEmpty ? '（无）' : q.analysis}',
                          style: const TextStyle(fontSize: 13, color: AppTheme.textMuted)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: scoreCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: '自评分（0-100）', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () async {
                  final score = int.tryParse(scoreCtrl.text) ?? 0;
                  final state = context.read<AppState>();
                  // 找到该题对应的最新未完成复习记录
                  final rec = state.dueReviews.firstWhere(
                    (r) => r.questionId == q.id,
                    orElse: () => ReviewRecord(questionId: q.id!),
                  );
                  await state.completeReview(rec, score.clamp(0, 100).toInt());
                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                },
                child: const Text('完成本次复习'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDueSheet() {
    final state = context.read<AppState>();
    showModalBottomSheet(
      context: context,
      builder: (ctx) => ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: state.dueReviews.length,
        itemBuilder: (_, i) {
          final r = state.dueReviews[i];
          final q = state.questions.firstWhere(
            (x) => x.id == r.questionId,
            orElse: () => Question(subjectId: 0, stem: '（题目已删除）', createdAt: ''),
          );
          return ListTile(
            title: Text(q.stem, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('第 ${r.reviewStage} 轮复习'),
            onTap: () { Navigator.pop(ctx); _showDetail(q); },
          );
        },
      ),
    );
  }

  Future<void> _deleteQuestion(Question q) async {
    final state = context.read<AppState>();
    await state.deleteQuestion(q.id!);
    _load();
  }

  void _showFilterSheet() {
    final state = context.read<AppState>();
    showModalBottomSheet(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('筛选', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
              const SizedBox(height: 12),
              const Text('科目', style: TextStyle(color: AppTheme.textMuted)),
              Wrap(spacing: 8, children: [
                ChoiceChip(label: const Text('全部'), selected: _subjectId == null,
                    onSelected: (_) => setS(() => _subjectId = null)),
                ...state.subjects.map((s) => ChoiceChip(
                  label: Text(s.name), selected: _subjectId == s.id,
                  onSelected: (_) => setS(() => _subjectId = s.id),
                )),
              ]),
              const SizedBox(height: 16),
              const Text('错误原因', style: TextStyle(color: AppTheme.textMuted)),
              Wrap(spacing: 8, children: [
                ChoiceChip(label: const Text('全部'), selected: _reason == null,
                    onSelected: (_) => setS(() => _reason = null)),
                ...ErrorReason.values.map((r) => ChoiceChip(
                  label: Text(r.label), selected: _reason == r,
                  onSelected: (_) => setS(() => _reason = r),
                )),
              ]),
              const SizedBox(height: 16),
              const Text('标记', style: TextStyle(color: AppTheme.textMuted)),
              Wrap(spacing: 8, children: [
                ChoiceChip(label: const Text('全部'), selected: _mark == null,
                    onSelected: (_) => setS(() => _mark = null)),
                ...QuestionMark.values.map((m) => ChoiceChip(
                  label: Text(m.label), selected: _mark == m.dbValue,
                  onSelected: (_) => setS(() => _mark = m.dbValue),
                )),
              ]),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
                  ElevatedButton(
                    onPressed: () { Navigator.pop(ctx); _load(); },
                    child: const Text('应用'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
EOF_KIDS_LEARN

w lib/screens/stats_screen.dart <<'EOF_KIDS_LEARN'
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('学情画像')),
      body: state.subjects.isEmpty
          ? const Center(child: Text('请先添加科目', style: TextStyle(color: AppTheme.textMuted)))
          : DefaultTabController(
              length: state.subjects.length,
              child: Column(
                children: [
                  TabBar(
                    isScrollable: true,
                    tabs: state.subjects
                        .map((s) => Tab(text: '${s.icon} ${s.name}'))
                        .toList(),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: state.subjects
                          .map((s) => _SubjectStats(subject: s))
                          .toList(),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _SubjectStats extends StatelessWidget {
  final Subject subject;
  const _SubjectStats({required this.subject});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.statsFor(subject.id!);
    final total = s['total'] as int;
    final accuracy = s['accuracy'] as double;
    final reasonCounts = s['reasonCounts'] as Map<String, int>;
    final kpMastery = s['kpMastery'] as Map<String, double>;

    if (total == 0) {
      return const Center(
        child: Text('该科目还没有题目，去扫描录题吧',
            style: TextStyle(color: AppTheme.textMuted)),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildMetricCards(total, s['wrong'] as int, s['mastered'] as int, accuracy),
        const SizedBox(height: 20),
        _buildPieChart(reasonCounts),
        const SizedBox(height: 20),
        _buildKpBars(kpMastery),
        const SizedBox(height: 20),
        _buildSuggestions(reasonCounts, kpMastery),
      ],
    );
  }

  Widget _buildMetricCards(int total, int wrong, int mastered, double accuracy) {
    return Row(
      children: [
        _metric('总题数', '$total'),
        const SizedBox(width: 10),
        _metric('待攻克', '$wrong'),
        const SizedBox(width: 10),
        _metric('掌握率', '${(accuracy * 100).round()}%'),
      ],
    );
  }

  Widget _metric(String label, String value) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: const Border.fromBorderSide(BorderSide(color: Color(0x1A000000))),
          ),
          child: Column(
            children: [
              Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
              const SizedBox(height: 6),
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w500)),
            ],
          ),
        ),
      );

  Widget _buildPieChart(Map<String, int> counts) {
    final entries = [
      ('计算失误', counts['calc'] ?? 0, AppTheme.accentCoral),
      ('概念不清', counts['concept'] ?? 0, AppTheme.primary),
      ('审题偏差', counts['reading'] ?? 0, const Color(0xFFBA7517)),
      ('完全不会', counts['clueless'] ?? 0, const Color(0xFF5F5E5A)),
    ].where((e) => e.$2 > 0).toList();

    if (entries.isEmpty) return const SizedBox.shrink();
    final total = entries.fold<int>(0, (sum, e) => sum + e.$2);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('错误类型分布',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
            const SizedBox(height: 12),
            SizedBox(
              height: 160,
              child: PieChart(PieChartData(
                sections: entries.map((e) => PieChartSectionData(
                  value: e.$2.toDouble(),
                  color: e.$3,
                  title: '${(e.$2 / total * 100).round()}%',
                  titleStyle: const TextStyle(fontSize: 11, color: Colors.white),
                  radius: 55,
                )).toList(),
              )),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 12, children: entries.map((e) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 10, height: 10, color: e.$3),
                const SizedBox(width: 4),
                Text(e.$1, style: const TextStyle(fontSize: 11)),
              ],
            )).toList()),
          ],
        ),
      ),
    );
  }

  Widget _buildKpBars(Map<String, double> kpMastery) {
    if (kpMastery.isEmpty) return const SizedBox.shrink();
    final sorted = kpMastery.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final weakest = sorted.take(5).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('知识点掌握度（薄弱优先）',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
            const SizedBox(height: 12),
            ...weakest.map((e) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(e.key, style: const TextStyle(fontSize: 12)),
                      Text('${(e.value * 100).round()}%',
                          style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: e.value,
                    backgroundColor: AppTheme.primarySoft,
                    color: e.value < 0.6 ? AppTheme.accentCoral : AppTheme.accentGreen,
                    minHeight: 8,
                  ),
                ],
              ),
            )),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestions(Map<String, int> counts, Map<String, double> kpMastery) {
    final suggestions = <String>[];
    final weakest = kpMastery.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
    if (weakest.isNotEmpty) {
      suggestions.add('优先复习「${weakest.first.key}」，当前掌握度仅 ${(weakest.first.value * 100).round()}%。');
    }
    final maxReason = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
    if (maxReason.value > 0) {
      final label = switch (maxReason.key) {
        'calc' => '计算失误',
        'concept' => '概念不清',
        'reading' => '审题偏差',
        'clueless' => '完全不会',
        _ => '其他',
      };
      suggestions.add('错误集中在「$label」，建议针对性专项练习。');
    }
    suggestions.add('坚持按 1/3/7/15 天间隔复习，稳固长期记忆。');

    return Card(
      color: AppTheme.accentGreenSoft,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('学习建议',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500,
                    color: AppTheme.accentGreen)),
            const SizedBox(height: 10),
            ...suggestions.map((s) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('• ', style: TextStyle(color: AppTheme.accentGreen)),
                  Expanded(child: Text(s,
                      style: const TextStyle(fontSize: 13, color: AppTheme.textMain))),
                ],
              ),
            )),
          ],
        ),
      ),
    );
  }
}
EOF_KIDS_LEARN

w lib/screens/profile_screen.dart <<'EOF_KIDS_LEARN'
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';

/// 我的页：设置入口 + 家长/孩子视角切换占位 + 数据说明。
/// API Key 不落前端明文，此处仅展示配置状态，真实值走后端中转。
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildHeader(context),
          const SizedBox(height: 20),
          _buildSection('视角'),
          _tile(Icons.child_care, '孩子视角', '录题、复习、重做', () {
            _toast(context, '当前即孩子视角');
          }),
          _tile(Icons.family_restroom, '家长视角', '查看画像、导出报告（第二阶段）', () {
            _toast(context, '家长视角将在第二阶段开放');
          }),
          const SizedBox(height: 8),
          _buildSection('数据与接口'),
          _tile(Icons.cloud_queue, '接口配置', 'OCR / 题库 key 走后端中转，不存本地', () {
            _toast(context, 'MVP 使用内置模拟识别，无需配置');
          }),
          _tile(Icons.storage, '本地数据', '题目 ${state.questions.length} 道 · 科目 ${state.subjects.length} 门', () {
            _toast(context, '数据存储于本机 SQLite');
          }),
          _tile(Icons.backup, '备份与同步', '预留云同步接口（第二阶段）', () {
            _toast(context, '云同步将在后续版本开放');
          }),
          const SizedBox(height: 8),
          _buildSection('关于'),
          _tile(Icons.info_outline, '版本', 'v1.0.0 (MVP)', null),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.primarySoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Row(
        children: [
          CircleAvatar(
            radius: 32,
            backgroundColor: AppTheme.primary,
            child: Icon(Icons.school, color: Colors.white, size: 32),
          ),
          SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('小学习题宝', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
              SizedBox(height: 4),
              Text('拍照录题 · 自动归类 · 错题本 · 学情画像',
                  style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSection(String title) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(title, style: const TextStyle(fontSize: 13, color: AppTheme.textMuted)),
      );

  Widget _tile(IconData icon, String title, String subtitle, VoidCallback? onTap) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon, color: AppTheme.primary),
        title: Text(title, style: const TextStyle(fontSize: 14)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 11)),
        trailing: onTap == null ? null : const Icon(Icons.chevron_right, size: 18),
        onTap: onTap,
      ),
    );
  }

  void _toast(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}
EOF_KIDS_LEARN

echo "==> 源码文件已写入 $ROOT"
find "$ROOT" -type f | sort

if [ "$BUILD_APK" = "1" ]; then
  echo "==> 开始构建 APK"
  cd "$ROOT"
  if ! command -v flutter >/dev/null 2>&1; then
    echo "ERROR: 未找到 flutter 命令，请先安装 Flutter SDK 并加入 PATH" >&2
    exit 1
  fi
  if [ ! -d android ]; then
    flutter create --org com.kidslearn --platforms=android .
  fi
  MANIFEST="android/app/src/main/AndroidManifest.xml"
  GRADLE="android/app/build.gradle"
  if ! grep -q "android.permission.CAMERA" "$MANIFEST"; then
    sed -i 's#</manifest>#    <uses-permission android:name="android.permission.CAMERA"/>\n    <uses-permission android:name="android.permission.READ_MEDIA_IMAGES"/>\n    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>\n</manifest>#' "$MANIFEST"
  fi
  if [ -f "$GRADLE" ]; then
    sed -i -E 's/minSdkVersion [0-9]+/minSdkVersion 21/; s/minSdkVersion = [0-9]+/minSdkVersion = 21/' "$GRADLE"
  fi
  flutter pub get
  flutter analyze || echo "WARN: analyze 有告警，继续构建以收集完整信息"
  flutter build apk --release
  APK="build/app/outputs/flutter-apk/app-release.apk"
  if [ -f "$APK" ]; then
    echo "SUCCESS: APK -> $(pwd)/$APK"
    ls -lh "$APK"
  else
    echo "ERROR: 未找到构建产物 $APK" >&2
    exit 1
  fi
else
  echo "==> BUILD_APK=0，仅生成工程，跳过构建"
fi
