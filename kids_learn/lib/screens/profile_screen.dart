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
