import 'dart:developer' as developer;

import '../models/models.dart';

/// OCR 识别层抽象。切换供应商只需实现此接口并在 ProviderFactory 注册。
abstract class OcrProvider {
  String get name;
  Future<OcrResult> recognize(String imagePath);
}

/// 题库搜题层抽象。
abstract class QuestionBankProvider {
  String get name;
  Future<QuestionMatch?> search(String stem);
  Future<List<QuestionMatch>> similar(List<String> kpTags, {String? excludeStem});
}

/// ---------------- Mock 实现（MVP 可运行，无需 key） ----------------

class MockOcrProvider implements OcrProvider {
  @override
  String get name => 'Mock OCR';

  @override
  Future<OcrResult> recognize(String imagePath) async {
    // 模拟网络延迟
    await Future<void>.delayed(const Duration(milliseconds: 400));
    developer.log('[MockOCR] recognize $imagePath', name: 'ocr');
    return OcrResult(
      text: '解方程：x² + 2x − 3 = 0，并写出求解过程。',
      latex: r'$x^2 + 2x - 3 = 0$',
      regions: ['解方程：x² + 2x − 3 = 0'],
    );
  }
}

class MockQuestionBankProvider implements QuestionBankProvider {
  @override
  String get name => 'Mock QuestionBank';

  @override
  Future<QuestionMatch?> search(String stem) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    developer.log('[MockQB] search "$stem"', name: 'qb');
    return QuestionMatch(
      answer: 'x = 1 或 x = −3',
      analysis: '因式分解：(x−1)(x+3)=0，故 x=1 或 x=−3。',
      kpTags: ['一元二次方程', '因式分解'],
    );
  }

  @override
  Future<List<QuestionMatch>> similar(List<String> kpTags, {String? excludeStem}) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return [
      QuestionMatch(answer: 'x = 2 或 x = −4', analysis: '十字相乘法', kpTags: kpTags),
      QuestionMatch(answer: 'x = 3 或 x = −1', analysis: '配方法', kpTags: kpTags),
    ];
  }
}

/// ---------------- 真实实现骨架（填入 key 后启用） ----------------
/// 注意：key 不得写死在前端。生产环境应通过自建后端中转，
/// 前端只调用后端转发接口。此处仅展示参数结构与调用位置。

class TencentOcrProvider implements OcrProvider {
  final String Function() secretId;   // 从设置页/安全存储读取
  final String Function() secretKey;
  final String backendBaseUrl;        // 自建中转服务地址

  TencentOcrProvider({
    required this.secretId,
    required this.secretKey,
    required this.backendBaseUrl,
  });

  @override
  String get name => '腾讯云 OCR';

  @override
  Future<OcrResult> recognize(String imagePath) async {
    // TODO: 将图片上传至 backendBaseUrl/ocr，由后端签名调用腾讯云 FormulaOCR
    // 请求体: { image: base64, secretId, secretKey, type: 'formula| printed' }
    // 响应体: { text, latex, regions }
    throw UnimplementedError(
        '请配置后端中转服务后再启用腾讯云 OCR，MVP 阶段请使用 MockOcrProvider');
  }
}

class XkwQuestionBankProvider implements QuestionBankProvider {
  final String backendBaseUrl;

  XkwQuestionBankProvider({required this.backendBaseUrl});

  @override
  String get name => '学科网题库';

  @override
  Future<QuestionMatch?> search(String stem) async {
    // TODO: 调用 backendBaseUrl/qb/search，由后端签名调用学科网搜题接口
    throw UnimplementedError(
        '请配置后端中转服务后再启用学科网题库，MVP 阶段请使用 MockQuestionBankProvider');
  }

  @override
  Future<List<QuestionMatch>> similar(List<String> kpTags, {String? excludeStem}) async {
    // TODO: 调用 backendBaseUrl/qb/similar
    throw UnimplementedError('请配置后端中转服务后再启用');
  }
}

/// 工厂：根据配置返回 provider 实例。切换供应商只改这里。
class ProviderFactory {
  static OcrProvider ocr({bool useMock = true}) =>
      useMock ? MockOcrProvider() : throw UnimplementedError('需注入后端配置');

  static QuestionBankProvider questionBank({bool useMock = true}) =>
      useMock ? MockQuestionBankProvider() : throw UnimplementedError('需注入后端配置');
}
