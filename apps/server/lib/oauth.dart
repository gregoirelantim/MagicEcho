import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Identity proven by an Apple or Google ID token.
class OAuthIdentity {
  final String provider; // 'apple' | 'google'
  final String subject; // stable user id at the provider
  final String? email;
  final bool emailVerified;
  final String? name;
  OAuthIdentity(this.provider, this.subject, this.email, this.emailVerified, this.name);
}

class OAuthError implements Exception {
  final String message;
  OAuthError(this.message);
  @override
  String toString() => message;
}

/// Verifies "Sign in with Apple" / Google Sign-In ID tokens (RS256 JWTs)
/// against the providers' published keys.
///
/// Config (env):
///   MAGICECHO_APPLE_AUDIENCES  bundle ids (default com.magicecho.magicEcho)
///   MAGICECHO_GOOGLE_CLIENT_IDS  OAuth client ids allowed as audience
class OAuthVerifier {
  final List<String> appleAudiences;
  final List<String> googleAudiences;
  final Map<String, _Jwks> _jwks = {};

  OAuthVerifier({required this.appleAudiences, required this.googleAudiences});

  factory OAuthVerifier.fromEnv() {
    List<String> list(String key, String def) => (Platform.environment[key] ?? def)
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return OAuthVerifier(
      appleAudiences: list('MAGICECHO_APPLE_AUDIENCES', 'com.magicecho.magicEcho'),
      // Public client ids of the magicecho Google project (web, iOS, Android).
      googleAudiences: list(
          'MAGICECHO_GOOGLE_CLIENT_IDS',
          '1025632531611-cdl7e547ctq9296fhaiffb426s2u1hu4.apps.googleusercontent.com,'
              '1025632531611-hp9e9o1clea43sl62l54ohiuhhr6774a.apps.googleusercontent.com,'
              '1025632531611-crh943l8l0nd6hvo1h2hga313g3qd33a.apps.googleusercontent.com'),
    );
  }

  bool get googleEnabled => googleAudiences.isNotEmpty;

  static const _appleKeys = 'https://appleid.apple.com/auth/keys';
  static const _googleKeys = 'https://www.googleapis.com/oauth2/v3/certs';

  Future<OAuthIdentity> verify(String provider, String token) async {
    final parts = token.split('.');
    if (parts.length != 3) throw OAuthError('Jeton invalide.');
    final header = jsonDecode(utf8.decode(_b64(parts[0]))) as Map<String, dynamic>;
    final claims = jsonDecode(utf8.decode(_b64(parts[1]))) as Map<String, dynamic>;
    if (header['alg'] != 'RS256') throw OAuthError('Algorithme de jeton refusé.');
    final kid = header['kid'] as String? ?? '';

    final String keysUrl;
    final List<String> issuers;
    final List<String> audiences;
    switch (provider) {
      case 'apple':
        keysUrl = _appleKeys;
        issuers = const ['https://appleid.apple.com'];
        audiences = appleAudiences;
      case 'google':
        if (!googleEnabled) throw OAuthError('Connexion Google pas encore configurée sur ce serveur.');
        keysUrl = _googleKeys;
        issuers = const ['accounts.google.com', 'https://accounts.google.com'];
        audiences = googleAudiences;
      default:
        throw OAuthError('Fournisseur inconnu.');
    }

    final key = await _key(keysUrl, kid);
    if (!_verifyRs256(key, utf8.encode('${parts[0]}.${parts[1]}'), _b64(parts[2]))) {
      throw OAuthError('Signature du jeton invalide.');
    }
    if (!issuers.contains(claims['iss'])) throw OAuthError('Émetteur du jeton invalide.');
    final aud = claims['aud'];
    final auds = aud is List ? aud.cast<String>() : [aud as String? ?? ''];
    if (!auds.any(audiences.contains)) throw OAuthError('Jeton destiné à une autre application.');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final exp = (claims['exp'] as num?)?.toInt() ?? 0;
    if (exp < now - 60) throw OAuthError('Jeton expiré : réessaie.');
    final sub = claims['sub'] as String? ?? '';
    if (sub.isEmpty) throw OAuthError('Jeton sans identifiant.');
    final ev = claims['email_verified'];
    return OAuthIdentity(
      provider,
      sub,
      claims['email'] as String?,
      ev == true || ev == 'true',
      claims['name'] as String? ?? claims['given_name'] as String?,
    );
  }

  /// Tests: provide keys without fetching them.
  void addTestKey(String provider, String kid, RSAPublicKey key) {
    final url = provider == 'apple' ? _appleKeys : _googleKeys;
    _jwks[url] = _Jwks({...?_jwks[url]?.keys, kid: key}, DateTime.now());
  }

  Future<RSAPublicKey> _key(String url, String kid) async {
    var set = _jwks[url];
    final stale = set == null || DateTime.now().difference(set.fetched).inHours >= 6;
    if (stale || !set.keys.containsKey(kid)) {
      set = await _fetch(url);
      _jwks[url] = set;
    }
    final k = set.keys[kid];
    if (k == null) throw OAuthError('Clé de signature inconnue.');
    return k;
  }

  static Future<_Jwks> _fetch(String url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close().timeout(const Duration(seconds: 10));
      final body = await res.transform(utf8.decoder).join();
      final keys = <String, RSAPublicKey>{};
      for (final k in (jsonDecode(body) as Map<String, dynamic>)['keys'] as List) {
        final m = k as Map<String, dynamic>;
        if (m['kty'] != 'RSA') continue;
        keys[m['kid'] as String] = RSAPublicKey(_bigInt(_b64(m['n'] as String)), _bigInt(_b64(m['e'] as String)));
      }
      return _Jwks(keys, DateTime.now());
    } finally {
      client.close();
    }
  }

  static bool _verifyRs256(RSAPublicKey key, List<int> data, Uint8List sig) {
    final signer = RSASigner(SHA256Digest(), '0609608648016503040201')..init(false, PublicKeyParameter<RSAPublicKey>(key));
    try {
      return signer.verifySignature(Uint8List.fromList(data), RSASignature(sig));
    } catch (_) {
      return false;
    }
  }

  static Uint8List _b64(String s) => base64Url.decode(base64Url.normalize(s));

  static BigInt _bigInt(Uint8List bytes) {
    var r = BigInt.zero;
    for (final b in bytes) {
      r = (r << 8) | BigInt.from(b);
    }
    return r;
  }
}

class _Jwks {
  final Map<String, RSAPublicKey> keys;
  final DateTime fetched;
  _Jwks(this.keys, this.fetched);
}
