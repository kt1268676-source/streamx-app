/// KissKH request-signature generator.
///
/// The KissKH web player signs every episode request with a `kkey` derived
/// from the episode id and six fixed app constants. The original algorithm
/// lives in the site's `common.js`; this is a faithful pure-Dart port so the
/// app can call the real episode endpoint without a webview.
///
/// Notes on the port:
///  - the pre-hash in the original JavaScript is **not** truncated to 32
///    bits (the `<<` truncates, but the following subtraction does not), so
///    it can be a large negative number. Reproducing that quirk exactly is
///    required — a plain 32-bit hash produces a different key.
///  - the cipher is standard AES-128 in CBC mode with a fixed non-zero IV
///    and a hard-coded expanded key schedule (the key bytes cannot be
///    recovered from the schedule because the schedule is non-standard).
final class KissKhSignature {
  const KissKhSignature._();

  static const String _appVersion = '2.8.10';
  static const String _videoGuid = '62f176f3bb1b5b8e70e39932ad34a0c7';
  static const String _subtitleGuid = 'VgV52sWhwvBSf8BsM3BRY9weWiiCbtGp';
  static const int _platformVersion = 4830201;
  static const String _appName = 'kisskh';

  /// Signature for `GET /api/DramaList/Episode/<episodeId>.png`.
  static String videoKey(int episodeId) => _key(episodeId, _videoGuid);

  /// Signature for `GET /api/Sub/<episodeId>`.
  static String subtitleKey(int episodeId) => _key(episodeId, _subtitleGuid);

  static String _key(int episodeId, String guid) {
    final List<String> parts = <String>[
      '',
      '$episodeId',
      '',
      'mg3c3b04ba',
      _appVersion,
      guid,
      '$_platformVersion',
      _appName,
      _appName.toLowerCase(),
      _appName,
      _appName,
      _appName,
      _appName,
      '00',
      '',
    ];

    final int hash = _javaScriptHash(parts.join('|'));
    parts.insert(1, '$hash');

    String data = parts.join('|');
    final int pad = 16 - (data.length % 16);
    data += List<String>.filled(pad, String.fromCharCode(pad)).join();

    final List<int> words = List<int>.filled((data.length + 3) >> 2, 0);
    for (int i = 0; i < data.length; i++) {
      final int shift = 24 - (i % 4) * 8;
      words[i >> 2] =
          (words[i >> 2] | ((data.codeUnitAt(i) & 0xFF) << shift)) &
              0xFFFFFFFF;
    }

    final _AesTables tables = _AesTables.instance;
    for (int pos = 0; pos < words.length; pos += 4) {
      _encryptBlock(words, pos, tables);
    }

    final StringBuffer hex = StringBuffer();
    for (int i = 0; i < data.length; i++) {
      final int shift = 24 - (i % 4) * 8;
      final int byte = (words[i >> 2] >> shift) & 0xFF;
      hex.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return hex.toString().toUpperCase();
  }

  /// Mirrors the original `(_0x109c6f << 5) - _0x109c6f + charCode`.
  static int _javaScriptHash(String input) {
    int hash = 0;
    for (final int code in input.codeUnits) {
      final int shifted = _toInt32(_toInt32(hash) << 5);
      hash = shifted - hash + code;
    }
    return hash;
  }

  static int _toInt32(int value) {
    final int unsigned = value & 0xFFFFFFFF;
    return unsigned >= 0x80000000
        ? unsigned - 0x100000000
        : unsigned;
  }

  static void _encryptBlock(List<int> words, int pos, _AesTables tables) {
    final List<int> previous = pos == 0
        ? _iv
        : <int>[words[pos - 4], words[pos - 3], words[pos - 2], words[pos - 1]];
    for (int i = 0; i < 4; i++) {
      words[pos + i] = (words[pos + i] ^ previous[i]) & 0xFFFFFFFF;
    }

    int t0 = (words[pos] ^ _roundKeys[0]) & 0xFFFFFFFF;
    int t1 = (words[pos + 1] ^ _roundKeys[1]) & 0xFFFFFFFF;
    int t2 = (words[pos + 2] ^ _roundKeys[2]) & 0xFFFFFFFF;
    int t3 = (words[pos + 3] ^ _roundKeys[3]) & 0xFFFFFFFF;

    int keyIndex = 4;
    for (int round = 1; round < 10; round++) {
      final int a = (tables.t0[t0 >> 24] ^
              tables.t1[(t1 >> 16) & 0xFF] ^
              tables.t2[(t2 >> 8) & 0xFF] ^
              tables.t3[t3 & 0xFF] ^
              _roundKeys[keyIndex++]) &
          0xFFFFFFFF;
      final int b = (tables.t0[t1 >> 24] ^
              tables.t1[(t2 >> 16) & 0xFF] ^
              tables.t2[(t3 >> 8) & 0xFF] ^
              tables.t3[t0 & 0xFF] ^
              _roundKeys[keyIndex++]) &
          0xFFFFFFFF;
      final int c = (tables.t0[t2 >> 24] ^
              tables.t1[(t3 >> 16) & 0xFF] ^
              tables.t2[(t0 >> 8) & 0xFF] ^
              tables.t3[t1 & 0xFF] ^
              _roundKeys[keyIndex++]) &
          0xFFFFFFFF;
      final int d = (tables.t0[t3 >> 24] ^
              tables.t1[(t0 >> 16) & 0xFF] ^
              tables.t2[(t1 >> 8) & 0xFF] ^
              tables.t3[t2 & 0xFF] ^
              _roundKeys[keyIndex++]) &
          0xFFFFFFFF;
      t0 = a;
      t1 = b;
      t2 = c;
      t3 = d;
    }

    words[pos] = (((_sbox[t0 >> 24] << 24) |
                (_sbox[(t1 >> 16) & 0xFF] << 16) |
                (_sbox[(t2 >> 8) & 0xFF] << 8) |
                _sbox[t3 & 0xFF]) ^
            _roundKeys[keyIndex++]) &
        0xFFFFFFFF;
    words[pos + 1] = (((_sbox[t1 >> 24] << 24) |
                (_sbox[(t2 >> 16) & 0xFF] << 16) |
                (_sbox[(t3 >> 8) & 0xFF] << 8) |
                _sbox[t0 & 0xFF]) ^
            _roundKeys[keyIndex++]) &
        0xFFFFFFFF;
    words[pos + 2] = (((_sbox[t2 >> 24] << 24) |
                (_sbox[(t3 >> 16) & 0xFF] << 16) |
                (_sbox[(t0 >> 8) & 0xFF] << 8) |
                _sbox[t1 & 0xFF]) ^
            _roundKeys[keyIndex++]) &
        0xFFFFFFFF;
    words[pos + 3] = (((_sbox[t3 >> 24] << 24) |
                (_sbox[(t0 >> 16) & 0xFF] << 16) |
                (_sbox[(t1 >> 8) & 0xFF] << 8) |
                _sbox[t2 & 0xFF]) ^
            _roundKeys[keyIndex]) &
        0xFFFFFFFF;
  }
}

const List<int> _iv = <int>[0x01504AF3, 0x56E619CF, 0x2E42BBA6, 0x8C3F70F9];

/// Hard-coded expanded AES-128 key schedule from the upstream player.
const List<int> _roundKeys = <int>[
  0x4F6BDAA3, 0x9E2F8CB0, 0x7F5E722D, 0x9EDEF314,
  0x536620A8, 0xCD49AC18, 0xB217DE35, 0x2CC92D21,
  0x8CBEDDD9, 0x41F771C1, 0xF3E0AFF4, 0xDF2982D5,
  0x2DADDE47, 0x6C5AAF86, 0x9FBA0072, 0x409382A7,
  0xF9BE824E, 0x95E42DC8, 0x0A5E2DBA, 0x4ACDAF1D,
  0x54C72698, 0xC1230B50, 0xCB7D26EA, 0x81B089F7,
  0x93604E94, 0x524345C4, 0x993E632E, 0x188EEAD9,
  0xCAE77B39, 0x98A43EFD, 0x019A5DD3, 0x1914B70A,
  0xB04E1CED, 0x28EA2210, 0x29707FC3, 0x3064C8C9,
  0xE8A6C1E9, 0xC04CE3F9, 0xE93C9C3A, 0xD95854F3,
  0xB486CCDC, 0x74CA2F25, 0x9DF6B31F, 0x44AEE7EC,
];

const List<int> _sbox = <int>[
  0x63, 0x7C, 0x77, 0x7B, 0xF2, 0x6B, 0x6F, 0xC5,
  0x30, 0x01, 0x67, 0x2B, 0xFE, 0xD7, 0xAB, 0x76,
  0xCA, 0x82, 0xC9, 0x7D, 0xFA, 0x59, 0x47, 0xF0,
  0xAD, 0xD4, 0xA2, 0xAF, 0x9C, 0xA4, 0x72, 0xC0,
  0xB7, 0xFD, 0x93, 0x26, 0x36, 0x3F, 0xF7, 0xCC,
  0x34, 0xA5, 0xE5, 0xF1, 0x71, 0xD8, 0x31, 0x15,
  0x04, 0xC7, 0x23, 0xC3, 0x18, 0x96, 0x05, 0x9A,
  0x07, 0x12, 0x80, 0xE2, 0xEB, 0x27, 0xB2, 0x75,
  0x09, 0x83, 0x2C, 0x1A, 0x1B, 0x6E, 0x5A, 0xA0,
  0x52, 0x3B, 0xD6, 0xB3, 0x29, 0xE3, 0x2F, 0x84,
  0x53, 0xD1, 0x00, 0xED, 0x20, 0xFC, 0xB1, 0x5B,
  0x6A, 0xCB, 0xBE, 0x39, 0x4A, 0x4C, 0x58, 0xCF,
  0xD0, 0xEF, 0xAA, 0xFB, 0x43, 0x4D, 0x33, 0x85,
  0x45, 0xF9, 0x02, 0x7F, 0x50, 0x3C, 0x9F, 0xA8,
  0x51, 0xA3, 0x40, 0x8F, 0x92, 0x9D, 0x38, 0xF5,
  0xBC, 0xB6, 0xDA, 0x21, 0x10, 0xFF, 0xF3, 0xD2,
  0xCD, 0x0C, 0x13, 0xEC, 0x5F, 0x97, 0x44, 0x17,
  0xC4, 0xA7, 0x7E, 0x3D, 0x64, 0x5D, 0x19, 0x73,
  0x60, 0x81, 0x4F, 0xDC, 0x22, 0x2A, 0x90, 0x88,
  0x46, 0xEE, 0xB8, 0x14, 0xDE, 0x5E, 0x0B, 0xDB,
  0xE0, 0x32, 0x3A, 0x0A, 0x49, 0x06, 0x24, 0x5C,
  0xC2, 0xD3, 0xAC, 0x62, 0x91, 0x95, 0xE4, 0x79,
  0xE7, 0xC8, 0x37, 0x6D, 0x8D, 0xD5, 0x4E, 0xA9,
  0x6C, 0x56, 0xF4, 0xEA, 0x65, 0x7A, 0xAE, 0x08,
  0xBA, 0x78, 0x25, 0x2E, 0x1C, 0xA6, 0xB4, 0xC6,
  0xE8, 0xDD, 0x74, 0x1F, 0x4B, 0xBD, 0x8B, 0x8A,
  0x70, 0x3E, 0xB5, 0x66, 0x48, 0x03, 0xF6, 0x0E,
  0x61, 0x35, 0x57, 0xB9, 0x86, 0xC1, 0x1D, 0x9E,
  0xE1, 0xF8, 0x98, 0x11, 0x69, 0xD9, 0x8E, 0x94,
  0x9B, 0x1E, 0x87, 0xE9, 0xCE, 0x55, 0x28, 0xDF,
  0x8C, 0xA1, 0x89, 0x0D, 0xBF, 0xE6, 0x42, 0x68,
  0x41, 0x99, 0x2D, 0x0F, 0xB0, 0x54, 0xBB, 0x16,
];

final class _AesTables {
  const _AesTables._(this.t0, this.t1, this.t2, this.t3);

  final List<int> t0;
  final List<int> t1;
  final List<int> t2;
  final List<int> t3;

  static final _AesTables instance = _build();

  static _AesTables _build() {
    final List<int> t0 = List<int>.filled(256, 0);
    final List<int> t1 = List<int>.filled(256, 0);
    final List<int> t2 = List<int>.filled(256, 0);
    final List<int> t3 = List<int>.filled(256, 0);

    for (int i = 0; i < 256; i++) {
      final int s = _sbox[i];
      final int s2 = _xtime(s);
      final int s3 = s2 ^ s;
      final int word = (s2 << 24) | (s << 16) | (s << 8) | s3;
      t0[i] = word & 0xFFFFFFFF;
      // The upstream tables are rotations of `word` to the RIGHT.
      t1[i] = ((word >> 8) | (word << 24)) & 0xFFFFFFFF;
      t2[i] = ((word >> 16) | (word << 16)) & 0xFFFFFFFF;
      t3[i] = ((word >> 24) | (word << 8)) & 0xFFFFFFFF;
    }

    return _AesTables._(t0, t1, t2, t3);
  }

  static int _xtime(int value) =>
      ((value << 1) ^ ((value & 0x80) != 0 ? 0x1B : 0)) & 0xFF;
}
