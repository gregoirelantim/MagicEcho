/// Google OAuth client ids of the "magicecho" Google Cloud project (public
/// identifiers, not secrets). The server accepts tokens for these audiences.
abstract final class OAuthConfig {
  /// iOS client (bundle com.magicecho.magicEcho).
  static const googleIosClientId = '1025632531611-hp9e9o1clea43sl62l54ohiuhhr6774a.apps.googleusercontent.com';

  /// Web client: the audience of the ID tokens sent to our server.
  static const googleServerClientId = '1025632531611-cdl7e547ctq9296fhaiffb426s2u1hu4.apps.googleusercontent.com';
}
