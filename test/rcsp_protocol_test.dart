import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hoco_ew85/protocol/jieli_adv_parser.dart';
import 'package:hoco_ew85/protocol/jieli_auth.dart';
import 'package:hoco_ew85/protocol/jieli_rcsp.dart';

void main() {
  group('JieliAuth', () {
    test('encryptedChallenge produces deterministic 17-byte 0x01 response', () {
      final challenge = Uint8List.fromList([
        0x00,
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16,
      ]);
      final response = JieliAuth.encryptedChallenge(challenge);
      expect(response.length, 17);
      expect(response[0], 0x01);
      expect(JieliAuth.verifyResponse(challenge, response), isTrue);
    });

    test('verifyResponse rejects tampered response', () {
      final challenge = Uint8List.fromList([
        0x00,
        ...List<int>.generate(16, (i) => i + 10),
      ]);
      final response = JieliAuth.encryptedChallenge(challenge);
      final tampered = Uint8List.fromList(response)..[5] ^= 0xFF;
      expect(JieliAuth.verifyResponse(challenge, tampered), isFalse);
    });
  });

  group('JieliRcspCodec & Parser', () {
    test('encodes GetADVInfo and decodes fragmented response', () {
      final codec = JieliRcspCodec();
      final frame = codec.getAdvInfo();
      expect(
        JieliRcspCodec.toHex(frame),
        'FE DC BA C0 C1 00 05 01 FF FF FF FF EF',
      );

      // Build response frame: status=0, sn=1, LTV battery [L=95%, R=88% charging, Box=60%]
      final respFrame = [
        0xFE, 0xDC, 0xBA, 0x00, 0xC1, 0x00, 0x07,
        0x00, 0x01, // status=0, sn=1
        0x04, 0x00, 95, 0x80 | 88, 60, // LTV battery
        0xEF,
      ];

      final parser = RcspStreamParser();
      expect(parser.feed(respFrame.sublist(0, 6)), isEmpty);
      final packets = parser.feed(respFrame.sublist(6));
      expect(packets.length, 1);

      final state = Ew85DeviceState();
      state.applyPacket(packets.first);
      expect(state.leftBattery?.level, 95);
      expect(state.leftBattery?.isCharging, isFalse);
      expect(state.rightBattery?.level, 88);
      expect(state.rightBattery?.isCharging, isTrue);
      expect(state.caseBattery?.level, 60);
    });

    test('sets ANC mode, EQ gains, and touch key mapping', () {
      final codec = JieliRcspCodec();
      final ancFrame = codec.setVoiceMode(AncMode.anc);
      expect(ancFrame.sublist(0, 5), [0xFE, 0xDC, 0xBA, 0xC0, 0x08]);

      final eqFrame = codec.setEq([3, -2, 0, 1, 2, 0, -1, 4, 5, 2], modeId: 6);
      // payload contains signed -2 as 0xFE
      expect(eqFrame.contains(0xFE), isTrue);

      final keyFrame = codec.setKeySetting(1, KeyAction.doubleTap, KeyFunction.nextTrack);
      // LTV: len=4, type=2, ear=1, action=2, fn=4
      expect(keyFrame.sublist(8, 13), [0x04, 0x02, 0x01, 0x02, 0x04]);
    });
  });

  group('JieliAdvPacket', () {
    test('parses JieLi TWS manufacturer data for Pop-up', () {
      // companyId 0x05D6, UID=0x0001, PID=0x0085, TWS v1 (0x21), MAC(6), status=1, L=90, R=85+chg, Box=70, seq=3
      final payload = [
        0x01, 0x00, // UID
        0x85, 0x00, // PID
        0x21, // deviceType=2 (TWS), ver=1
        0x11, 0x22, 0x33, 0x44, 0x55, 0x66, // EDR MAC
        0x01, // status: unbonded/popup
        90, // L 90%
        0x80 | 85, // R 85% charging
        70, // Box 70%
        0x03, // seq
      ];
      final parsed = JieliAdvPacket.parse(0x05D6, payload);
      expect(parsed, isNotNull);
      expect(parsed!.deviceType, 2);
      expect(parsed.leftBattery?.level, 90);
      expect(parsed.rightBattery?.level, 85);
      expect(parsed.rightBattery?.isCharging, isTrue);
      expect(parsed.caseBattery?.level, 70);
      expect(parsed.seq, 3);
    });

    test('parses Apple 0x004C Proximity Pairing packet for Pop-up', () {
      final applePayload = [
        0x07, 0x19, 0x01, 0x02, 0x20, 0x01,
        0x98, // L=90%, R=80%
        0x27, // R charging (bit 1), case=70%
        0x04,
      ];
      final parsed = JieliAdvPacket.parse(0x004C, applePayload);
      expect(parsed, isNotNull);
      expect(parsed!.isAppleProximitySpoof, isTrue);
      expect(parsed.leftBattery?.level, 90);
      expect(parsed.rightBattery?.level, 80);
      expect(parsed.rightBattery?.isCharging, isTrue);
      expect(parsed.caseBattery?.level, 70);
    });
  });
}
