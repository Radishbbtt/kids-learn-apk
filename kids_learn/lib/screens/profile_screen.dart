import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import 'grade_screen.dart';
import 'ocr_config_screen.dart';

/// 我的页：年级管理、真实 OCR 接口配置入口与本地数据说明。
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
          _tile(Icons.family_restroom, '家长视角', '查看画像、导出报告（规划中）', () {
            _toast(context, '家长视角将在后续版本开放');
          }),
          const SizedBox(height: 8),
          _buildSection('年级与接口'),
          _tile(Icons.school, '年级与科目管理',
              '当前：${state.currentGrade?.name ?? '未选择'} · 覆盖 1—12 年级，每年级可自定义科目', () {
            Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const GradeScreen(),
            ));
          }),
          _tile(Icons.cloud_queue, 'OCR 接口配置', state.ocrConfig.modeLabel, () {
            Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const OcrConfigScreen(),
            ));
          }),
          const SizedBox(height: 8),
          _buildSection('数据'),
          _tile(Icons.storage, '本地数据',
              '题目 ${state.questions.length} 道 · 当前年级科目 ${state.subjects.length} 门 · 总科目 ${state.allSubjects.length} 门',
              () {
            _toast(context, '数据存储于本机 SQLite（v2）');
          }),
          const SizedBox(height: 8),
          _buildSection('关于'),
          _tile(Icons.info_outline, '版本', 'v2.0.0', null),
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
