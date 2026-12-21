import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:kids_learn/models/models.dart';
import 'package:kids_learn/services/export_service.dart';
import 'package:kids_learn/services/ocr_config.dart';
import 'package:kids_learn/services/providers.dart';
import 'package:kids_learn/services/sha3.dart';
import 'package:kids_learn/services/similar_engine.dart';

void main() {
  group('OCR 默认真实配置', () {
    test('默认配置指向夸克官方端点且无占位值、凭据非必填', () {
      final cfg = OcrConfig.defaultQuark();
      expect(cfg.endpoint, 'https://scan-business.quark.cn/vision');
      expect(cfg.serviceOption, 'ocr');
      expect(cfg.functionOption, 'RecognizeGeneralDocument');
      expect(cfg.signMethod, 'SHA3-256');
      expect(cfg.clientId, isNull);
      expect(cfg.clientSecret, isNull);
      expect(cfg.hasCredentials, isFalse);
      expect(cfg.validate(), isNull);
      expect(cfg.toJsonString(), isNot(contains('your-')));
      expect(cfg.toJsonString(), isNot(contains('placeholder')));
    });

    test('配置校验：凭据必须成对、地址必须为 http(s)', () {
      expect(OcrConfig(clientId: 'only-id').validate(), contains('同时填写'));
      expect(OcrConfig(endpoint: 'ftp://bad').validate(), contains('http(s)'));
      expect(OcrConfig(signMethod: 'MD5').validate(), contains('SHA3-256'));
      final custom = OcrConfig(clientId: 'id', clientSecret: 'secret',
          backendBaseUrl: 'http://10.0.2.2:8080');
      expect(custom.validate(), isNull);
      expect(custom.hasCredentials, isTrue);
      expect(custom.hasBackend, isTrue);
      expect(OcrConfig.fromJsonString(custom.toJsonString()).clientSecret, 'secret');
    });

    test('SHA3-256 符合 NIST FIPS 202 标准向量', () {
      // FIPS 202 官方测试向量，保证与夸克服务端签名算法完全一致
      expect(Sha3_256.hash(utf8.encode('')),
          'a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a');
      expect(Sha3_256.hash(utf8.encode('abc')),
          '3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532');
      expect(
          Sha3_256.hash(utf8.encode('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')),
          '41c0dba2a9d6240849100376a8235e2c82e1b9998a999e21db32dd97496d3376');
    });

    test('夸克 SHA3-256 签名与官方算法一致', () {
      final sig = QuarkOcrProvider.buildSignature(
        clientId: 'test_id',
        clientSecret: 'test_secret',
        signNonce: '091e00880df24ca0965f9416931b253c',
        timestamp: '1694152918888',
      );
      final expected = Sha3_256.hash(utf8.encode(
          'test_id_vision_SHA3-256_091e00880df24ca0965f9416931b253c_1694152918888_test_secret'));
      expect(sig, expected);
      expect(sig.length, 64);
      expect(sig, sig.toLowerCase());
    });

    test('解析夸克官方响应与错误码', () {
      final r = QuarkOcrProvider.parseResponse({
        'OcrInfo': [
          {
            'Text': '解方程：x² + 2x − 3 = 0',
            'Detail': [
              {'Type': 'PrintedText', 'Value': '解方程：'},
              {'Type': 'PrintedFormula', 'Value': 'x² + 2x − 3 = 0'},
            ],
          }
        ]
      });
      expect(r.text, '解方程：x² + 2x − 3 = 0');
      expect(r.latex, 'x² + 2x − 3 = 0');
      expect(r.regions.length, 1);
      expect(() => QuarkOcrProvider.parseResponse({'code': 'A0100'}),
          throwsA(isA<ServiceException>()
              .having((e) => e.code, 'code', 'A0100')
              .having((e) => e.message, 'message', contains('scan.quark.cn/business'))));
    });
  });

  group('相似题真实生成引擎', () {
    test('按指定数量生成互不重复的一元二次方程变式', () {
      final q = SimilarEngine.generate('解方程：x² + 2x − 3 = 0', 5, seed: 42);
      expect(q.length, 5);
      expect(q.every((e) => e.source == 'math_variant'), isTrue);
      expect(q.every((e) => e.stem.contains('x^2') && e.stem.endsWith('=0')), isTrue);
      expect(q.every((e) => e.answer.contains('x₁') && e.analysis.contains('Δ')), isTrue);
      expect(q.map((e) => e.stem).toSet().length, 5);
    });

    test('支持一元一次方程与四则计算，数量严格匹配', () {
      final l = SimilarEngine.generate('解方程：2x + 3 = 7', 3, seed: 7);
      expect(l.length, 3);
      expect(l.every((e) => e.answer.startsWith('x = ')), isTrue);
      final c = SimilarEngine.generate('计算：3 + 4 * 2 = ?', 4, seed: 9);
      expect(c.length, 4);
      expect(c.every((e) => e.answer.isNotEmpty && e.analysis.contains('先算')), isTrue);
    });

    test('不支持的题型返回空列表而非伪造题目', () {
      expect(SimilarEngine.generate('背诵《静夜思》并默写', 3, seed: 1), isEmpty);
      expect(() => SimilarEngine.generate('解方程：x² + 2x − 3 = 0', 0), throwsArgumentError);
    });
  });

  group('错题导出', () {
    Question _q(int id, String stem, {int? parent, String? reason}) => Question(
          id: id,
          subjectId: 1,
          stem: stem,
          answer: 'x = 1',
          analysis: '因式分解',
          mark: QuestionMark.wrong,
          errorReason: reason == null ? null : ErrorReasonX.fromDb(reason),
          parentQuestionId: parent,
          createdAt: '2026-12-20T10:00:00.000',
          kps: [KnowledgePoint(name: '一元二次方程', subjectId: 1)],
        );

    final filter = ExportFilter(
      gradeName: '三年级',
      subjectName: '数学',
      markLabel: '错题',
      reasonLabel: '计算失误',
      onlyUnmastered: true,
    );

    test('CSV 含 BOM、表头、转义与全部字段', () {
      final csv = ExportService.buildCsv(
        [_q(1, '解方程：x², "a" + 2 = 0', reason: 'calc'),
         _q(2, '2x = 4', parent: 1)],
        subjectNames: {1: '数学'},
        gradeNames: {1: '三年级'},
      );
      expect(csv.startsWith('\uFEFF'), isTrue);
      final lines = const LineSplitter().convert(csv.substring(1));
      expect(lines.first, ExportService.headers.join(','));
      expect(lines.length, 3);
      expect(csv, contains('""a""'));
      expect(csv, contains('计算失误'));
      expect(csv, contains('一元二次方程'));
      expect(lines[2], endsWith(',1,2026-12-20T10:00:00.000'));
      // 换行与 CRLF 须按 RFC4180 包裹在双引号内
      expect(ExportService.csvCell('第一行\r\n第二行'), '"第一行\n第二行"');
    });

    test('HTML 带筛选摘要与转义，JSON 带完整筛选与关联', () {
      final rows = [_q(1, '<script>alert(1)</script>', parent: 2)];
      final html = ExportService.buildHtml(rows, filter,
          subjectNames: {1: '数学'}, gradeNames: {1: '三年级'});
      expect(html, contains('筛选条件：'));
      expect(html, contains('共 1 题'));
      expect(html, contains('&lt;script&gt;'));
      expect(html, isNot(contains('<script>')));

      final json = ExportService.buildJson(rows, filter,
          subjectNames: {1: '数学'}, gradeNames: {1: '三年级'});
      final m = jsonDecode(json) as Map<String, dynamic>;
      expect(m['count'], 1);
      expect((m['filter'] as Map)['grade'], '三年级');
      expect((m['questions'] as List).first['parentQuestionId'], 2);
    });

    test('导出真实写入文件', () async {
      final dir = await Directory.systemTemp.createTemp('kids_export_');
      addTearDown(() => dir.delete(recursive: true));
      final r = await ExportService.export(
        questions: [_q(1, '2x = 6')],
        format: ExportFormat.csv,
        filter: filter,
        directory: dir.path,
      );
      expect(r.count, 1);
      expect(r.fileName, endsWith('.csv'));
      final f = File(r.filePath);
      expect(await f.exists(), isTrue);
      expect((await f.readAsString()).contains('2x = 6'), isTrue);
    });
  });

  group('数据模型迁移字段', () {
    test('Subject 与 Question 覆盖年级/母题关联字段', () {
      final s = Subject(name: '科学', gradeId: 3, createdAt: '2026-12-20');
      expect(s.toMap()['grade_id'], 3);
      expect(Subject.fromMap(s.toMap()).gradeId, 3);
      final q = Question(subjectId: 1, stem: 'x=1', parentQuestionId: 9,
          createdAt: '2026-12-20');
      expect(q.toMap()['parent_question_id'], 9);
      expect(Question.fromMap(q.toMap()).parentQuestionId, 9);
      expect(Grade.presetGrades('2026-12-20').length, 12);
    });
  });
}
