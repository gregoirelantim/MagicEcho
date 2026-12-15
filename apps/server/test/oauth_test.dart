import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:magic_echo_server/oauth.dart';
import 'package:pointycastle/export.dart';
import 'package:test/test.dart';

/// Apple / Google ID tokens: signature, issuer, audience and expiry checks.
void main() {
  final rnd = FortunaRandom()
    ..seed(KeyParameter(Uint8List.fromList(List.generate(32, (_) => math.Random.secure().nextInt(256)))));
  final gen = RSAKeyGenerator()..init(ParametersWithRandom(RSAKeyGeneratorParameters(BigInt.from(65537), 2048, 64), rnd));
  final pair = gen.generateKeyPair();
  final pub = pair.publicKey as RSAPublicKey, priv = pair.privateKey as RSAPrivateKey;

  String b64(List<int> b) => base64Url.encode(b).replaceAll('=', '');
  String jwt(Map<String, Object?> claims, {String kid = 'k1'}) {
    final h = b64(utf8.encode(jsonEncode({'alg': 'RS256', 'kid': kid})));
    final p = b64(utf8.encode(jsonEncode(claims)));
    final signer = RSASigner(SHA256Digest(), '0609608648016503040201')..init(true, PrivateKeyParameter<RSAPrivateKey>(priv));
    final sig = signer.generateSignature(Uint8List.fromList(utf8.encode('$h.$p')));
    return '$h.$p.${b64(sig.bytes)}';
  }

  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  OAuthVerifier verifier() =>
      OAuthVerifier(appleAudiences: ['com.magicecho.magicEcho'], googleAudiences: ['web.apps.googleusercontent.com'])
        ..addTestKey('apple', 'k1', pub)
        ..addTestKey('google', 'k1', pub);

  test('valid Apple token', () async {
    final id = await verifier().verify('apple', jwt({
      'iss': 'https://appleid.apple.com', 'aud': 'com.magicecho.magicEcho', 'exp': now + 600, 'sub': 'apple-123',
      'email': 'x@privaterelay.appleid.com', 'email_verified': 'true',
    }));
    expect(id.subject, 'apple-123');
    expect(id.emailVerified, isTrue);
  });

  test('wrong audience, issuer, expiry or signature are refused', () async {
    final v = verifier();
    Future<void> bad(String provider, String token) =>
        expectLater(v.verify(provider, token), throwsA(isA<OAuthError>()));
    await bad('apple', jwt({'iss': 'https://appleid.apple.com', 'aud': 'other.app', 'exp': now + 600, 'sub': 's'}));
    await bad('apple', jwt({'iss': 'https://evil.example', 'aud': 'com.magicecho.magicEcho', 'exp': now + 600, 'sub': 's'}));
    await bad('apple', jwt({'iss': 'https://appleid.apple.com', 'aud': 'com.magicecho.magicEcho', 'exp': now - 3600, 'sub': 's'}));
    final ok = jwt({'iss': 'accounts.google.com', 'aud': 'web.apps.googleusercontent.com', 'exp': now + 600, 'sub': 'g'});
    final tampered = '${ok.substring(0, ok.lastIndexOf('.'))}.${b64(List.filled(256, 7))}';
    await bad('google', tampered);
    expect((await v.verify('google', ok)).subject, 'g');
  });
}
