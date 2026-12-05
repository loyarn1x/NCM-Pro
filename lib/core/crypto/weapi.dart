import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/api.dart';
import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/block/modes/cbc.dart';

/// 网易云 weapi 加密实现（自研，无第三方接口依赖）。
///
/// 流程（与网页端一致）：
/// 1. text = JSON(params)
/// 2. secretKey = 16 位随机串后**反转**
/// 3. params = base64(AES(base64(AES(text, 固定key, iv)), secretKey, iv))
/// 4. encSecKey = hex(RSA(secretKey))
/// 5. POST form: params 与 encSecKey 两个独立字段
class Weapi {
  Weapi._();

  static const _aesKey = '0CoJUm6Qyw8W8jud';
  static const _iv = '0102030405060708';
  static const _pubExponent = 65537;
  static const _pubModulus =
      '00e0b509f6259df8642dbc35662901477df22677ec152b5ff68ace615bb7b725152b3ab17a876aea8a5aa76d2e417629ec4ee341f56135fccf695280104e0312ecbda92557c93870114af6c9d05c4f7f0c3685b7a46bee255932575cce10b424d813cfe4875d3e82047b97ddef52741d546b8e289dc6935b3ece0462db0a22b8e7';

  static final _rng = Random.secure();

  /// 生成 weapi POST 的两个表单字段（已 urlencoded）。
  static ({String params, String encSecKey}) encodeParams(
      Map<String, dynamic> params) {
    final text = jsonEncode(params);
    final skey = _randomString(16);
    // AES 第二层用原始密钥；RSA 用反转后的密钥（网页端约定）。
    final encText = _aesCbcB64(_aesCbcB64(text, _aesKey, _iv), skey, _iv);
    final encSecKey = _rsaHex(String.fromCharCodes(skey.codeUnits.reversed));
    return (
      params: Uri.encodeQueryComponent(encText),
      encSecKey: Uri.encodeQueryComponent(encSecKey),
    );
  }

  /// 手机号密码的 MD5（小写 hex）。
  static String md5Hex(String input) =>
      md5.convert(utf8.encode(input)).toString();

  static String _randomString(int len) {
    const chars = '0123456789abcdefgl';
    return List.generate(len, (_) => chars[_rng.nextInt(chars.length)]).join();
  }

  /// AES-128-CBC + PKCS7 → base64。
  static String _aesCbcB64(String plain, String key, String iv) {
    final data = Uint8List.fromList(utf8.encode(plain));
    final padLen = 16 - (data.length % 16);
    final padded = Uint8List(data.length + padLen)
      ..setAll(0, data)
      ..fillRange(data.length, data.length + padLen, padLen);
    final cbc = CBCBlockCipher(AESEngine())
      ..init(
        true,
        ParametersWithIV(
          KeyParameter(Uint8List.fromList(utf8.encode(key))),
          Uint8List.fromList(utf8.encode(iv)),
        ),
      );
    final out = Uint8List(padded.length);
    for (var off = 0; off < padded.length; off += 16) {
      out.setAll(off, cbc.process(padded.sublist(off, off + 16)));
    }
    return base64Encode(out);
  }

  /// 朴素 RSA（公钥固定，e=65537）→ 256 位 hex。
  static String _rsaHex(String data) {
    final n = BigInt.parse(_pubModulus, radix: 16);
    var m = BigInt.zero;
    for (final b in utf8.encode(data)) {
      m = (m << 8) | BigInt.from(b);
    }
    final c = m.modPow(BigInt.from(_pubExponent), n);
    var hex = c.toRadixString(16);
    while (hex.length < 256) {
      hex = '0$hex';
    }
    return hex;
  }
}
