import 'dart:convert';
import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';

/// 导出时所依据的筛选条件快照，保证导出结果与当前列表严格一致。
class ExportFilter {
  final String? subjectName;
  final String? gradeName;
  final String? markLabel;
  final String? reasonLabel;
  final bool onlyUnmastered;
  final String orderBy;

  const ExportFilter({
    this.subjectName,
    this.gradeName,
    this.markLabel,
    this.reasonLabel,
    this.onlyUnmastered = false,
    this.orderBy = 'created_at DESC',
  });

  Map<String, dynamic> toJson() => {
        'subject': subjectName ?? '全部科目',
        'grade': gradeName ?? '全部年级',
        'mark': markLabel ?? '全部标记',
        'errorReason': reasonLabel ?? '全部原因',
        'onlyUnmastered': onlyUnmastered,
        'orderBy': orderBy,
      };

  String get summary => [
        '年级：${gradeName ?? '全部'}',
        '科目：${subjectName ?? '全部'}',
        '标记：${markLabel ?? '全部'}',
        '错误原因：${reasonLabel ?? '全部'}',
        if (onlyUnmastered) '仅未掌握',
        '排序：$orderBy',
      ].join(' · ');
}

class ExportResult {
  final String filePath;
  final String fileName;
  final int count;

  const ExportResult({
    required this.filePath,
    required this.fileName,
    required this.count,
  });
}

/// 错题列表文件导出：CSV（RFC4180 + UTF-8 BOM）、HTML 可打印卷、JSON 完整数据。
class ExportService {
  static const List<String> headers = [
    '序号', '科目', '年级', '题干', '答案', '解析', '标记', '错误原因',
    '掌握度(%)', '知识点', '来源', '母题ID', '录入时间',
  ];

  static String csvCell(String v) {
    final s = v.replaceAll('\r\n', '\n');
    if (s.contains(',') || s.contains('"') || s.contains('\n') || s.contains('\r')) {
      return '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }

  static String _row(List<String> cells) => cells.map(csvCell).join(',');

  static String _sourceLabel(String s) => switch (s) {
        'ocr_manual' => '拍照录题',
        'math_variant' => '数学变式相似题',
        'llm_similar' => '命题服务相似题',
        _ => s,
      };

  static String buildCsv(
    List<Question> questions, {
    Map<int, String> subjectNames = const {},
    Map<int, String> gradeNames = const {},
    bool includeAnswers = true,
  }) {
    final lines = <String>[_row(headers)];
    for (var i = 0; i < questions.length; i++) {
      final q = questions[i];
      lines.add(_row([
        '${i + 1}',
        subjectNames[q.subjectId] ?? '科目#${q.subjectId}',
        gradeNames[q.subjectId] ?? '',
        q.stem,
        includeAnswers ? q.answer : '',
        includeAnswers ? q.analysis : '',
        q.mark.label,
        q.errorReason?.label ?? '',
        '${(q.mastery * 100).round()}',
        q.kps.map((k) => k.name).join('、'),
        _sourceLabel(q.source),
        q.parentQuestionId?.toString() ?? '',
        q.createdAt,
      ]));
    }
    // UTF-8 BOM 确保 Excel/WPS 正确识别中文
    return '\uFEFF${lines.join('\r\n')}\r\n';
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');

  static String buildHtml(
    List<Question> questions,
    ExportFilter filter, {
    Map<int, String> subjectNames = const {},
    Map<int, String> gradeNames = const {},
    bool includeAnswers = true,
  }) {
    final now = DateTime.now().toString().substring(0, 19);
    final cards = questions.mapIndexed((i, q) {
      final tags = q.kps.isEmpty
          ? ''
          : '<div class="kps">${q.kps.map((k) => '<span>${_esc(k.name)}</span>').join('')}</div>';
      final ans = includeAnswers
          ? '<div class="ans"><b>答案：</b>${_esc(q.answer.isEmpty ? '（未录入）' : q.answer)}</div>'
              '<div class="ans"><b>解析：</b>${_esc(q.analysis.isEmpty ? '（无）' : q.analysis)}</div>'
          : '<div class="blank">作答区：________________________________________</div>';
      return '''
      <section class="q">
        <div class="meta">第 ${i + 1} 题 · ${_esc(subjectNames[q.subjectId] ?? '科目#${q.subjectId}')} · ${_esc(q.mark.label)}${q.errorReason == null ? '' : ' · ${_esc(q.errorReason!.label)}'} · 掌握度 ${(q.mastery * 100).round()}%</div>
        <div class="stem">${_esc(q.stem)}</div>
        $tags
        $ans
      </section>''';
    }).join('\n');
    return '''<!DOCTYPE html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>错题本导出 - $now</title>
<style>
body{font-family:-apple-system,"PingFang SC","Microsoft YaHei",sans-serif;background:#F7F5EF;color:#2C2C2A;margin:0;padding:24px}
header{background:#EEEDFE;padding:16px 20px;border-radius:12px;margin-bottom:20px}
h1{margin:0 0 8px;font-size:20px;color:#534AB7}
.filter{font-size:12px;color:#5F5E5A}
.q{background:#fff;border-radius:12px;padding:16px 20px;margin-bottom:12px;break-inside:avoid}
.meta{font-size:12px;color:#5F5E5A;margin-bottom:8px}
.stem{font-size:15px;line-height:1.7;white-space:pre-wrap}
.kps{margin:8px 0}.kps span{display:inline-block;background:#EEEDFE;color:#534AB7;font-size:11px;padding:2px 8px;border-radius:6px;margin-right:6px}
.ans{margin-top:8px;font-size:13px;color:#2C2C2A;line-height:1.6}
.blank{margin-top:20px;color:#999}
@media print{body{background:#fff;padding:0}header{background:#fff;border-bottom:1px solid #ddd}.q{border:1px solid #eee}}
</style></head><body>
<header><h1>小学习题宝 · 错题本（共 ${questions.length} 题）</h1>
<div class="filter">导出时间：$now<br>筛选条件：${_esc(filter.summary)}</div></header>
$cards
</body></html>''';
  }

  static String buildJson(
    List<Question> questions,
    ExportFilter filter, {
    Map<int, String> subjectNames = const {},
    Map<int, String> gradeNames = const {},
    bool includeAnswers = true,
  }) {
    final payload = {
      'app': '小学习题宝',
      'exportedAt': DateTime.now().toIso8601String(),
      'filter': filter.toJson(),
      'count': questions.length,
      'questions': questions.mapIndexed((i, q) => {
            return {
              'index': i + 1,
              'id': q.id,
              'subjectId': q.subjectId,
              'subject': subjectNames[q.subjectId],
              'grade': gradeNames[q.subjectId],
              'stem': q.stem,
              if (includeAnswers) 'answer': q.answer,
              if (includeAnswers) 'analysis': q.analysis,
              'mark': q.mark.dbValue,
              'markLabel': q.mark.label,
              'errorReason': q.errorReason?.dbValue,
              'mastery': q.mastery,
              'knowledgePoints': q.kps.map((k) => k.name).toList(),
              'source': q.source,
              'parentQuestionId': q.parentQuestionId,
              'createdAt': q.createdAt,
            };
          }).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static Future<String> _resolveDirectory(String? directory) async {
    if (directory != null) return directory;
    try {
      final ext = await getExternalStorageDirectory();
      if (ext != null) {
        final dl = Directory('${ext.path}/Download');
        if (!await dl.exists()) await dl.create(recursive: true);
        return dl.path;
      }
    } catch (_) {
      // 回退到临时目录并通过系统分享保存
    }
    return (await getTemporaryDirectory()).path;
  }

  static Future<ExportResult> export({
    required List<Question> questions,
    required ExportFormat format,
    required ExportFilter filter,
    Map<int, String> subjectNames = const {},
    Map<int, String> gradeNames = const {},
    bool includeAnswers = true,
    String? directory,
  }) async {
    final content = switch (format) {
      ExportFormat.csv => buildCsv(questions,
          subjectNames: subjectNames, gradeNames: gradeNames,
          includeAnswers: includeAnswers),
      ExportFormat.html => buildHtml(questions, filter,
          subjectNames: subjectNames, gradeNames: gradeNames,
          includeAnswers: includeAnswers),
      ExportFormat.json => buildJson(questions, filter,
          subjectNames: subjectNames, gradeNames: gradeNames,
          includeAnswers: includeAnswers),
    };
    final now = DateTime.now();
    final ts = '${now.year}${_2(now.month)}${_2(now.day)}_${_2(now.hour)}${_2(now.minute)}${_2(now.second)}';
    final fileName = '错题本_$ts.${format.ext}';
    final dir = await _resolveDirectory(directory);
    final file = File('$dir/$fileName');
    await file.writeAsString(content, encoding: utf8);
    return ExportResult(filePath: file.path, fileName: fileName, count: questions.length);
  }

  static Future<void> share(ExportResult result, ExportFormat format) async {
    await SharePlus.instance.share(ShareParams(
      files: [XFile(result.filePath)],
      subject: result.fileName,
      text: '小学习题宝错题导出：${result.count} 道题（${format.label}）',
    ));
  }

  static String _2(int v) => v.toString().padLeft(2, '0');
}

extension _Indexed<T> on Iterable<T> {
  Iterable<R> mapIndexed<R>(R Function(int, T) f) sync* {
    var i = 0;
    for (final e in this) {
      yield f(i++, e);
    }
  }
}
