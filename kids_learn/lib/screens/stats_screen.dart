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
