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
