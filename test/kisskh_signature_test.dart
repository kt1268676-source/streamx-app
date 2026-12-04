import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/services/video/kisskh_signature.dart';

/// Known-good values captured from the live KissKH web player
/// (`_0x54b991(...)` in `common.js`) for episode `189898`.
const String _videoKey =
    '7EF80EA4E175BB7BEB916EF653B04701D50954553684DC1AA1DEC1F1373C8FFD'
    '056C23181A02272165D0783D1F43040DB5AF73C2AFBB42B13FC7DCE49567D7B662'
    '887BDF3B230692E1F86DA2AD43953821474EFA03271DB766282BD18A660DF14E1D0'
    '12A392DD907CEDB26527C12C1E7CAE44AB9FDA43AA0F36F4FDD5A3AFC23';

const String _subtitleKey =
    'D5A8549E4AA76FB4B62D622E8FB126D32FE0C669B5322C330EDE0A81EFB50EDE'
    '655C2C3F78185F2AF563B82642A6C0CF2D59A53AC03FAA79033E2C09762805F1AF'
    '2C06571C2BF2D636DB17DD58D5B6DC2233E7030398B672B416F345CF0B286C9D95'
    '27303562C13817D1A0C3BFB85C105CD14CC87626A7090CF7D4DC072DCF0D';

void main() {
  group('KissKhSignature', () {
    test('videoKey matches the live player for episode 189898', () {
      expect(KissKhSignature.videoKey(189898), _videoKey);
    });

    test('subtitleKey matches the live player for episode 189898', () {
      expect(KissKhSignature.subtitleKey(189898), _subtitleKey);
    });

    test('keys are deterministic and uppercase hex', () {
      final String key = KissKhSignature.videoKey(189898);
      expect(KissKhSignature.videoKey(189898), key);
      expect(key, matches(RegExp(r'^[0-9A-F]+$')));
    });
  });
}
