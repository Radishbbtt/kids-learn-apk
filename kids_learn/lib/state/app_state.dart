import 'package:flutter/foundation.dart';

import '../data/db_helper.dart';
import '../models/models.dart';
import '../services/export_service.dart';
import '../services/ocr_config.dart';
import '../services/providers.dart';

class AppState extends ChangeNotifier {
  final DbHelper _db = DbHelper();
  OcrProvider _ocr = ProviderFactory.ocr();
  final SimilarQuestionProvider _similarProvider = ProviderFactory.similar();

  OcrConfig ocrConfig = OcrConfig.defaultQuark();

  List<Grade> grades = [];
  int? currentGradeNumber;
  List<Subject> subjects = [];      // 当前年级可见（年级专属 + 通用）
  List<Subject> allSubjects = [];   // 全部年级科目
  List<Question> questions = [];
  List<KnowledgePoint> kps = [];
  List<ReviewRecord> dueReviews = [];
  bool loading = false;
  String? error;

  int? get currentGradeId {
    if (currentGradeNumber == null) return null;
    for (final g in grades) {
      if (g.number == currentGradeNumber) return g.id;
    }
    return null;
  }

  Grade? get currentGrade {
    if (currentGradeNumber == null) return null;
    for (final g in grades) {
      if (g.number == currentGradeNumber) return g;
    }
    return null;
  }

  Future<void> loadAll() async {
    _setLoading(true);
    try {
      grades = await _db.getGrades();
      final savedGrade = await _db.getConfig('current_grade');
      final parsed = int.tryParse(savedGrade ?? '');
      currentGradeNumber = (parsed != null && parsed >= 1 && parsed <= 12)
          ? parsed
          : (grades.isNotEmpty ? grades.first.number : 1);
      final cfgRaw = await _db.getConfig(OcrConfig.configKey);
      ocrConfig = cfgRaw == null
          ? OcrConfig.defaultQuark()
          : OcrConfig.fromJsonString(cfgRaw);
      _ocr = ProviderFactory.ocr(config: ocrConfig);

      allSubjects = await _db.getSubjects();
      subjects = await _db.getSubjects(gradeId: currentGradeId);
      questions = await _db.getQuestions();
      if (allSubjects.isNotEmpty) {
        kps = await _db.getKnowledgePoints(allSubjects.first.id!);
      }
      dueReviews = await _db.getDueReviews();
      error = null;
    } catch (e) {
      error = e.toString();
    } finally {
      _setLoading(false);
    }
  }

  void _setLoading(bool v) { loading = v; notifyListeners(); }

  // ---------- 年级与科目 ----------
  Future<void> selectGrade(int number) async {
    if (number < 1 || number > 12) throw ArgumentError.value(number, 'number', '年级须为 1..12');
    currentGradeNumber = number;
    await _db.setConfig('current_grade', '$number');
    subjects = await _db.getSubjects(gradeId: currentGradeId);
    notifyListeners();
  }

  Future<List<Subject>> gradeSubjects(int gradeId) => _db.getGradeSubjects(gradeId);

  /// gradeId 传 null 表示通用科目；省略时归属当前选中年级。
  Future<void> addSubject(
    String name, {
    String icon = '📚',
    String color = '#534AB7',
    int? gradeId,
    bool useCurrentGrade = true,
  }) async {
    final targetGrade = useCurrentGrade ? currentGradeId : gradeId;
    await _db.insertSubject(Subject(
      name: name, icon: icon, color: color,
      gradeId: targetGrade,
      createdAt: DateTime.now().toIso8601String(),
      sortOrder: subjects.length,
    ));
    await loadAll();
  }

  Future<void> updateSubject(Subject s) async { await _db.updateSubject(s); await loadAll(); }

  Future<void> deleteSubject(int id) async { await _db.deleteSubject(id); await loadAll(); }

  // ---------- OCR 接口配置 ----------
  Future<void> saveOcrConfig(OcrConfig cfg) async {
    final err = cfg.validate();
    if (err != null) throw ArgumentError(err);
    await _db.setConfig(OcrConfig.configKey, cfg.toJsonString());
    ocrConfig = cfg;
    _ocr = ProviderFactory.ocr(config: cfg);
    notifyListeners();
  }

  Future<void> resetOcrConfig() => saveOcrConfig(OcrConfig.defaultQuark());

  // ---------- 录题 ----------
  /// 真实链路：拍照 -> 夸克 OCR 识别 -> 结构化结果（供 UI 二次编辑）。
  /// 答案/解析/知识点不伪造，由用户核对补充或后续接入真实题库服务。
  Future<Question> scanToQuestion(String imagePath, int subjectId) async {
    final ocr = await _ocr.recognize(imagePath);
    return Question(
      subjectId: subjectId,
      stem: ocr.text,
      answer: '',
      analysis: ocr.latex.isNotEmpty ? '识别公式：${ocr.latex}' : '',
      imagePath: imagePath,
      mark: QuestionMark.wrong,
      source: 'ocr_manual',
      createdAt: DateTime.now().toIso8601String(),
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

  // ---------- 相似题生成并关联母题 ----------
  Future<List<Question>> generateSimilarQuestions(Question parent, int count) async {
    final parentId = parent.id;
    if (parentId == null) throw ArgumentError('请先保存母题再生成相似题');
    final items = await _similarProvider.generate(
      parent: parent,
      count: count,
      config: ocrConfig,
      kpTags: parent.kps.map((k) => k.name).toList(),
    );
    final kpIds = parent.kps.map((k) => k.id!).whereType<int>().toList();
    for (final item in items) {
      await _db.insertQuestion(Question(
        subjectId: parent.subjectId,
        stem: item.stem,
        answer: item.answer,
        analysis: item.analysis,
        mark: QuestionMark.wrong,
        source: item.source,
        parentQuestionId: parentId,
        createdAt: DateTime.now().toIso8601String(),
        kpIds: kpIds,
      ));
    }
    await loadAll();
    return _db.getSimilarQuestions(parentId);
  }

  Future<List<Question>> getSimilarQuestions(int parentId) =>
      _db.getSimilarQuestions(parentId);

  // ---------- 错题导出 ----------
  Future<ExportResult> exportQuestions({
    required List<Question> questions,
    required ExportFormat format,
    required ExportFilter filter,
    bool includeAnswers = true,
    String? directory,
  }) async {
    final subjectNames = <int, String>{
      for (final s in allSubjects) if (s.id != null) s.id!: s.name,
    };
    final gradeNames = <int, String>{
      for (final s in allSubjects)
        if (s.id != null)
          s.id!: s.gradeId == null
              ? '通用'
              : (grades.firstWhere(
                  (g) => g.id == s.gradeId,
                  orElse: () => Grade(number: 0, name: '', stage: '', createdAt: ''),
                ).name),
    };
    return ExportService.export(
      questions: questions,
      format: format,
      filter: filter,
      subjectNames: subjectNames,
      gradeNames: gradeNames,
      includeAnswers: includeAnswers,
      directory: directory,
    );
  }

  // ---------- 复习 ----------
  Future<void> completeReview(ReviewRecord r, int selfScore) async {
    await _db.completeReview(r, selfScore);
    await loadAll();
  }

  // ---------- 统计 ----------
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
