import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/export_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'similar_screen.dart';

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
          IconButton(
            icon: const Icon(Icons.file_download_outlined),
            tooltip: '导出当前错题列表',
            onPressed: _list.isEmpty ? null : _showExportSheet,
          ),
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
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => SimilarScreen(parent: q),
                  )),
                  icon: const Icon(Icons.auto_awesome, size: 16),
                  label: const Text('相似题'),
                ),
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

  ExportFilter _currentFilter(AppState state) {
    final subjectName = _subjectId == null
        ? null
        : state.subjects.firstWhere((s) => s.id == _subjectId,
            orElse: () => Subject(name: '', createdAt: '')).name;
    return ExportFilter(
      gradeName: state.currentGrade?.name,
      subjectName: (subjectName == null || subjectName.isEmpty) ? null : subjectName,
      markLabel: _mark == null ? null : QuestionMarkX.fromDb(_mark!).label,
      reasonLabel: _reason?.label,
      onlyUnmastered: _onlyUnmastered,
      orderBy: _orderBy,
    );
  }

  void _showExportSheet() {
    final state = context.read<AppState>();
    final filter = _currentFilter(state);
    final rows = List<Question>.from(_list);
    ExportFormat format = ExportFormat.csv;
    bool includeAnswers = true;
    ExportResult? result;
    String? error;
    bool busy = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('导出当前错题列表',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                const SizedBox(height: 8),
                Text('共 ${rows.length} 道题 · ${filter.summary}',
                    style: const TextStyle(fontSize: 12, color: AppTheme.textMuted, height: 1.5)),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  children: ExportFormat.values.map((f) => ChoiceChip(
                    label: Text(f.label),
                    selected: format == f,
                    onSelected: (_) => setS(() { format = f; result = null; }),
                  )).toList(),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: includeAnswers,
                  title: const Text('包含答案与解析（关闭则生成空白练习卷）',
                      style: TextStyle(fontSize: 13)),
                  onChanged: (v) => setS(() => includeAnswers = v ?? true),
                ),
                const SizedBox(height: 8),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(error!, style: const TextStyle(
                        fontSize: 12, color: AppTheme.accentCoral)),
                  ),
                if (result != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.accentGreenSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('已生成：${result!.fileName}（${result!.count} 题）',
                            style: const TextStyle(fontSize: 12, color: AppTheme.accentGreen)),
                        const SizedBox(height: 4),
                        Text(result!.filePath,
                            style: const TextStyle(fontSize: 10, color: AppTheme.textMuted)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
                    if (result != null)
                      ElevatedButton.icon(
                        onPressed: () async {
                          try {
                            await ExportService.share(result!, format);
                          } catch (e) {
                            setS(() => error = '分享失败：$e');
                          }
                        },
                        icon: const Icon(Icons.share, size: 16),
                        label: const Text('分享/保存'),
                      )
                    else
                      ElevatedButton.icon(
                        onPressed: busy ? null : () async {
                          setS(() { busy = true; error = null; });
                          try {
                            final r = await state.exportQuestions(
                              questions: rows,
                              format: format,
                              filter: filter,
                              includeAnswers: includeAnswers,
                            );
                            setS(() { result = r; busy = false; });
                          } catch (e) {
                            setS(() { error = '导出失败：$e'; busy = false; });
                          }
                        },
                        icon: const Icon(Icons.save_alt, size: 16),
                        label: Text(busy ? '生成中…' : '导出文件'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
