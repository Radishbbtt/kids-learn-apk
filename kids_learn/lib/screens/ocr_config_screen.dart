import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../services/ocr_config.dart';
import '../services/providers.dart';
import '../state/app_state.dart';
import '../theme.dart';

/// OCR 接口配置：默认即为夸克扫描王真实端点，凭据完全非必填。
class OcrConfigScreen extends StatefulWidget {
  const OcrConfigScreen({super.key});

  @override
  State<OcrConfigScreen> createState() => _OcrConfigScreenState();
}

class _OcrConfigScreenState extends State<OcrConfigScreen> {
  // 合法 1x1 PNG，仅用于连通性与鉴权真实探测（非业务识别数据）
  static const String _probePng =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

  late final TextEditingController _endpoint;
  late final TextEditingController _serviceOption;
  late final TextEditingController _functionOption;
  late final TextEditingController _clientId;
  late final TextEditingController _clientSecret;
  late final TextEditingController _backend;
  late final TextEditingController _similarEndpoint;
  late final TextEditingController _similarKey;
  late final TextEditingController _similarModel;
  final TextEditingController _signMethod =
      TextEditingController(text: OcrConfig.defaultSignMethod);
  bool _obscureSecret = true;
  bool _saving = false;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    final cfg = context.read<AppState>().ocrConfig;
    _endpoint = TextEditingController(text: cfg.endpoint);
    _serviceOption = TextEditingController(text: cfg.serviceOption);
    _functionOption = TextEditingController(text: cfg.functionOption);
    _clientId = TextEditingController(text: cfg.clientId ?? '');
    _clientSecret = TextEditingController(text: cfg.clientSecret ?? '');
    _backend = TextEditingController(text: cfg.backendBaseUrl ?? '');
    _similarEndpoint = TextEditingController(text: cfg.similarLlmEndpoint ?? '');
    _similarKey = TextEditingController(text: cfg.similarLlmApiKey ?? '');
    _similarModel = TextEditingController(text: cfg.similarLlmModel ?? '');
  }

  @override
  void dispose() {
    for (final c in [
      _endpoint, _serviceOption, _functionOption, _clientId, _clientSecret,
      _backend, _similarEndpoint, _similarKey, _similarModel, _signMethod,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  OcrConfig _collect() => OcrConfig(
        endpoint: _endpoint.text.trim(),
        serviceOption: _serviceOption.text.trim(),
        functionOption: _functionOption.text.trim(),
        signMethod: OcrConfig.defaultSignMethod,
        clientId: _clientId.text.trim().isEmpty ? null : _clientId.text.trim(),
        clientSecret: _clientSecret.text.trim().isEmpty ? null : _clientSecret.text.trim(),
        backendBaseUrl: _backend.text.trim().isEmpty ? null : _backend.text.trim(),
        similarLlmEndpoint: _similarEndpoint.text.trim().isEmpty ? null : _similarEndpoint.text.trim(),
        similarLlmApiKey: _similarKey.text.trim().isEmpty ? null : _similarKey.text.trim(),
        similarLlmModel: _similarModel.text.trim().isEmpty ? null : _similarModel.text.trim(),
      );

  void _toast(String msg) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _save() async {
    final cfg = _collect();
    final err = cfg.validate();
    if (err != null) { _toast(err); return; }
    setState(() => _saving = true);
    try {
      await context.read<AppState>().saveOcrConfig(cfg);
      _toast('已保存：${cfg.modeLabel}');
    } catch (e) {
      _toast('保存失败：$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _useDefault() async {
    await context.read<AppState>().resetOcrConfig();
    final cfg = OcrConfig.defaultQuark();
    _endpoint.text = cfg.endpoint;
    _serviceOption.text = cfg.serviceOption;
    _functionOption.text = cfg.functionOption;
    _clientId.clear();
    _clientSecret.clear();
    _backend.clear();
    _toast('已恢复默认真实配置：${cfg.modeLabel}');
  }

  /// 真实发起一次夸克 OCR 请求，展示服务端返回的真实状态码与原因。
  Future<void> _testConnection() async {
    final cfg = _collect();
    final err = cfg.validate();
    if (err != null) { _toast(err); return; }
    setState(() => _testing = true);
    try {
      final dir = await getTemporaryDirectory();
      final probe = File('${dir.path}/quark_probe.png');
      await probe.writeAsBytes(base64Decode(_probePng));
      final result = await ProviderFactory.ocr(config: cfg).recognize(probe.path);
      _toast('连接成功，真实识别文本：${result.text}');
    } on ServiceException catch (e) {
      _showResultDialog('[${e.code}] ${e.message}', e.docsUrl);
    } catch (e) {
      _showResultDialog('连接测试失败：$e', null);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  void _showResultDialog(String message, String? docsUrl) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('真实连接测试结果'),
        content: SelectableText(message),
        actions: [
          if (docsUrl != null)
            TextButton(onPressed: () => _toast('请在浏览器打开：$docsUrl'),
                child: const Text('获取凭据')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
        ],
      ),
    );
  }

  Widget _field(String label, TextEditingController ctrl,
      {bool obscure = false, String? hint, bool readOnly = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctrl,
        obscureText: obscure,
        readOnly: readOnly,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
          suffixIcon: obscure
              ? IconButton(
                  icon: Icon(_obscureSecret ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _obscureSecret = !_obscureSecret),
                )
              : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('OCR 接口配置')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.accentGreenSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('默认扫描 · 无需必填配置',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500,
                        color: AppTheme.accentGreen)),
                const SizedBox(height: 6),
                const Text('默认接入夸克扫描王开放平台真实接口（POST https://scan-business.quark.cn/vision），'
                    '凭据为选填。不填时仍会真实请求该服务：若返回 A0100（未授权），'
                    '说明缺少 API Key，可到 https://scan.quark.cn/business 注册领取免费额度后填入。'
                    '本应用不使用任何模拟识别结果。',
                    style: TextStyle(fontSize: 12, height: 1.6)),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _useDefault,
                  icon: const Icon(Icons.restore),
                  label: const Text('跳过配置，使用默认真实扫描'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text('夸克Vision API 参数',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
          const SizedBox(height: 10),
          _field('OCR 接口地址', _endpoint),
          _field('serviceOption', _serviceOption),
          TextField(
            controller: _functionOption,
            decoration: const InputDecoration(
              labelText: 'function_option',
              border: OutlineInputBorder(),
              helperText: '官方能力：RecognizeGeneralDocument（通用）/ RecognizeWritten（手写）',
            ),
          ),
          const SizedBox(height: 12),
          _field('签名算法（夸克固定）', _signMethod, readOnly: true),
          const SizedBox(height: 8),
          const Text('凭据（选填，留空使用默认真实调用）',
              style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
          const SizedBox(height: 8),
          _field('API Key ID（clientId，选填）', _clientId,
              hint: '到 scan.quark.cn/business 获取'),
          _field('API Key（clientSecret，选填）', _clientSecret, obscure: true),
          _field('后端中转地址（选填，避免前端存密钥）', _backend,
              hint: '如 http://10.0.2.2:8080，服务端读取 QUARK_CLIENT_ID / QUARK_CLIENT_SECRET'),
          const SizedBox(height: 8),
          const Text('相似题生成服务（选填，用于非数学题型）',
              style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
          const SizedBox(height: 8),
          _field('OpenAI 兼容接口地址（选填）', _similarEndpoint),
          _field('API Key（选填）', _similarKey, obscure: true),
          _field('模型名称（选填）', _similarModel),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _testing ? null : _testConnection,
                  icon: const Icon(Icons.wifi_tethering),
                  label: Text(_testing ? '正在真实请求…' : '真实连接测试'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.save),
                  label: const Text('保存配置'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
