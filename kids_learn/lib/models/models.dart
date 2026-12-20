// 数据模型：与数据库表一一对应（第二阶段新增 grades / app_config 与关联字段）。

/// 年级（1—12，覆盖小学一年级至高中三年级）。
class Grade {
  final int? id;
  final int number;       // 1..12
  final String name;      // 一年级..高三
  final String stage;     // 小学 / 初中 / 高中
  final String createdAt;

  Grade({
    this.id,
    required this.number,
    required this.name,
    required this.stage,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'number': number,
        'name': name,
        'stage': stage,
        'created_at': createdAt,
      };

  factory Grade.fromMap(Map<String, dynamic> m) => Grade(
        id: m['id'] as int?,
        number: m['number'] as int,
        name: m['name'] as String,
        stage: m['stage'] as String,
        createdAt: m['created_at'] as String,
      );

  /// 生成 1—12 年级标准数据。
  static List<Grade> presetGrades(String now) {
    const names = [
      '一年级', '二年级', '三年级', '四年级', '五年级', '六年级',
      '初一', '初二', '初三', '高一', '高二', '高三',
    ];
    return List.generate(12, (i) {
      final n = i + 1;
      return Grade(
        number: n,
        name: names[i],
        stage: n <= 6 ? '小学' : (n <= 9 ? '初中' : '高中'),
        createdAt: now,
      );
    });
  }
}

class Subject {
  final int? id;
  final String name;
  final String icon;      // emoji 或图标键
  final String color;     // 十六进制颜色字符串
  final int isPreset;     // 1=预置不可删
  final int sortOrder;
  final int? gradeId;     // NULL=通用科目（所有年级可见），非 NULL=该年级专属
  final String createdAt;

  Subject({
    this.id,
    required this.name,
    this.icon = '📚',
    this.color = '#534AB7',
    this.isPreset = 0,
    this.sortOrder = 0,
    this.gradeId,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'icon': icon,
        'color': color,
        'is_preset': isPreset,
        'sort_order': sortOrder,
        'grade_id': gradeId,
        'created_at': createdAt,
      };

  factory Subject.fromMap(Map<String, dynamic> m) => Subject(
        id: m['id'] as int?,
        name: m['name'] as String,
        icon: m['icon'] as String? ?? '📚',
        color: m['color'] as String? ?? '#534AB7',
        isPreset: (m['is_preset'] as int?) ?? 0,
        sortOrder: (m['sort_order'] as int?) ?? 0,
        gradeId: m['grade_id'] as int?,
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
  final int? parentQuestionId; // 相似题关联的母题 ID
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
    this.parentQuestionId,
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
        'parent_question_id': parentQuestionId,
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
        parentQuestionId: m['parent_question_id'] as int?,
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

/// 基于母题生成的相似题（真实求解或真实模型生成，禁止模拟数据）。
class SimilarQuestion {
  final String stem;
  final String answer;
  final String analysis;
  final String source; // math_variant / llm_similar

  SimilarQuestion({
    required this.stem,
    required this.answer,
    required this.analysis,
    required this.source,
  });
}

enum ExportFormat { csv, html, json }

extension ExportFormatX on ExportFormat {
  String get ext => switch (this) {
        ExportFormat.csv => 'csv',
        ExportFormat.html => 'html',
        ExportFormat.json => 'json',
      };
  String get label => switch (this) {
        ExportFormat.csv => 'CSV 表格（Excel/WPS）',
        ExportFormat.html => 'HTML 错题卷（可打印）',
        ExportFormat.json => 'JSON 完整数据',
      };
  String get mime => switch (this) {
        ExportFormat.csv => 'text/csv; charset=utf-8',
        ExportFormat.html => 'text/html; charset=utf-8',
        ExportFormat.json => 'application/json; charset=utf-8',
      };
}
