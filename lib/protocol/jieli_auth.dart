import 'dart:math';
import 'dart:typed_data';

/// Portable JieLi RCSP mutual authentication (SAFER+ E1 transform).
///
/// Compatible with JL AC69xx / AC70xx (including AC7003 used in Hoco EW85).
class JieliAuth {
  static final Uint8List defaultKey = Uint8List.fromList([
    0x06, 0x77, 0x5f, 0x87, 0x91, 0x8d, 0xd4, 0x23,
    0x00, 0x5d, 0xf1, 0xd8, 0xcf, 0x0c, 0x14, 0x2b,
  ]);

  static final Uint8List _address = Uint8List.fromList([
    0x11, 0x22, 0x33, 0x33, 0x22, 0x11,
  ]);

  /// RCSP frame to reset auth state on the earbuds (opcode 0x06).
  static final Uint8List resetPacket = Uint8List.fromList([
    0xfe, 0xdc, 0xba, 0xc0, 0x06, 0x00, 0x02, 0x00, 0x01, 0xef,
  ]);

  /// Auth pass confirmation packet (`\x02pass`).
  static final Uint8List passPacket = Uint8List.fromList([
    0x02, 0x70, 0x61, 0x73, 0x73,
  ]);

  static const List<int> _perm = [
    8, 11, 12, 15, 2, 1, 6, 5, 10, 9, 14, 13, 0, 7, 4, 3,
  ];

  static const List<int> _constants = [
    233, 229, 223, 193, 179, 167, 149, 131,
    233, 229, 223, 193, 179, 167, 149, 131,
  ];

  static final List<int> _exp = _buildExp();
  static final List<int> _log = _buildLog(_exp);

  static List<int> _buildExp() {
    final exp = List<int>.filled(256, 0);
    var v = 1;
    for (var i = 0; i < 256; i++) {
      exp[i] = v % 256;
      v = (v * 45) % 257;
    }
    return exp;
  }

  static List<int> _buildLog(List<int> exp) {
    final log = List<int>.filled(256, 0);
    for (var i = 0; i < 256; i++) {
      log[exp[i]] = i;
    }
    return log;
  }

  static List<List<int>> _keys(List<int> key) {
    var xorAll = 0;
    for (final b in key) {
      xorAll ^= b;
    }
    var work = [...key, xorAll];
    final keys = <List<int>>[List<int>.from(key)];
    for (var j = 1; j < 17; j++) {
      work = work.map((b) => ((b << 3) | (b >> 5)) & 0xFF).toList();
      final roundKey = List<int>.generate(16, (i) {
        final idx1 = (j + i) % 17;
        final idx2 = (17 * (j + 1) + i + 1) % 256;
        return (work[idx1] + _exp[_exp[idx2]]) & 0xFF;
      });
      keys.add(roundKey);
    }
    return keys;
  }

  static List<int> _mix(List<int> data, List<int> key, {bool reverse = false}) {
    return List<int>.generate(16, (i) {
      final isXor = (((0x9999 >> i) & 1) != 0) != reverse;
      return (isXor ? (data[i] ^ key[i]) : (data[i] + key[i])) & 0xFF;
    });
  }

  static Uint8List _safer(List<int> input, List<List<int>> keys,
      {bool tweak = false}) {
    final initial = List<int>.from(input);
    var data = List<int>.from(input);
    for (var round = 0; round < 8; round++) {
      if (tweak && round == 2) {
        data = _mix(data, initial);
      }
      data = _mix(data, keys[round * 2]);
      data = List<int>.generate(16, (i) {
        return ((0x9999 >> i) & 1) != 0 ? _exp[data[i]] : _log[data[i]];
      });
      data = _mix(data, keys[round * 2 + 1], reverse: true);
      for (var layer = 0; layer < 4; layer++) {
        for (var i = 0; i < 16; i += 2) {
          final a = data[i];
          final b = data[i + 1];
          data[i] = (2 * a + b) & 0xFF;
          data[i + 1] = (a + b) & 0xFF;
        }
        if (layer < 3) {
          data = List<int>.generate(16, (i) => data[_perm[i]]);
        }
      }
    }
    return Uint8List.fromList(_mix(data, keys[16]));
  }

  /// Generates a 17-byte random auth challenge (`0x00` + 16 random bytes).
  static Uint8List createChallenge([Random? random]) {
    final rng = random ?? Random.secure();
    final bytes = Uint8List(17);
    bytes[0] = 0x00;
    for (var i = 1; i < 17; i++) {
      bytes[i] = rng.nextInt(256);
    }
    return bytes;
  }

  /// Computes the 17-byte encrypted challenge response (`0x01` + 16 bytes).
  static Uint8List encryptedChallenge(List<int> challenge, {List<int>? key}) {
    final effectiveKey = key ?? defaultKey;
    if (challenge.length != 17 ||
        challenge[0] != 0x00 ||
        effectiveKey.length != 16) {
      throw ArgumentError(
          'Authentication requires a 17-byte challenge (prefix 0x00) and 16-byte key');
    }
    final data = challenge.sublist(1);
    final first = _safer(data, _keys(effectiveKey));
    final combined = List<int>.generate(16, (i) {
      return ((first[i] ^ data[i]) + _address[i % 6]) & 0xFF;
    });
    final modified = List<int>.generate(16, (i) {
      final b = effectiveKey[i];
      const addIndices = {0, 2, 4, 6, 9, 11, 13, 15};
      return (addIndices.contains(i)
              ? (b + _constants[i])
              : (b ^ _constants[i])) &
          0xFF;
    });
    final second = _safer(combined, _keys(modified), tweak: true);
    return Uint8List.fromList([0x01, ...second]);
  }

  /// Checks if a device response matches our expected encrypted challenge.
  static bool verifyResponse(List<int> ourChallenge, List<int> deviceResponse,
      {List<int>? key}) {
    if (deviceResponse.length != 17 || deviceResponse[0] != 0x01) {
      return false;
    }
    final expected = encryptedChallenge(ourChallenge, key: key);
    for (var i = 0; i < 17; i++) {
      if (expected[i] != deviceResponse[i]) return false;
    }
    return true;
  }

  static bool isPassPacket(List<int> data) {
    if (data.length != passPacket.length) return false;
    for (var i = 0; i < passPacket.length; i++) {
      if (data[i] != passPacket[i]) return false;
    }
    return true;
  }
}
