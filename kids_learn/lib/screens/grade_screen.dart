import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';

/// 年级管理：覆盖 1—12 年级，可为每个年级独立自定义科目。
class GradeScreen extends StatefulWidget {
  const GradeScreen({super.key});

  @override
  State<GradeScreen> createState() => _GradeScreenState();
}

class _GradeScreenState extends State<GradeScreen> {
  static const _icons = ['📚', '📖', '🔢', '🔤', '⚛️', '🧪', '🧬', '📜', '🏛️', '🌍', '🎨', '🎵', '💻'];
  static const _colors = [
    '#534AB7', '#D85A30', '#185FA5', '#0F6E56', '#BA7517',
    '#639922', '#993C1D', '#854F0B', '#1D9E75',
  ];

  int _selectedNumber = 1;

  @override
  void initState() {
    super.initState();
    final g = context.read<AppState>().currentGradeNumber;
    if (g != null) _selectedNumber = g;
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final grade = state.grades.firstWhere(
      (g) => g.number == _selectedNumber,
      orElse: () => state.grades.first,
    );
    final isCurrent = state.currentGradeNumber == grade.number;
    final gradeSubjects = state.allSubjects.where((s) => s.gradeId == grade.id).toList();
    final commonSubjects = state.allSubjects.where((s) => s.gradeId == null).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('年级与科目管理')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('选择年级（1—12 年级）',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
          const SizedBox(height: 10),
          for (final stage in const ['小学', '初中', '高中']) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(stage,
                  style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: state.grades
                  .where((g) => g.stage == stage)
                  .map((g) => ChoiceChip(
                        label: Text(g.name),
                        selected: g.number == _selectedNumber,
                        selectedColor: AppTheme.primarySoft,
                        onSelected: (_) => setState(() => _selectedNumber = g.number),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 12),
          ],
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.primarySoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${grade.name} · ${grade.stage}',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
                      const SizedBox(height: 4),
                      Text('专属科目 ${gradeSubjects.length} 门 · 通用科目 ${commonSubjects.length} 门',
                          style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                    ],
                  ),
                ),
                if (!isCurrent)
                  ElevatedButton(
                    onPressed: () async {
                      await state.selectGrade(grade.number);
                      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('已切换到${grade.name}')));
                    },
                    child: const Text('设为当前'),
                  )
                else
                  const Chip(
                    label: Text('当前年级'),
                    backgroundColor: AppTheme.accentGreenSoft,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              const Text('专属科目（仅本年级可见）',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _showAddSubject(context, state, grade.id!, grade.name),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('添加'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (gradeSubjects.isEmpty)
            const Card(
              child: ListTile(
                title: Text('还没有该年级专属科目',
                    style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
                subtitle: Text('点击右上角「添加」为此年级配置科目',
                    style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
              ),
            )
          else
            ...gradeSubjects.map((s) => _subjectTile(context, state, s)),
          const SizedBox(height: 20),
          Row(
            children: [
              const Text('通用科目（所有年级可见）',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _showAddSubject(context, state, null, '全部年级'),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('添加通用'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...commonSubjects.map((s) => _subjectTile(context, state, s)),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _subjectTile(BuildContext context, AppState state, Subject s) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppTheme.fromHex(s.color),
          child: Text(s.icon, style: const TextStyle(fontSize: 18)),
        ),
        title: Text(s.name, style: const TextStyle(fontSize: 14)),
        subtitle: Text(s.isPreset == 1 ? '预置通用科目' : (s.gradeId == null ? '自定义通用科目' : '年级专属科目'),
            style: const TextStyle(fontSize: 11)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: () => _showRename(context, state, s),
            ),
            if (s.isPreset == 0)
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 18, color: AppTheme.accentCoral),
                onPressed: () async {
                  await state.deleteSubject(s.id!);
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('已删除科目「${s.name}」及关联数据')));
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showAddSubject(BuildContext context, AppState state, int? gradeId, String scopeName) {
    final nameCtrl = TextEditingController();
    String icon = _icons[0];
    String color = _colors[0];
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
                Text('添加科目 · $scopeName',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: '科目名称', hintText: '如：科学、奥数', border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('图标', style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                Wrap(
                  spacing: 6,
                  children: _icons.map((e) => ChoiceChip(
                    label: Text(e, style: const TextStyle(fontSize: 20)),
                    selected: icon == e,
                    onSelected: (_) => setS(() => icon = e),
                  )).toList(),
                ),
                const SizedBox(height: 10),
                const Text('颜色', style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                Wrap(
                  spacing: 8,
                  children: _colors.map((c) => GestureDetector(
                    onTap: () => setS(() => color = c),
                    child: Container(
                      width: 30, height: 30,
                      decoration: BoxDecoration(
                        color: AppTheme.fromHex(c), shape: BoxShape.circle,
                        border: Border.all(
                          color: color == c ? AppTheme.textMain : Colors.transparent, width: 2),
                      ),
                    ),
                  )).toList(),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
                    ElevatedButton(
                      onPressed: () async {
                        final name = nameCtrl.text.trim();
                        if (name.isEmpty) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(content: Text('科目名称不能为空')));
                          return;
                        }
                        final duplicated = state.allSubjects.any((s) =>
                            s.name == name && s.gradeId == gradeId);
                        if (duplicated) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text('该范围已存在科目「$name」')));
                          return;
                        }
                        await state.addSubject(name, icon: icon, color: color,
                            gradeId: gradeId, useCurrentGrade: false);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: const Text('保存'),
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

  void _showRename(BuildContext context, AppState state, Subject s) {
    final ctrl = TextEditingController(text: s.name);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名科目'),
        content: TextField(controller: ctrl, autofocus: true,
            decoration: const InputDecoration(border: OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () async {
              final name = ctrl.text.trim();
              if (name.isEmpty) return;
              await state.updateSubject(Subject(
                id: s.id, name: name, icon: s.icon, color: s.color,
                isPreset: s.isPreset, sortOrder: s.sortOrder,
                gradeId: s.gradeId, createdAt: s.createdAt,
              ));
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }
}
