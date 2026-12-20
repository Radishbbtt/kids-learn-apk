import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/providers.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'ocr_config_screen.dart';

class ScanScreen extends StatefulWidget {
  final int? preselectedSubjectId;
  const ScanScreen({super.key, this.preselectedSubjectId});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final ImagePicker _picker = ImagePicker();
  String? _imagePath;
  Question? _draft;
  bool _processing = false;
  int? _subjectId;
  final _stemCtrl = TextEditingController();
  final _answerCtrl = TextEditingController();
  final _analysisCtrl = TextEditingController();
  QuestionMark _mark = QuestionMark.wrong;
  ErrorReason? _reason;

  @override
  void initState() {
    super.initState();
    _subjectId = widget.preselectedSubjectId;
  }

  @override
  void dispose() {
    _stemCtrl.dispose();
    _answerCtrl.dispose();
    _analysisCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final x = await _picker.pickImage(source: source, imageQuality: 80);
      if (x == null) return;
      setState(() {
        _imagePath = x.path;
        _draft = null;
      });
      await _recognize(x.path);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('选图失败：$e')));
    }
  }

  Future<void> _recognize(String path) async {
    final state = context.read<AppState>();
    if (_subjectId == null) {
      if (state.subjects.isEmpty) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('请先到首页添加科目')));
        return;
      }
      _subjectId = state.subjects.first.id;
    }
    setState(() => _processing = true);
    try {
      final q = await state.scanToQuestion(path, _subjectId!);
      setState(() {
        _draft = q;
        _stemCtrl.text = q.stem;
        _answerCtrl.text = q.answer;
        _analysisCtrl.text = q.analysis;
      });
    } on ServiceException catch (e) {
      if (mounted) _showOcrError('[${e.code}] ${e.message}');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('识别失败：$e')));
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  void _showOcrError(String message) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('OCR 识别未成功'),
        content: SelectableText(message, style: const TextStyle(fontSize: 13, height: 1.6)),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const OcrConfigScreen(),
              ));
            },
            child: const Text('接口配置'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
        ],
      ),
    );
  }

  void _showSourceSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('拍照'),
              onTap: () { Navigator.pop(ctx); _pickImage(ImageSource.camera); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('从相册选择'),
              onTap: () { Navigator.pop(ctx); _pickImage(ImageSource.gallery); },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final stem = _stemCtrl.text.trim();
    if (stem.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('题干不能为空')));
      return;
    }
    final state = context.read<AppState>();
    final q = Question(
      subjectId: _subjectId!,
      stem: stem,
      answer: _answerCtrl.text.trim(),
      analysis: _analysisCtrl.text.trim(),
      imagePath: _imagePath,
      mark: _mark,
      errorReason: _reason,
      source: 'ocr_manual',
      createdAt: DateTime.now().toIso8601String(),
      kpIds: _draft?.kpIds ?? const [],
    );
    await state.saveQuestion(q);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已入库到错题本')));
      setState(() {
        _draft = null;
        _imagePath = null;
        _stemCtrl.clear();
        _answerCtrl.clear();
        _analysisCtrl.clear();
        _reason = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('拍照扫描录题')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildSubjectSelector(state),
          const SizedBox(height: 12),
          _buildImageArea(),
          const SizedBox(height: 16),
          if (_processing)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('正在识别题目…', style: TextStyle(color: AppTheme.textMuted)),
                  ],
                ),
              ),
            )
          else if (_draft != null) _buildEditor(),
          if (_draft != null) const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildSubjectSelector(AppState state) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x1A000000)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: _subjectId,
          hint: const Text('选择科目'),
          isExpanded: true,
          items: state.subjects.map((s) => DropdownMenuItem<int>(
            value: s.id!,
            child: Text('${s.icon} ${s.name}'),
          )).toList(),
          onChanged: (v) => setState(() => _subjectId = v),
        ),
      ),
    );
  }

  Widget _buildImageArea() {
    return GestureDetector(
      onTap: _showSourceSheet,
      child: Container(
        height: 180,
        decoration: BoxDecoration(
          color: _imagePath == null ? AppTheme.primarySoft : AppTheme.bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.primary, width: 1.5),
        ),
        child: _imagePath == null
            ? const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_a_photo, size: 48, color: AppTheme.primary),
                  SizedBox(height: 12),
                  Text('点击拍照或选图', style: TextStyle(fontSize: 15, color: AppTheme.primary)),
                ],
              )
            : ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.file(File(_imagePath!), fit: BoxFit.contain),
              ),
      ),
    );
  }

  Widget _buildEditor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('识别结果（可二次编辑）',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
        const SizedBox(height: 10),
        TextField(
          controller: _stemCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: '题干（含公式）',
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _answerCtrl,
          decoration: const InputDecoration(labelText: '答案', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _analysisCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: '解析', border: OutlineInputBorder(), alignLabelWithHint: true),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            _buildTag(_draft!.kps.map((k) => k.name).toList()),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Text('标记：', style: TextStyle(color: AppTheme.textMuted)),
            _markChip(QuestionMark.wrong, AppTheme.accentCoralSoft, AppTheme.accentCoral),
            const SizedBox(width: 6),
            _markChip(QuestionMark.good, AppTheme.primarySoft, AppTheme.primary),
            const SizedBox(width: 6),
            _markChip(QuestionMark.review, AppTheme.accentGreenSoft, AppTheme.accentGreen),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: ErrorReason.values
              .map((r) => ChoiceChip(
                    label: Text(r.label),
                    selected: _reason == r,
                    onSelected: (v) => setState(() => _reason = v ? r : null),
                  ))
              .toList(),
        ),
        const SizedBox(height: 20),
        ElevatedButton.icon(
          onPressed: _save,
          icon: const Icon(Icons.save),
          label: const Text('确认入库'),
        ),
      ],
    );
  }

  Widget _buildTag(List<String> tags) {
    if (tags.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      children: tags.map((t) => Chip(
        label: Text(t, style: const TextStyle(fontSize: 12)),
        backgroundColor: AppTheme.primarySoft,
      )).toList(),
    );
  }

  Widget _markChip(QuestionMark m, Color bg, Color fg) {
    return ChoiceChip(
      label: Text(m.label, style: TextStyle(fontSize: 12, color: _mark == m ? Colors.white : fg)),
      selected: _mark == m,
      selectedColor: fg,
      backgroundColor: bg,
      onSelected: (v) => setState(() => _mark = m),
    );
  }
}
