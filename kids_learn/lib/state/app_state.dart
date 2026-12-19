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
