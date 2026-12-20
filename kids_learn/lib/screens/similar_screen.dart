import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/providers.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'ocr_config_screen.dart';

/// 基于错题母题生成指定数量的相似题，并自动关联到原错题。
class SimilarScreen extends StatefulWidget {
  final Question parent;
  const SimilarScreen({super.key, required this.parent});

  @override
  State<SimilarScreen> createState() => _SimilarScreenState();
}

class _SimilarScreenState extends State<SimilarScreen> {
  final TextEditingController _countCtrl = TextEditingController(text: '3');
  bool _loading = false;
  String? _error;
  List<Question> _linked = [];

  int get _count => int.tryParse(_countCtrl.text.trim()) ?? 0;

  @override
  void dispose() {
    _countCtrl.dispose();
    super.dispose();
  }

  void _setCount(int v) => setState(() => _countCtrl.text = '${v.clamp(1, 20)}');

  @override
  void initState() {
    super.initState();
    _refreshLinked();
  }

  Future<void> _refreshLinked() async {
    final id = widget.parent.id;
    if (id == null) return;
    final rows = await context.read<AppState>().getSimilarQuestions(id);
    if (mounted) setState(() => _linked = rows);
  }

  Future<void> _generate() async {
    if (_count < 1 || _count > 20) {
      setState(() => _error = '生成数量须为 1..20');
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final saved = await context.read<AppState>().generateSimilarQuestions(widget.parent, _count);
      await _refreshLinked();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('已生成并关联 ${saved.length} 道相似题到母题 #${widget.parent.id}')));
      }
    } on ServiceException catch (e) {
      if (mounted) setState(() => _error = '[${e.code}] ${e.message}');
    } catch (e) {
      if (mounted) setState(() => _error = '生成失败：$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final parent = widget.parent;
    return Scaffold(
      appBar: AppBar(title: const Text('生成相似题')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: AppTheme.primarySoft,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('错题母题',
                      style: TextStyle(fontSize: 12, color: AppTheme.primary)),
                  const SizedBox(height: 8),
                  Text(parent.stem, style: const TextStyle(fontSize: 15, height: 1.6)),
                  if (parent.answer.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('答案：${parent.answer}',
                        style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                  ],
                  if (parent.kps.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, children: parent.kps.map((k) => Chip(
                      label: Text(k.name, style: const TextStyle(fontSize: 11)),
                      visualDensity: VisualDensity.compact,
                    )).toList()),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('生成数量（1—20）',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
          const SizedBox(height: 10),
          Row(
            children: [
              IconButton.outlined(
                onPressed: () => _setCount((_count < 1 ? 1 : _count) - 1),
                icon: const Icon(Icons.remove),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 64,
                child: TextField(
                  controller: _countCtrl,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 12),
              IconButton.outlined(
                onPressed: () => _setCount(_count + 1),
                icon: const Icon(Icons.add),
              ),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: _loading ? null : _generate,
                icon: _loading
                    ? const SizedBox(width: 16, height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.auto_awesome),
                label: Text(_loading ? '生成中…' : '生成 $_count 道'),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.accentCoralSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_error!,
                      style: const TextStyle(fontSize: 13, color: AppTheme.accentCoral, height: 1.5)),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const OcrConfigScreen(),
                    )),
                    child: const Text('配置相似题生成服务'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Text('已关联相似题（${_linked.length}）',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
              const Spacer(),
              TextButton(onPressed: _refreshLinked, child: const Text('刷新')),
            ],
          ),
          const SizedBox(height: 8),
          if (_linked.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text('尚未生成相似题',
                    style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
              ),
            )
          else
            ..._linked.mapIndexed((i, q) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('相似题 ${i + 1}',
                            style: const TextStyle(fontSize: 12, color: AppTheme.primary)),
                        const SizedBox(width: 8),
                        Text(q.source == 'math_variant' ? '数学变式·精确求解' : '命题服务生成',
                            style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                        const Spacer(),
                        Text('关联母题 #${q.parentQuestionId}',
                            style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(q.stem, style: const TextStyle(fontSize: 14, height: 1.6)),
                    const SizedBox(height: 8),
                    Text('答案：${q.answer}', style: const TextStyle(fontSize: 12)),
                    Text('解析：${q.analysis}',
                        style: const TextStyle(fontSize: 12, color: AppTheme.textMuted, height: 1.5)),
                  ],
                ),
              ),
            )),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

extension _MapIndexed<T> on Iterable<T> {
  Iterable<R> mapIndexed<R>(R Function(int, T) f) sync* {
    var i = 0;
    for (final e in this) {
      yield f(i++, e);
    }
  }
}
