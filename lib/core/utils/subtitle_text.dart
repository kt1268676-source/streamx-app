import 'dart:convert';
import 'dart:typed_data';

/// Subtitle payload normalization for the player.
///
/// Providers hand the player either WebVTT or SRT. Some hosts additionally
/// encrypt each SRT cue's text with AES-128-CBC and base64-encode it (KissKH
/// does this for every subtitle file it serves). The player must render the
/// real text, so this helper:
///
///  1. returns WebVTT payloads untouched;
///  2. converts SRT to WebVTT (comma → dot timestamps);
///  3. transparently decrypts base64 AES-CBC cue text when it detects it.
///
/// Detection is content-based, so an unencrypted SRT still converts and an
/// encrypted cue that fails every known key falls back to its original text
/// instead of breaking playback.
final class SubtitleText {
  const SubtitleText._();

  /// AES-128-CBC key/IV pairs used by KissKH's subtitle encoder. The site
  /// rotates between them (`a1`/`a2`/`a3` helpers in its player script), so
  /// decryption tries each in turn and validates the result as UTF-8 text.
  static const List<_CipherSpec> _specs = <_CipherSpec>[
    _CipherSpec(
      key: '8056483646328763',
      iv: '6852612370185273',
    ),
    _CipherSpec(
      key: 'AmSmZVcH93UQUezi',
      iv: 'ReBKWW8cqdjPEnF6',
    ),
    _CipherSpec(
      key: 'sWODXX04QRTkHdlZ',
      iv: '8pwhapJeC4hrS9hO',
    ),
  ];

  /// Returns a WebVTT document for [raw] (VTT passthrough or SRT conversion).
  static String toWebVtt(String raw) {
    final String text = raw.replaceFirst('\uFEFF', '');
    if (text.trimLeft().startsWith('WEBVTT')) return text;
    return _srtToVtt(text);
  }

  static String _srtToVtt(String srt) {
    final StringBuffer output = StringBuffer('WEBVTT\n\n');
    final Iterable<String> blocks = srt
        .replaceAll('\r\n', '\n')
        .split(RegExp(r'\n{2,}'))
        .map((String block) => block.trim())
        .where((String block) => block.isNotEmpty);

    for (final String block in blocks) {
      final List<String> lines = block.split('\n');
      if (lines.isEmpty) continue;

      int timingIndex = 0;
      if (RegExp(r'^\d+$').hasMatch(lines.first.trim())) {
        timingIndex = 1;
      }
      if (timingIndex >= lines.length) continue;

      final String timing = lines[timingIndex].trim();
      if (!timing.contains('-->')) continue;

      final List<String> textLines = <String>[
        for (final String line in lines.skip(timingIndex + 1))
          _decodeCueLine(line),
      ]..removeWhere((String line) => line.trim().isEmpty);
      if (textLines.isEmpty) continue;

      output
        ..writeln(timing.replaceAll(',', '.'))
        ..writeln(textLines.join('\n'))
        ..writeln();
    }

    return output.toString();
  }

  static String _decodeCueLine(String line) {
    final String trimmed = line.trim();
    if (!_looksEncrypted(trimmed)) return line;
    final String? decoded = _tryDecrypt(trimmed);
    if (decoded == null) return line;
    return decoded.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  }

  static bool _looksEncrypted(String value) {
    if (value.length < 32 || value.length % 4 != 0) return false;
    return RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(value);
  }

  static String? _tryDecrypt(String value) {
    Uint8List cipher;
    try {
      cipher = base64.decode(value);
    } on FormatException {
      return null;
    }
    if (cipher.isEmpty || cipher.length % 16 != 0) return null;

    for (final _CipherSpec spec in _specs) {
      try {
        final Uint8List plain = _aesCbcDecrypt(cipher, spec.keyBytes, spec.ivBytes);
        final String? text = _unpad(plain);
        if (text != null && _isText(text)) return text;
      } on Object {
        // Wrong key: try the next scheme.
      }
    }
    return null;
  }

  static String? _unpad(Uint8List data) {
    if (data.isEmpty || data.length % 16 != 0) return null;
    final int pad = data.last;
    if (pad < 1 || pad > 16 || pad > data.length) return null;
    for (int i = data.length - pad; i < data.length; i++) {
      if (data[i] != pad) return null;
    }
    try {
      return utf8.decode(data.sublist(0, data.length - pad));
    } on FormatException {
      return null;
    }
  }

  /// Rejects garbage that happened to pass PKCS#7 padding by chance.
  static bool _isText(String value) {
    if (value.isEmpty) return false;
    for (final int rune in value.runes) {
      if (rune == 0xFFFD) return false;
      if (rune < 0x20 && rune != 0x0A && rune != 0x0D && rune != 0x09) {
        return false;
      }
    }
    return true;
  }

  // --- AES-128-CBC (standard AES; the key schedule is standard here) ------

  static Uint8List _aesCbcDecrypt(
    Uint8List data,
    Uint8List key,
    Uint8List iv,
  ) {
    final Uint8List roundKeys = _expandKey(key);
    final Uint8List output = Uint8List(data.length);
    final Uint8List previous = Uint8List.fromList(iv);

    for (int offset = 0; offset < data.length; offset += 16) {
      final Uint8List cipherBlock =
          Uint8List.sublistView(data, offset, offset + 16);
      final Uint8List state = Uint8List.fromList(cipherBlock);

      _decryptBlock(state, roundKeys);
      for (int i = 0; i < 16; i++) {
        output[offset + i] = state[i] ^ previous[i];
      }
      previous.setRange(0, 16, cipherBlock);
    }
    return output;
  }

  static Uint8List _expandKey(Uint8List key) {
    const List<int> roundConstant = <int>[
      0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1B, 0x36,
    ];
    final Uint8List expanded = Uint8List(176)..setRange(0, 16, key);
    final Uint8List temp = Uint8List(4);
    int generated = 16;
    int rconIndex = 0;

    while (generated < 176) {
      temp.setRange(0, 4, expanded, generated - 4);

      if (generated % 16 == 0) {
        final int first = temp[0];
        temp[0] = temp[1];
        temp[1] = temp[2];
        temp[2] = temp[3];
        temp[3] = first;
        for (int i = 0; i < 4; i++) {
          temp[i] = _sbox[temp[i]];
        }
        temp[0] ^= roundConstant[rconIndex++];
      }

      for (int i = 0; i < 4; i++) {
        expanded[generated] = expanded[generated - 16] ^ temp[i];
        generated++;
      }
    }
    return expanded;
  }

  static void _decryptBlock(Uint8List state, Uint8List roundKeys) {
    _addRoundKey(state, roundKeys, 10);
    for (int round = 9; round >= 1; round--) {
      _invShiftRows(state);
      _invSubBytes(state);
      _addRoundKey(state, roundKeys, round);
      _invMixColumns(state);
    }
    _invShiftRows(state);
    _invSubBytes(state);
    _addRoundKey(state, roundKeys, 0);
  }

  static void _addRoundKey(Uint8List state, Uint8List roundKeys, int round) {
    final int base = round * 16;
    for (int i = 0; i < 16; i++) {
      state[i] ^= roundKeys[base + i];
    }
  }

  static void _invSubBytes(Uint8List state) {
    for (int i = 0; i < 16; i++) {
      state[i] = _inverseSbox[state[i]];
    }
  }

  static void _invShiftRows(Uint8List state) {
    // Column-major layout: index = row + 4 * column.
    final Uint8List copy = Uint8List.fromList(state);
    for (int row = 1; row < 4; row++) {
      for (int column = 0; column < 4; column++) {
        state[row + 4 * ((column + row) % 4)] = copy[row + 4 * column];
      }
    }
  }

  static void _invMixColumns(Uint8List state) {
    for (int column = 0; column < 4; column++) {
      final int i = column * 4;
      final int a0 = state[i];
      final int a1 = state[i + 1];
      final int a2 = state[i + 2];
      final int a3 = state[i + 3];

      state[i] = _gmul(a0, 14) ^ _gmul(a1, 11) ^ _gmul(a2, 13) ^ _gmul(a3, 9);
      state[i + 1] =
          _gmul(a0, 9) ^ _gmul(a1, 14) ^ _gmul(a2, 11) ^ _gmul(a3, 13);
      state[i + 2] =
          _gmul(a0, 13) ^ _gmul(a1, 9) ^ _gmul(a2, 14) ^ _gmul(a3, 11);
      state[i + 3] =
          _gmul(a0, 11) ^ _gmul(a1, 13) ^ _gmul(a2, 9) ^ _gmul(a3, 14);
    }
  }

  static int _gmul(int a, int b) {
    int product = 0;
    int value = a & 0xFF;
    int multiplier = b & 0xFF;
    while (multiplier != 0) {
      if (multiplier & 1 != 0) product ^= value;
      final bool high = value & 0x80 != 0;
      value = (value << 1) & 0xFF;
      if (high) value ^= 0x1B;
      multiplier >>= 1;
    }
    return product;
  }

  static final List<int> _inverseSbox = () {
    final List<int> inverse = List<int>.filled(256, 0);
    for (int i = 0; i < 256; i++) {
      inverse[_sbox[i]] = i;
    }
    return inverse;
  }();

  static const List<int> _sbox = <int>[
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
}

final class _CipherSpec {
  const _CipherSpec({required this.key, required this.iv});

  final String key;
  final String iv;

  Uint8List get keyBytes => Uint8List.fromList(utf8.encode(key));
  Uint8List get ivBytes => Uint8List.fromList(utf8.encode(iv));
}
