import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/core/utils/subtitle_text.dart';

/// Ciphertexts captured from the live KissKH subtitle endpoint. Each cue's
/// text is AES-128-CBC + base64, and the site rotates between three
/// key/IV pairs.
const String _a1Cipher =
    '8SDXM2phcW+GaQEKsHBS27mj06iChhZpsf30cM3i3UR+KjvMrpyCfKZLhlnXD2Ta';
const String _a2Cipher =
    '6wPciyb5ZIGhB6inwlSVXrhBvvKBwxsqyPOAR/eJIxUdDZEEVxto9YCU66RlDE2tKRqCyr'
    'Z4s/yk6MsabrTuUw==';

void main() {
  group('SubtitleText.toWebVtt', () {
    test('passes WebVTT through unchanged', () {
      const String vtt = 'WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nHello\n';
      expect(SubtitleText.toWebVtt(vtt), vtt);
    });

    test('converts plain SRT timestamps and keeps text', () {
      const String srt = '1\r\n00:00:01,000 --> 00:00:02,500\r\nHello\r\n\r\n';
      final String vtt = SubtitleText.toWebVtt(srt);
      expect(vtt, startsWith('WEBVTT'));
      expect(vtt, contains('00:00:01.000 --> 00:00:02.500'));
      expect(vtt, contains('Hello'));
      expect(vtt, isNot(contains(',')));
    });

    test('decrypts an a1-scheme cue', () {
      final String srt =
          '1\r\n00:00:29,820 --> 00:00:33,980\r\n$_a1Cipher\r\n';
      final String vtt = SubtitleText.toWebVtt(srt);
      expect(vtt, contains('♪A beautiful place full of smiles♪'));
      expect(vtt, isNot(contains(_a1Cipher)));
    });

    test('decrypts an a2-scheme cue that spans two lines', () {
      final String srt =
          '1\r\n00:01:19,800 --> 00:01:22,960\r\n$_a2Cipher\r\n';
      final String vtt = SubtitleText.toWebVtt(srt);
      expect(
        vtt,
        contains('(Adapted from the novel\n"Counterattack" by Chai Ji Dan)'),
      );
      expect(vtt, isNot(contains(_a2Cipher)));
    });

    test('leaves undecryptable base64 text untouched', () {
      const String junk = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
      final String srt = '1\r\n00:00:01,000 --> 00:00:02,000\r\n$junk\r\n';
      expect(SubtitleText.toWebVtt(srt), contains(junk));
    });
  });
}
