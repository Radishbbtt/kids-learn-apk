import 'dart:typed_data';

/// 标准 FIPS 202 SHA3-256 纯 Dart 实现（零外部依赖）。
/// 与 Python hashlib.sha3_256 及夸克服务端签名算法完全一致，支持 NIST 测试向量校验。
class Sha3_256 {
  static const int _rate = 136; // (1600 - 2*256) / 8
  static const int _rounds = 24;

  // Keccak-f[1600] 轮常量，全程用 64 位补码表示（Dart VM int 为 64 位）
  static final List<int> _rc = [
    (0x00000000 << 32) | 0x00000001,
    (0x00000000 << 32) | 0x00008082,
    (0x80000000 << 32) | 0x0000808A,
    (0x80000000 << 32) | 0x80008000,
    (0x00000000 << 32) | 0x0000808B,
    (0x00000000 << 32) | 0x80000001,
    (0x80000000 << 32) | 0x80008081,
    (0x80000000 << 32) | 0x00008009,
    (0x00000000 << 32) | 0x0000008A,
    (0x00000000 << 32) | 0x00000088,
    (0x00000000 << 32) | 0x80008009,
    (0x00000000 << 32) | 0x8000000A,
    (0x00000000 << 32) | 0x8000808B,
    (0x80000000 << 32) | 0x0000008B,
    (0x80000000 << 32) | 0x00008089,
    (0x80000000 << 32) | 0x00008003,
    (0x80000000 << 32) | 0x00008002,
    (0x80000000 << 32) | 0x00000080,
    (0x00000000 << 32) | 0x0000800A,
    (0x80000000 << 32) | 0x8000000A,
    (0x80000000 << 32) | 0x80008081,
    (0x80000000 << 32) | 0x00008080,
    (0x00000000 << 32) | 0x80000001,
    (0x80000000 << 32) | 0x80008008,
  ];

  // 反射偏移，索引为 x + 5*y
  static const List<int> _rot = [
    0, 1, 62, 28, 27,
    36, 44, 6, 55, 20,
    3, 10, 43, 25, 39,
    41, 45, 15, 21, 8,
    18, 2, 61, 56, 14,
  ];

  static int _rotl(int x, int n) =>
      n == 0 ? x : (x << n) | (x >>> (64 - n));

  static void _keccakF(List<int> a) {
    for (var round = 0; round < _rounds; round++) {
      // Theta
      final c = List<int>.filled(5, 0);
      for (var x = 0; x < 5; x++) {
        c[x] = a[x] ^ a[x + 5] ^ a[x + 10] ^ a[x + 15] ^ a[x + 20];
      }
      for (var x = 0; x < 5; x++) {
        final d = c[(x + 4) % 5] ^ _rotl(c[(x + 1) % 5], 1);
        for (var y = 0; y < 5; y++) {
          a[x + 5 * y] ^= d;
        }
      }
      // Rho + Pi
      final b = List<int>.filled(25, 0);
      for (var x = 0; x < 5; x++) {
        for (var y = 0; y < 5; y++) {
          final idx = x + 5 * y;
          final nx = y;
          final ny = (2 * x + 3 * y) % 5;
          b[nx + 5 * ny] = _rotl(a[idx], _rot[idx]);
        }
      }
      // Chi
      for (var y = 0; y < 5; y++) {
        for (var x = 0; x < 5; x++) {
          a[x + 5 * y] = b[x + 5 * y] ^
              ((~b[((x + 1) % 5) + 5 * y]) & b[((x + 2) % 5) + 5 * y]);
        }
      }
      // Iota
      a[0] ^= _rc[round];
    }
  }

  /// 返回 32 字节摘要（小端输出）。
  static Uint8List digest(List<int> input) {
    final paddedLen = ((input.length + 1 + _rate - 1) ~/ _rate) * _rate;
    final padded = Uint8List(paddedLen);
    padded.setAll(0, input);
    padded[input.length] = 0x06; // SHA3 domain separator
    padded[paddedLen - 1] |= 0x80; // pad10*1 末位

    final state = List<int>.filled(25, 0);
    final lanes = _rate ~/ 8;
    for (var offset = 0; offset < paddedLen; offset += _rate) {
      for (var i = 0; i < lanes; i++) {
        var lane = 0;
        for (var j = 0; j < 8; j++) {
          lane |= padded[offset + 8 * i + j] << (8 * j);
        }
        state[i] ^= lane;
      }
      _keccakF(state);
    }

    final out = Uint8List(32);
    for (var i = 0; i < 4; i++) {
      final v = state[i];
      for (var j = 0; j < 8; j++) {
        out[8 * i + j] = (v >>> (8 * j)) & 0xFF;
      }
    }
    return out;
  }

  /// 返回 64 位小写十六进制摘要字符串。
  static String hash(List<int> input) => digest(input)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
}
