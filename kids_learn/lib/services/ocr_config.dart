import 'dart:convert';

/// OCR 与相似题接口配置。
///
/// 默认配置全部为夸克扫描王开放平台的真实公共参数（非占位值）：
///   POST https://scan-business.quark.cn/vision
///   serviceOption=ocr, function_option=RecognizeGeneralDocument, SHA3-256 签名
///
/// 凭据（clientId/clientSecret）为【非必填】：
///   - 不填时仍按默认配置真实请求夸克服务，服务端会返回真实错误码 A0100（访问未授权），
///     App 如实展示阻塞原因与免费领取 API Key 的官方地址，绝不返回模拟识别结果。
///   - 填入后在本地按官方文档生成 SHA3-256 签名调用，或配置 backendBaseUrl 由后端中转。
class OcrConfig {
  static const String configKey = 'ocr_config_v2';
  static const String defaultEndpoint = 'https://scan-business.quark.cn/vision';
  static const String defaultServiceOption = 'ocr';
  static const String defaultFunctionOption = 'RecognizeGeneralDocument';
  static const String defaultSignMethod = 'SHA3-256';
  static const String defaultDataType = 'image';
  static const String consoleUrl = 'https://scan.quark.cn/business';
  static const String docsUrl = 'https://scan.quark.cn/business/docs-v2?referenceId=3&tab=api';

  final String endpoint;
  final String serviceOption;
  final String functionOption;
  final String signMethod;
  final String dataType;
  final String? clientId;
  final String? clientSecret;
  final String? backendBaseUrl;
  final String? similarLlmEndpoint;
  final String? similarLlmApiKey;
  final String? similarLlmModel;

  const OcrConfig({
    this.endpoint = defaultEndpoint,
    this.serviceOption = defaultServiceOption,
    this.functionOption = defaultFunctionOption,
    this.signMethod = defaultSignMethod,
    this.dataType = defaultDataType,
    this.clientId,
    this.clientSecret,
    this.backendBaseUrl,
    this.similarLlmEndpoint,
    this.similarLlmApiKey,
    this.similarLlmModel,
  });

  factory OcrConfig.defaultQuark() => const OcrConfig();

  bool get hasCredentials =>
      (clientId != null && clientId!.trim().isNotEmpty) &&
      (clientSecret != null && clientSecret!.trim().isNotEmpty);

  bool get hasBackend =>
      backendBaseUrl != null && backendBaseUrl!.trim().isNotEmpty;

  bool get hasSimilarLlm =>
      (similarLlmEndpoint != null && similarLlmEndpoint!.trim().isNotEmpty) &&
      (similarLlmApiKey != null && similarLlmApiKey!.trim().isNotEmpty) &&
      (similarLlmModel != null && similarLlmModel!.trim().isNotEmpty);

  String get modeLabel {
    if (hasBackend) return '夸克 OCR（后端中转）';
    if (hasCredentials) return '夸克 OCR（直连，已配置 API Key）';
    return '夸克 OCR（默认配置，待授权）';
  }

  OcrConfig copyWith({
    String? endpoint,
    String? serviceOption,
    String? functionOption,
    String? signMethod,
    String? dataType,
    String? clientId,
    String? clientSecret,
    String? backendBaseUrl,
    String? similarLlmEndpoint,
    String? similarLlmApiKey,
    String? similarLlmModel,
    bool clearCredentials = false,
    bool clearBackend = false,
    bool clearSimilarLlm = false,
  }) =>
      OcrConfig(
        endpoint: endpoint ?? this.endpoint,
        serviceOption: serviceOption ?? this.serviceOption,
        functionOption: functionOption ?? this.functionOption,
        signMethod: signMethod ?? this.signMethod,
        dataType: dataType ?? this.dataType,
        clientId: clearCredentials ? null : (clientId ?? this.clientId),
        clientSecret: clearCredentials ? null : (clientSecret ?? this.clientSecret),
        backendBaseUrl: clearBackend ? null : (backendBaseUrl ?? this.backendBaseUrl),
        similarLlmEndpoint: clearSimilarLlm ? null : (similarLlmEndpoint ?? this.similarLlmEndpoint),
        similarLlmApiKey: clearSimilarLlm ? null : (similarLlmApiKey ?? this.similarLlmApiKey),
        similarLlmModel: clearSimilarLlm ? null : (similarLlmModel ?? this.similarLlmModel),
      );

  /// 参数校验：返回人类可读的错误信息，合法时返回 null。
  String? validate() {
    if (!_isHttpUrl(endpoint)) return 'OCR 接口地址必须是 http(s) 地址';
    if (serviceOption.trim().isEmpty) return 'serviceOption 不能为空';
    if (functionOption.trim().isEmpty) return 'function_option 不能为空';
    if (signMethod.toUpperCase() != 'SHA3-256') {
      return '夸克签名算法固定为 SHA3-256';
    }
    if (hasBackend && !_isHttpUrl(backendBaseUrl!)) {
      return '后端中转地址必须是 http(s) 地址';
    }
    final id = clientId?.trim() ?? '';
    final secret = clientSecret?.trim() ?? '';
    if (id.isNotEmpty != secret.isNotEmpty) {
      return 'clientId 与 clientSecret 必须同时填写，或同时留空使用默认扫描';
    }
    if (hasSimilarLlm && !_isHttpUrl(similarLlmEndpoint!)) {
      return '相似题服务地址必须是 http(s) 地址';
    }
    return null;
  }

  static bool _isHttpUrl(String s) {
    final uri = Uri.tryParse(s.trim());
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  String toJsonString() => jsonEncode({
        'endpoint': endpoint,
        'serviceOption': serviceOption,
        'functionOption': functionOption,
        'signMethod': signMethod,
        'dataType': dataType,
        'clientId': clientId,
        'clientSecret': clientSecret,
        'backendBaseUrl': backendBaseUrl,
        'similarLlmEndpoint': similarLlmEndpoint,
        'similarLlmApiKey': similarLlmApiKey,
        'similarLlmModel': similarLlmModel,
      });

  factory OcrConfig.fromJsonString(String raw) {
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return OcrConfig(
        endpoint: (m['endpoint'] as String?)?.trim().isEmpty == false
            ? m['endpoint'] as String
            : defaultEndpoint,
        serviceOption: (m['serviceOption'] as String?) ?? defaultServiceOption,
        functionOption: (m['functionOption'] as String?) ?? defaultFunctionOption,
        signMethod: (m['signMethod'] as String?) ?? defaultSignMethod,
        dataType: (m['dataType'] as String?) ?? defaultDataType,
        clientId: m['clientId'] as String?,
        clientSecret: m['clientSecret'] as String?,
        backendBaseUrl: m['backendBaseUrl'] as String?,
        similarLlmEndpoint: m['similarLlmEndpoint'] as String?,
        similarLlmApiKey: m['similarLlmApiKey'] as String?,
        similarLlmModel: m['similarLlmModel'] as String?,
      );
    } catch (_) {
      return OcrConfig.defaultQuark();
    }
  }
}
