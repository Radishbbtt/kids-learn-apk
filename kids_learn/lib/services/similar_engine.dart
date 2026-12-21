import 'dart:math';

import '../models/models.dart';

/// 基于错题母题的【真实】数学变式引擎。
///
/// 解析母题的结构化数学模板，随机重选参数并按精确四则运算重新求解，
/// 生成答案与分步解析均来自真实计算，不含任何写死的样例题或模拟数据。
/// 不支持的题型返回空列表并说明原因，由上层决定是否调用真实生成服务。
class SimilarEngine {
  static const String unsupportedReason =
      '当前母题不在内置数学变式引擎支持范围（支持一元一次/二次方程、两数三步四则计算）。'
      '请在「我的 → 接口配置」填写相似题生成服务参数以启用全学科生成。';

  /// 生成 count 道互不相同的相似题；母题不被解析时返回空列表。
  static List<SimilarQuestion> generate(
    String parentStem,
    int count, {
    int? seed,
  }) {
    if (count < 1) throw ArgumentError.value(count, 'count', '生成数量必须 >= 1');
    final normalized = _normalize(parentStem);
    final parser = _parse(normalized);
    if (parser == null) return const [];

    final rand = Random(seed ?? (DateTime.now().microsecondsSinceEpoch ^ parentStem.hashCode));
    final results = <SimilarQuestion>[];
    final seen = <String>{normalized};
    var attempts = 0;
    while (results.length < count && attempts < count * 60) {
      attempts++;
      final q = parser(rand);
      if (q == null) continue;
      final key = _normalize(q.stem);
      if (!seen.add(key)) continue;
      results.add(q);
    }
    if (results.length < count) {
      throw StateError('在合理尝试次数内无法生成 $count 道不重复的相似题，请减少数量后重试');
    }
    return results;
  }

  static String _normalize(String s) => s
      .replaceAll('−', '-')
      .replaceAll('–', '-')
      .replaceAll('—', '-')
      .replaceAll('²', '^2')
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('（', '(')
      .replaceAll('）', ')')
      .replaceAll(RegExp(r'\s+'), '');

  /// 返回对应题型的生成器闭包，无法识别时返回 null。
  static SimilarQuestion? Function(Random)? _parse(String s) {
    final quad = RegExp(r'^(?:解方程[:：]?)?([+-]?\d*)\*?[xX]\^2([+-]\d*)\*?[xX]([+-]\d*)=0$')
        .firstMatch(s);
    if (quad != null) {
      final a = _signedCoeff(quad.group(1)!, implicitOne: true);
      final b = _signedCoeff(quad.group(2)!, implicitOne: true);
      final c = _signedCoeff(quad.group(3)!, implicitOne: true);
      if (a != 0) {
        return (rand) => _makeQuadratic(rand, a.abs(), b, c);
      }
    }
    final linear = RegExp(r'^(?:解方程[:：]?)?([+-]?\d*)\*?[xX]([+-]\d*)=([+-]?\d+)$')
        .firstMatch(s);
    if (linear != null) {
      final a = _signedCoeff(linear.group(1)!, implicitOne: true);
      final b = _signedCoeff(linear.group(2)!, implicitOne: true);
      final c = int.tryParse(linear.group(3)!) ?? 0;
      if (a != 0) {
        return (rand) => _makeLinear(rand, a, b, c);
      }
    }
    final calc = RegExp(r'^(?:计算[:：]?)?(\d+)([+\-*/])(\d+)([+\-*/])(\d+)=?\??$')
        .firstMatch(s);
    if (calc != null) {
      final op1 = calc.group(2)!;
      final op2 = calc.group(4)!;
      final a = int.parse(calc.group(1)!);
      final b = int.parse(calc.group(3)!);
      final c = int.parse(calc.group(5)!);
      return (rand) => _makeArithmetic(rand, a, op1, b, op2, c);
    }
    return null;
  }

  static int _signedCoeff(String raw, {required bool implicitOne}) {
    var s = raw;
    final sign = s.startsWith('-') ? -1 : 1;
    if (s.startsWith('+') || s.startsWith('-')) s = s.substring(1);
    if (s.isEmpty) return sign * (implicitOne ? 1 : 0);
    return sign * (int.tryParse(s) ?? (implicitOne ? 1 : 0));
  }

  static SimilarQuestion? _makeQuadratic(Random rand, int absA, int origB, int origC) {
    // 先取整数根，再反推系数，确保判别式为完全平方数、答案精确可验证
    final r1 = _randInt(rand, -9, 9);
    var r2 = _randInt(rand, -9, 9);
    if (r1 == r2) r2 = r1 + (rand.nextBool() ? 1 : -1);
    final a = rand.nextInt(3) + 1; // 1..3
    final b = -a * (r1 + r2);
    final c = a * r1 * r2;
    if (a == absA && b == origB && c == origC) return null;
    final delta = b * b - 4 * a * c;
    final stem = '解方程：${_leading(a)}x^2${_term(b, 'x')}${_term(c, '')}=0';
    return SimilarQuestion(
      stem: stem,
      answer: 'x₁ = $r1，x₂ = $r2',
      analysis: '判别式 Δ = ($b)² - 4×$a×($c) = $delta ≥ 0；'
          '化为 ${a == 1 ? '' : '$a·'}(x - ($r1))(x - ($r2)) = 0，'
          '故 x₁ = $r1，x₂ = $r2。',
      source: 'math_variant',
    );
  }

  static SimilarQuestion? _makeLinear(Random rand, int origA, int origB, int origC) {
    final solution = _randInt(rand, -12, 12);
    final a = _randInt(rand, 2, 9) * (rand.nextBool() ? 1 : -1);
    final b = _randInt(rand, -12, 12);
    final c = a * solution + b;
    if (a == origA && b == origB && c == origC) return null;
    final stem = '解方程：${_leading(a)}x${_term(b, '')}= $c';
    return SimilarQuestion(
      stem: stem,
      answer: 'x = $solution',
      analysis: '移项得 ${_leading(a)}x = $c - ($b) = ${c - b}，'
          '两边同除以 $a，得 x = $solution。',
      source: 'math_variant',
    );
  }

  static SimilarQuestion? _makeArithmetic(
      Random rand, int origA, String op1, int origB, String op2, int origC) {
    final a = _randInt(rand, 2, 30);
    final b = _randInt(rand, 2, 12);
    final c = _randInt(rand, 1, 12);
    if (a == origA && b == origB && c == origC) return null;
    final first = _apply(a, op1, b);
    if (first == null) return null;
    final high1 = op1 == '*' || op1 == '/';
    int? second;
    int? result;
    if (high1) {
      result = _apply(first, op2, c);
    } else {
      second = _apply(b, op2, c);
      if (second == null) return null;
      result = _apply(a, op1, second);
    }
    if (result == null) return null;
    final expr = '$a $op1 $b $op2 $c';
    final order = high1
        ? '先算 $a $op1 $b = $first，再算 $first $op2 $c = $result。'
        : '先算 $b $op2 $c = $second，再算 $a $op1 $second = $result。';
    return SimilarQuestion(
      stem: '计算：$expr = ?',
      answer: '$result',
      analysis: order,
      source: 'math_variant',
    );
  }

  static int? _apply(int a, String op, int b) => switch (op) {
        '+' => a + b,
        '-' => a - b,
        '*' => a * b,
        '/' => b == 0 || a % b != 0 ? null : a ~/ b,
        _ => null,
      };

  static int _randInt(Random rand, int min, int max) =>
      min + rand.nextInt(max - min + 1);

  static String _leading(int a) => a == 1 ? '' : (a == -1 ? '-' : '$a');

  static String _term(int v, String suffix) {
    if (v == 0) return '';
    final sign = v > 0 ? ' + ' : ' - ';
    final abs = v.abs();
    final digits = (abs == 1 && suffix.isNotEmpty) ? '' : '$abs';
    return '$sign$digits$suffix';
  }
}
