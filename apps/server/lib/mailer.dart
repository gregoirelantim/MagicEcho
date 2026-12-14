import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Minimal SMTP sender for verification codes.
///
/// Configure with environment variables:
///   MAGICECHO_SMTP_HOST, MAGICECHO_SMTP_PORT (465 = TLS, 587 = STARTTLS),
///   MAGICECHO_SMTP_USER, MAGICECHO_SMTP_PASS, MAGICECHO_SMTP_FROM.
/// Without a host, codes are only written to the server log (development).
class Mailer {
  final String host;
  final int port;
  final String user;
  final String pass;
  final String from;
  final void Function(String) log;

  Mailer({required this.host, required this.port, required this.user, required this.pass, required this.from, required this.log});

  factory Mailer.fromEnv(void Function(String) log) {
    final e = Platform.environment;
    return Mailer(
      host: e['MAGICECHO_SMTP_HOST'] ?? '',
      port: int.tryParse(e['MAGICECHO_SMTP_PORT'] ?? '') ?? 465,
      user: e['MAGICECHO_SMTP_USER'] ?? '',
      pass: e['MAGICECHO_SMTP_PASS'] ?? '',
      from: e['MAGICECHO_SMTP_FROM'] ?? (e['MAGICECHO_SMTP_USER'] ?? ''),
      log: log,
    );
  }

  bool get configured => host.isNotEmpty;

  Future<void> sendCode(String to, String username, String code) async {
    if (!configured) {
      log('[mail non configuré] code de vérification pour $username : $code');
      return;
    }
    const subject = 'Magic Echo : ton code de vérification';
    final body = 'Bonjour $username,\r\n\r\n'
        'Ton code de vérification Magic Echo est : $code\r\n\r\n'
        'Il est valable 30 minutes. Si tu n\'as pas créé de compte, ignore ce message.\r\n';
    try {
      await _send(to, subject, body).timeout(const Duration(seconds: 20));
      log('code de vérification envoyé à $username');
    } catch (e) {
      log('échec envoi mail ($username) : $e — code : $code');
    }
  }

  Future<void> _send(String to, String subject, String body) async {
    Socket socket = port == 465
        ? await SecureSocket.connect(host, port, timeout: const Duration(seconds: 10))
        : await Socket.connect(host, port, timeout: const Duration(seconds: 10));
    var reader = _Lines(socket);
    Future<String> expect(String cmd, int code) async {
      if (cmd.isNotEmpty) socket.write('$cmd\r\n');
      final r = await reader.response();
      if (!r.startsWith('$code')) throw Exception('SMTP "$cmd" -> $r');
      return r;
    }

    await expect('', 220);
    await expect('EHLO magicecho', 250);
    if (port != 465) {
      await expect('STARTTLS', 220);
      await reader.detach();
      socket = await SecureSocket.secure(socket, host: host);
      reader = _Lines(socket);
      await expect('EHLO magicecho', 250);
    }
    if (user.isNotEmpty) {
      await expect('AUTH LOGIN', 334);
      await expect(base64.encode(utf8.encode(user)), 334);
      await expect(base64.encode(utf8.encode(pass)), 235);
    }
    await expect('MAIL FROM:<$from>', 250);
    await expect('RCPT TO:<$to>', 250);
    await expect('DATA', 354);
    final subj = '=?UTF-8?B?${base64.encode(utf8.encode(subject))}?=';
    final msg = 'From: Magic Echo <$from>\r\n'
        'To: <$to>\r\n'
        'Subject: $subj\r\n'
        'MIME-Version: 1.0\r\n'
        'Content-Type: text/plain; charset=utf-8\r\n'
        'Content-Transfer-Encoding: base64\r\n\r\n'
        '${base64.encode(utf8.encode(body)).replaceAllMapped(RegExp('.{76}'), (m) => '${m[0]}\r\n')}\r\n.';
    await expect(msg, 250);
    socket.write('QUIT\r\n');
    await socket.flush();
    await socket.close();
  }
}

/// Reads SMTP responses (multi-line "250-..." until "250 ...").
class _Lines {
  final Socket socket;
  final StringBuffer _buf = StringBuffer();
  final List<Completer<void>> _waiters = [];
  late final StreamSubscription<List<int>> _sub;

  _Lines(this.socket) {
    _sub = socket.listen((d) {
      _buf.write(utf8.decode(d, allowMalformed: true));
      for (final w in List.of(_waiters)) {
        if (!w.isCompleted) w.complete();
      }
      _waiters.clear();
    });
  }

  Future<String> response() async {
    while (true) {
      final s = _buf.toString();
      final lines = s.split('\r\n');
      for (var i = 0; i < lines.length - 1; i++) {
        final l = lines[i];
        if (l.length >= 4 && l[3] == ' ') {
          final out = lines.sublist(0, i + 1).join('\n');
          _buf
            ..clear()
            ..write(lines.sublist(i + 1).join('\r\n'));
          return out;
        }
      }
      final c = Completer<void>();
      _waiters.add(c);
      await c.future;
    }
  }

  Future<void> detach() => _sub.cancel();
}
