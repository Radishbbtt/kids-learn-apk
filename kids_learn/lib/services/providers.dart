import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as sha3;
import 'package:http/http.dart' as http;

import '../models/models.dart';
import 'ocr_config.dart';
import 'similar_engine.dart';

/// 真实服务调用异常：code 为服务端错误码或本地校验码，message 为真实原因。
class ServiceException implements Exception {
  final String code;
  final String message;
  final String? docsUrl;

  ServiceException(this.code, this.message, {this.docsUrl});

  @override
  String toString() => message;
}

/// OCR 识别层抽象。当前唯一实现为夸克扫描王官方 Vision API。
abstract class OcrProvider {
  String get name;
  Future<OcrResult> recognize(String imagePath);
}

/// 相似题生成层抽象。
abstract class SimilarQuestionProvider {
  String get name;
  Future<List<SimilarQuestion>> generate({
    required Question parent,
    required int count,
    required OcrConfig config,
    required List<String> kpTags,
  });
}

/// 夸克扫描王 OCR 真实实现。
/// 官方文档：https://scan.quark.cn/business/docs-v2?referenceId=3&tab=api
class QuarkOcrProvider implements OcrProvider {
  final OcrConfig config;

  QuarkOcrProvider({OcrConfig? config}) : config = config ?? OcrConfig.defaultQuark();

  @override
  String get name => '夸克扫描王 OCR';

  static const int maxImageBytes = 10 * 1024 * 1024;

  @override
  Future<OcrResult> recognize(String imagePath) async {
    final file = File(imagePath);
    if (!await file.exists()) {
      throw ServiceException('IMAGE_NOT_FOUND', '图片文件不存在，请重新拍摄或选择');
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw ServiceException('EMPTY_IMAGE', '图片内容为空，请重新选择');
    }
    if (bytes.length > maxImageBytes) {
      throw ServiceException(
          'IMAGE_TOO_LARGE', '图片超过夸克 10MB 限制（当前 ${(bytes.length / 1024 / 1024).toStringAsFixed(1)}MB），请压缩后重试');
    }
    final b64 = base64Encode(bytes);
    final body = config.hasBackend
        ? await _callBackend(b64)
        : await _callQuarkDirect(b64);
    return parseResponse(body);
  }

  /// 构造夸克官方签名：{clientId}_vision_SHA3-256_{signNonce}_{timestamp}_{clientSecret}
  static String buildSignature({
    required String clientId,
    required String clientSecret,
    required String signNonce,
    required String timestamp,
    String business = 'vision',
    String signMethod = 'SHA3-256',
  }) {
    if (signMethod.toUpperCase() != 'SHA3-256') {
      throw ServiceException('INVALID_SIGN_METHOD', '夸克签名算法仅支持 SHA3-256');
    }
    final raw = '${clientId}_${business}_${signMethod}_${signNonce}_${timestamp}_${clientSecret}';
    return sha3.Sha3_256.convert(utf8.encode(raw)).toString().toLowerCase();
  }

  static String _randomNonce() {
    final r = Random.secure();
    return List.generate(24, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  Future<Map<String, dynamic>> _callQuarkDirect(String imageBase64) async {
    final clientId = config.clientId?.trim() ?? '';
    final clientSecret = config.clientSecret?.trim() ?? '';
    final nonce = _randomNonce();
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final signature = buildSignature(
      clientId: clientId,
      clientSecret: clientSecret,
      signNonce: nonce,
      timestamp: timestamp,
    );
    final payload = <String, dynamic>{
      'dataBase64': imageBase64,
      'dataType': config.dataType,
      'serviceOption': config.serviceOption,
      'inputConfigs': jsonEncode({'function_option': config.functionOption}),
      'reqId': nonce,
      'clientId': clientId,
      'signMethod': config.signMethod,
      'signNonce': nonce,
      'timestamp': timestamp,
      'signature': signature,
    };
    http.Response resp;
    try {
      resp = await http
          .post(
            Uri.parse(config.endpoint),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 25));
    } on SocketException catch (e) {
      throw ServiceException('OCR_UNREACHABLE',
          '无法连接夸克 OCR 服务（${config.endpoint}）：$e。请检查网络后重试。');
    } catch (e) {
      throw ServiceException('OCR_REQUEST_FAILED', '调用夸克 OCR 失败：$e');
    }
    return _decodeBody(resp.statusCode, resp.body);
  }

  Future<Map<String, dynamic>> _callBackend(String imageBase64) async {
    final base = config.backendBaseUrl!.trim().replaceAll(RegExp(r'/+$'), '');
    final url = Uri.parse('$base/api/ocr');
    http.Response resp;
    try {
      resp = await http
          .post(
            url,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'imageBase64': imageBase64,
              'functionOption': config.functionOption,
              'clientId': config.clientId,
              'clientSecret': config.clientSecret,
            }),
          )
          .timeout(const Duration(seconds: 30));
    } catch (e) {
      throw ServiceException('BACKEND_UNREACHABLE', '无法连接后端中转服务（$url）：$e');
    }
    return _decodeBody(resp.statusCode, resp.body);
  }

  static Map<String, dynamic> _decodeBody(int statusCode, String raw) {
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw ServiceException('INVALID_RESPONSE',
          'OCR 服务返回非 JSON 内容（HTTP $statusCode）：${raw.substring(0, raw.length > 200 ? 200 : raw.length)}');
    }
    if (decoded is! Map<String, dynamic>) {
      throw ServiceException('INVALID_RESPONSE', 'OCR 服务响应格式不正确');
    }
    if (statusCode < 200 || statusCode >= 300) {
      final code = _findKey(decoded, 'code')?.toString() ?? 'HTTP_$statusCode';
      final msg = _findKey(decoded, 'message')?.toString();
      throw ServiceException(code, _errorMessage(code, msg));
    }
    return decoded;
  }

  static OcrResult parseResponse(Map<String, dynamic> body) {
    final code = _findKey(body, 'code')?.toString() ?? '';
    if (code.isNotEmpty && code != '00000') {
      final msg = _findKey(body, 'message')?.toString();
      throw ServiceException(code, _errorMessage(code, msg), docsUrl: OcrConfig.consoleUrl);
    }
    final rawInfo = _findKey(body, 'OcrInfo');
    final infos = rawInfo is List
        ? rawInfo
        : (rawInfo is Map<String, dynamic> ? [rawInfo] : <Object?>[]);
    final texts = <String>[];
    final formulas = <String>[];
    final regions = <String>[];
    for (final entry in infos) {
      if (entry is! Map<String, dynamic>) continue;
      final text = (entry['Text'] ?? entry['text'] ?? '').toString();
      if (text.isNotEmpty) texts.add(text);
      final details = entry['Detail'] ?? entry['detail'];
      final seg = <String>[];
      if (details is List) {
        for (final d in details) {
          if (d is! Map<String, dynamic>) continue;
          final value = (d['Value'] ?? d['value'] ?? '').toString();
          final type = (d['Type'] ?? d['type'] ?? '').toString();
          if (value.isEmpty) continue;
          seg.add(value);
          if (type.contains('Formula')) formulas.add(value);
        }
      }
      if (seg.isNotEmpty) {
        regions.add(seg.join());
      } else if (text.isNotEmpty) {
        regions.add(text);
      }
    }
    final fullText = texts.isNotEmpty ? texts.join('\n') : regions.join('\n');
    if (fullText.trim().isEmpty) {
      throw ServiceException('EMPTY_OCR_RESULT',
          '夸克未识别到文字，请检查照片清晰度和拍摄角度后重试');
    }
    return OcrResult(text: fullText, latex: formulas.join('\n'), regions: regions);
  }

  static Object? _findKey(Object? node, String key) {
    if (node is Map) {
      for (final e in node.entries) {
        if (e.key.toString().toLowerCase() == key.toLowerCase()) return e.value;
      }
      for (final v in node.values) {
        final found = _findKey(v, key);
        if (found != null) return found;
      }
    } else if (node is List) {
      for (final v in node) {
        final found = _findKey(v, key);
        if (found != null) return found;
      }
    }
    return null;
  }

  static String _errorMessage(String code, [String? serverMessage]) {
    final base = switch (code) {
      'CREDENTIAL_REQUIRED' => '尚未配置夸克 API Key。请到 ${OcrConfig.consoleUrl} 注册（赠送免费额度）获取 clientId 与 clientSecret，或在「我的 → OCR 接口配置」中填写。',
      'A0100' => '夸克 OCR 访问未授权（A0100）：缺少有效 API Key。请到 ${OcrConfig.consoleUrl} 注册领取免费额度并填入「OCR 接口配置」。',
      'A0200' => '夸克 OCR 请求参数有误（A0200）',
      'A0201' => '夸克 OCR 缺少必填参数（A0201）',
      'A0202' || 'A0203' => '设备时间戳与服务器不同步（$code），请校准系统时间后重试',
      'A0204' => '重复请求（A0204），请稍后重试',
      'A0205' => '签名方法错误（A0205）',
      'A0300' => '超过夸克 QPS 限制（A0300），请稍后重试',
      'A0301' => '超过夸克每日调用限制（A0301）',
      'A0400' => '夸克图片解析失败（A0400），请重新拍照',
      'A0401' => '图片超过夸克 10MB 限制（A0401）',
      'A0402' => '图片过小（A0402）',
      'A0403' => '图片宽高比过大（A0403）',
      'A0404' => '图片格式不受支持（A0404），请使用 JPG/PNG',
      'A0408' => '未识别到输入图片数据（A0408）',
      'B0100' || 'B0101' || 'C0100' || 'C0101' => '夸克识别服务暂时异常（$code），请稍后重试',
      _ => serverMessage ?? 'OCR 服务返回错误码 $code',
    };
    if (serverMessage != null && serverMessage.isNotEmpty && !base.contains(serverMessage)) {
      return '$base（服务详情：$serverMessage）';
    }
    return base;
  }
}

/// 相似题真实服务：优先数学母题参数化变式引擎，其次真实 LLM 接口。
class RealSimilarQuestionService implements SimilarQuestionProvider {
  static const int maxCount = 20;

  @override
  String get name => '数学变式引擎 / 可配置命题服务';

  @override
  Future<List<SimilarQuestion>> generate({
    required Question parent,
    required int count,
    required OcrConfig config,
    required List<String> kpTags,
  }) async {
    if (count < 1 || count > maxCount) {
      throw ServiceException('INVALID_COUNT', '相似题生成数量须为 1..$maxCount');
    }
    // 1) 内置真实数学变式引擎（无需任何外部凭据，精确求解）
    try {
      final variants = SimilarEngine.generate(parent.stem, count);
      if (variants.isNotEmpty) return variants;
    } on StateError catch (e) {
      throw ServiceException('VARIANT_LIMIT', e.message);
    }
    // 2) 真实命题服务（OpenAI 兼容接口，凭据由用户配置）
    if (config.hasSimilarLlm) {
      return _generateByLlm(parent, count, config, kpTags);
    }
    // 3) 明确阻塞原因，绝不生成模拟题
    throw ServiceException(
      'SIMILAR_NOT_CONFIGURED',
      '${SimilarEngine.unsupportedReason} 未生成任何模拟题目。',
      docsUrl: OcrConfig.consoleUrl,
    );
  }

  Future<List<SimilarQuestion>> _generateByLlm(
    Question parent,
    int count,
    OcrConfig config,
    List<String> kpTags,
  ) async {
    final endpoint = config.backendBaseUrl != null &&
            config.backendBaseUrl!.trim().isNotEmpty
        ? '${config.backendBaseUrl!.trim().replaceAll(RegExp(r'/+$'), '')}/api/similar'
        : config.similarLlmEndpoint!;
    final prompt = '你是一位严谨的中小学命题老师。请依据母题知识点与难度，生成 $count 道'
        '互不相同且不与母题重复的相似题。知识点：${kpTags.join('、')}\n母题：${parent.stem}\n'
        '仅返回 JSON 数组，每项含 stem、answer、analysis 三个字符串字段。';
    final body = config.backendBaseUrl != null &&
            config.backendBaseUrl!.trim().isNotEmpty
        ? {
            'stem': parent.stem,
            'count': count,
            'subject': '综合',
            'kpTags': kpTags,
            'endpoint': config.similarLlmEndpoint,
            'apiKey': config.similarLlmApiKey,
            'model': config.similarLlmModel,
          }
        : {
            'model': config.similarLlmModel,
            'messages': [
              {'role': 'system', 'content': '你是严谨的学科命题助手，只输出合法 JSON。'},
              {'role': 'user', 'content': prompt},
            ],
            'temperature': 0.8,
          };
    http.Response resp;
    try {
      resp = await http
          .post(
            Uri.parse(endpoint),
            headers: {
              'Content-Type': 'application/json',
              if (config.backendBaseUrl == null ||
                  config.backendBaseUrl!.trim().isEmpty)
                'Authorization': 'Bearer ${config.similarLlmApiKey}',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 35));
    } catch (e) {
      throw ServiceException('LLM_UNREACHABLE', '无法连接相似题生成服务：$e');
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      Object? errBody;
      try { errBody = jsonDecode(resp.body); } catch (_) {}
      final code = QuarkOcrProvider._findKey(errBody, 'code')?.toString() ??
          'HTTP_${resp.statusCode}';
      throw ServiceException(code,
          '相似题生成服务返回 HTTP ${resp.statusCode}：${resp.body.substring(0, resp.body.length > 200 ? 200 : resp.body.length)}');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(resp.body);
    } catch (_) {
      throw ServiceException('LLM_BAD_RESPONSE', '相似题服务返回内容不是合法 JSON');
    }
    List<dynamic> rawItems;
    if (decoded is Map<String, dynamic>) {
      rawItems = (decoded['items'] ?? decoded['questions'] ?? []) as List<dynamic>;
    } else if (decoded is List) {
      rawItems = decoded;
    } else {
      throw ServiceException('LLM_BAD_RESPONSE', '相似题服务返回格式不正确');
    }
    final results = <SimilarQuestion>[];
    final seen = <String>{parent.stem.trim()};
    for (final item in rawItems) {
      if (item is! Map<String, dynamic>) continue;
      final stem = (item['stem'] ?? '').toString().trim();
      if (stem.isEmpty || !seen.add(stem)) continue;
      results.add(SimilarQuestion(
        stem: stem,
        answer: (item['answer'] ?? '').toString().trim(),
        analysis: (item['analysis'] ?? '').toString().trim(),
        source: 'llm_similar',
      ));
      if (results.length >= count) break;
    }
    if (results.isEmpty) {
      throw ServiceException('EMPTY_SIMILAR_RESULT', '相似题服务未返回有效题目');
    }
    return results;
  }
}

/// 工厂：统一构造真实 provider，不存在 Mock 实现。
class ProviderFactory {
  static OcrProvider ocr({OcrConfig? config}) => QuarkOcrProvider(config: config);
  static SimilarQuestionProvider similar() => RealSimilarQuestionService();
}
