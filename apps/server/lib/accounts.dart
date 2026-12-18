import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:game_core/data.dart';

/// A player account (persisted as JSON).
class Account {
  final String id;
  String email;
  String username;
  String salt;
  String hash;
  bool verified;
  String code = '';
  int codeExpires = 0;
  int codeTries = 0;
  int codeSent = 0;
  final List<String> tokens;
  int gold;
  final Set<int> owned;
  int rankPoints;
  int elo;
  int games;
  int wins;
  int top3;
  int kills;
  int rankedGames;
  final int created;

  /// Per-hero stats: hero index -> [games, wins, kills, damage].
  final Map<int, List<int>> heroStats;

  /// Day (UTC, days since epoch) of the last first-win bonus.
  int lastFirstWinDay;

  /// Linked sign-in providers: 'apple' / 'google' -> subject id.
  final Map<String, String> oauth;

  // ---- 5v5 (its own ladder, apart from the battle royale rank)
  /// Ladder steps (see [MobaRanks]).
  int mobaRank;
  int mobaGames;
  int mobaWins;
  int mobaRankedGames;

  /// Current win streak in ranked 5v5, and loss shields earned with it.
  int mobaStreak;
  int mobaShields;

  /// 5v5 position preference, most wanted first ([MobaPosition] indices).
  List<int> positions;

  /// Mastery level of [hero] (games + 3 x wins, thresholds 5/15/30/60/100).
  int mastery(int hero) {
    final st = heroStats[hero];
    if (st == null) return 0;
    final pts = st[0] + 3 * st[1];
    var lvl = 0;
    for (final t in const [5, 15, 30, 60, 100]) {
      if (pts >= t) lvl++;
    }
    return lvl;
  }

  Account({
    required this.id,
    required this.email,
    required this.username,
    required this.salt,
    required this.hash,
    this.verified = false,
    List<String>? tokens,
    this.gold = HeroShop.startGold,
    Set<int>? owned,
    this.rankPoints = 0,
    this.elo = 1200,
    this.games = 0,
    this.wins = 0,
    this.top3 = 0,
    this.kills = 0,
    this.rankedGames = 0,
    int? created,
    Map<int, List<int>>? heroStats,
    this.lastFirstWinDay = -1,
    Map<String, String>? oauth,
    this.mobaRank = 0,
    this.mobaGames = 0,
    this.mobaWins = 0,
    this.mobaRankedGames = 0,
    this.mobaStreak = 0,
    this.mobaShields = 0,
    List<int>? positions,
  })  : tokens = tokens ?? [],
        positions = MobaDraftRules.cleanPrefs(positions),
        oauth = oauth ?? {},
        heroStats = heroStats ?? {},
        owned = owned ?? HeroShop.freeHeroes.toSet(),
        created = created ?? DateTime.now().millisecondsSinceEpoch;

  bool owns(int hero) => HeroShop.free(hero) || owned.contains(hero);

  Map<String, Object?> toJson() => {
        'id': id,
        'email': email,
        'username': username,
        'salt': salt,
        'hash': hash,
        'verified': verified,
        'code': code,
        'codeExpires': codeExpires,
        'codeTries': codeTries,
        'tokens': tokens,
        'gold': gold,
        'owned': owned.toList(),
        'rankPoints': rankPoints,
        'elo': elo,
        'games': games,
        'wins': wins,
        'top3': top3,
        'kills': kills,
        'rankedGames': rankedGames,
        'created': created,
        'heroStats': {for (final e in heroStats.entries) '${e.key}': e.value},
        'lastFirstWinDay': lastFirstWinDay,
        'oauth': oauth,
        'mobaRank': mobaRank,
        'mobaGames': mobaGames,
        'mobaWins': mobaWins,
        'mobaRankedGames': mobaRankedGames,
        'mobaStreak': mobaStreak,
        'mobaShields': mobaShields,
        'positions': positions,
      };

  /// 5v5 rank as shown to players.
  Map<String, Object?> mobaProfile() {
    final r = MobaRanks.of(mobaRank);
    return {
      'steps': mobaRank,
      'tier': r.tier,
      'div': r.division,
      'marks': r.marks,
      'need': r.need,
      'label': MobaRanks.label(mobaRank),
      'short': MobaRanks.shortLabel(mobaRank),
      'games': mobaGames,
      'wins': mobaWins,
      'ranked': mobaRankedGames,
      'streak': mobaStreak,
      'shields': mobaShields,
    };
  }

  static Account fromJson(Map<String, dynamic> j) => Account(
        id: j['id'] as String,
        email: j['email'] as String,
        username: j['username'] as String,
        salt: j['salt'] as String,
        hash: j['hash'] as String,
        verified: j['verified'] as bool? ?? false,
        tokens: [for (final t in (j['tokens'] as List? ?? const [])) t as String],
        gold: j['gold'] as int? ?? HeroShop.startGold,
        owned: {for (final h in (j['owned'] as List? ?? const [])) h as int},
        rankPoints: j['rankPoints'] as int? ?? 0,
        elo: j['elo'] as int? ?? 1200,
        games: j['games'] as int? ?? 0,
        wins: j['wins'] as int? ?? 0,
        top3: j['top3'] as int? ?? 0,
        kills: j['kills'] as int? ?? 0,
        rankedGames: j['rankedGames'] as int? ?? 0,
        created: j['created'] as int?,
        heroStats: {
          for (final e in ((j['heroStats'] as Map?) ?? const {}).entries)
            int.parse(e.key as String): [for (final v in e.value as List) (v as num).toInt()]
        },
        lastFirstWinDay: j['lastFirstWinDay'] as int? ?? -1,
        oauth: {for (final e in ((j['oauth'] as Map?) ?? const {}).entries) e.key as String: e.value as String},
        mobaRank: j['mobaRank'] as int? ?? 0,
        mobaGames: j['mobaGames'] as int? ?? 0,
        mobaWins: j['mobaWins'] as int? ?? 0,
        mobaRankedGames: j['mobaRankedGames'] as int? ?? 0,
        mobaStreak: j['mobaStreak'] as int? ?? 0,
        mobaShields: j['mobaShields'] as int? ?? 0,
        positions: [for (final v in (j['positions'] as List? ?? const [])) (v as num).toInt()],
      )
        ..code = j['code'] as String? ?? ''
        ..codeExpires = j['codeExpires'] as int? ?? 0
        ..codeTries = j['codeTries'] as int? ?? 0;

  /// What the owner sees about their account.
  Map<String, Object?> profile() => {
        'user': username,
        'email': email,
        'gold': gold,
        'owned': [for (var i = 0; i < Heroes.all.length; i++) if (owns(i)) i],
        'rp': rankPoints,
        'elo': elo,
        'rank': Ranks.label(rankPoints, elo),
        'games': games,
        'wins': wins,
        'top3': top3,
        'kills': kills,
        'ranked': rankedGames,
        'heroes': {
          for (final e in heroStats.entries)
            '${e.key}': {'games': e.value[0], 'wins': e.value[1], 'kills': e.value[2], 'damage': e.value[3], 'mastery': mastery(e.key)}
        },
        'firstWinReady': lastFirstWinDay != DateTime.now().toUtc().millisecondsSinceEpoch ~/ 86400000,
        'moba': mobaProfile(),
        'positions': positions,
      };
}

class AccountError implements Exception {
  final String message;
  AccountError(this.message);
  @override
  String toString() => message;
}

/// All accounts, kept in memory and saved to a JSON file.
class AccountStore {
  final File file;
  final Map<String, Account> _byId = {};
  final Map<String, Account> _byEmail = {};
  final Map<String, Account> _byName = {};
  final Map<String, Account> _byToken = {};
  final Map<String, Account> _byOAuth = {};
  final _rng = math.Random.secure();
  bool _dirty = false;

  AccountStore(String dir) : file = File('$dir/accounts.json') {
    if (file.existsSync()) {
      final list = jsonDecode(file.readAsStringSync()) as List;
      for (final j in list) {
        _index(Account.fromJson(j as Map<String, dynamic>));
      }
    }
  }

  int get count => _byId.length;

  void _index(Account a) {
    _byId[a.id] = a;
    _byEmail[a.email.toLowerCase()] = a;
    _byName[a.username.toLowerCase()] = a;
    for (final e in a.oauth.entries) {
      _byOAuth['${e.key}:${e.value}'] = a;
    }
    for (final t in a.tokens) {
      _byToken[t] = a;
    }
  }

  void markDirty() => _dirty = true;

  /// Writes the file if something changed (atomic rename).
  void flush() {
    if (!_dirty) return;
    _dirty = false;
    file.parent.createSync(recursive: true);
    final tmp = File('${file.path}.tmp');
    tmp.writeAsStringSync(jsonEncode([for (final a in _byId.values) a.toJson()]));
    tmp.renameSync(file.path); // atomic: a crash never leaves a half-written file
    _backup();
  }

  DateTime? _lastBackup;

  /// One copy per hour in data/backups, the last 48 kept.
  void _backup() {
    final now = DateTime.now();
    if (_lastBackup != null && now.difference(_lastBackup!).inMinutes < 60) return;
    _lastBackup = now;
    try {
      final dir = Directory('${file.parent.path}/backups')..createSync(recursive: true);
      final stamp = now.toIso8601String().substring(0, 13).replaceAll(':', '-');
      file.copySync('${dir.path}/accounts-$stamp.json');
      final old = dir.listSync().whereType<File>().toList()..sort((a, b) => a.path.compareTo(b.path));
      for (var i = 0; i < old.length - 48; i++) {
        old[i].deleteSync();
      }
    } catch (_) {}
  }

  Account? byToken(String t) => _byToken[t];
  Account? byName(String n) => _byName[n.toLowerCase()];
  Account? byId(String id) => _byId[id];
  Iterable<Account> get all => _byId.values;

  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _nameRe = RegExp(r'^[A-Za-z0-9_]{3,16}$');

  String _hex(int bytes) =>
      [for (var i = 0; i < bytes; i++) _rng.nextInt(256).toRadixString(16).padLeft(2, '0')].join();

  static String _hash(String salt, String password) {
    List<int> h = utf8.encode('$salt:$password');
    final key = utf8.encode(salt);
    for (var i = 0; i < 20000; i++) {
      h = Hmac(sha256, key).convert(h).bytes;
    }
    return base64.encode(h);
  }

  String _newCode(Account a) {
    a
      ..code = (100000 + _rng.nextInt(900000)).toString()
      ..codeExpires = DateTime.now().add(const Duration(minutes: 30)).millisecondsSinceEpoch
      ..codeTries = 0
      ..codeSent = DateTime.now().millisecondsSinceEpoch;
    markDirty();
    return a.code;
  }

  /// Creates an unverified account and returns it with a fresh code.
  (Account, String) register(String email, String username, String password) {
    email = email.trim();
    username = username.trim();
    if (!_emailRe.hasMatch(email) || email.length > 120) throw AccountError('Adresse email invalide.');
    if (!_nameRe.hasMatch(username)) {
      throw AccountError("Nom d'utilisateur : 3 à 16 caractères (lettres, chiffres, _).");
    }
    if (password.length < 6) throw AccountError('Mot de passe : 6 caractères minimum.');
    final existing = _byEmail[email.toLowerCase()];
    if (existing != null && existing.verified) throw AccountError('Cette adresse email a déjà un compte.');
    final other = _byName[username.toLowerCase()];
    if (other != null && other != existing && (other.verified || other.email.toLowerCase() != email.toLowerCase())) {
      throw AccountError("Ce nom d'utilisateur est déjà pris.");
    }
    final Account a;
    if (existing != null) {
      // Unverified account: start again with the new details.
      _byName.remove(existing.username.toLowerCase());
      a = existing
        ..username = username
        ..salt = _hex(16);
      a.hash = _hash(a.salt, password);
    } else {
      final salt = _hex(16);
      a = Account(id: _hex(8), email: email, username: username, salt: salt, hash: _hash(salt, password));
    }
    _index(a);
    final code = _newCode(a);
    return (a, code);
  }

  /// Signs in with a provider identity: the linked account, else the
  /// account with the same verified email (linked now). Null = new player.
  (Account, String)? oauthLogin(String provider, String subject, String? email, bool emailVerified) {
    var a = _byOAuth['$provider:$subject'];
    if (a == null && email != null && emailVerified) {
      final byMail = _byEmail[email.trim().toLowerCase()];
      if (byMail != null && byMail.verified) {
        a = byMail..oauth[provider] = subject;
        _byOAuth['$provider:$subject'] = a;
        markDirty();
      }
    }
    if (a == null) return null;
    return (a, _session(a));
  }

  /// Creates a verified account for a new provider identity.
  (Account, String) oauthRegister(String provider, String subject, String? email, String username) {
    username = username.trim();
    if (!_nameRe.hasMatch(username)) {
      throw AccountError("Nom d'utilisateur : 3 à 16 caractères (lettres, chiffres, _).");
    }
    if (_byName.containsKey(username.toLowerCase())) throw AccountError("Ce nom d'utilisateur est déjà pris.");
    if (_byOAuth.containsKey('$provider:$subject')) throw AccountError('Ce compte existe déjà : reconnecte-toi.');
    // Apple may hide the email: keep a unique placeholder (never used to log in).
    var mail = (email ?? '').trim();
    if (!_emailRe.hasMatch(mail) || _byEmail.containsKey(mail.toLowerCase())) {
      mail = '$provider-${subject.hashCode.toUnsigned(32)}@oauth.magicecho';
    }
    final salt = _hex(16);
    final a = Account(
        id: _hex(8), email: mail, username: username, salt: salt, hash: _hash(salt, _hex(24)), verified: true)
      ..oauth[provider] = subject;
    _index(a);
    markDirty();
    return (a, _session(a));
  }

  /// New code for an unverified account (at most one per minute).
  (Account, String) resend(String email) {
    final a = _byEmail[email.trim().toLowerCase()];
    if (a == null) throw AccountError('Aucun compte pour cette adresse.');
    if (a.verified) throw AccountError('Compte déjà vérifié : connecte-toi.');
    if (DateTime.now().millisecondsSinceEpoch - a.codeSent < 60000) {
      throw AccountError('Attends une minute avant de redemander un code.');
    }
    return (a, _newCode(a));
  }

  /// Checks the email code and opens a session.
  (Account, String) verify(String email, String code) {
    final a = _byEmail[email.trim().toLowerCase()];
    if (a == null) throw AccountError('Aucun compte pour cette adresse.');
    if (!a.verified) {
      if (DateTime.now().millisecondsSinceEpoch > a.codeExpires) {
        throw AccountError('Code expiré : demande un nouveau code.');
      }
      if (a.codeTries >= 5) throw AccountError('Trop d\'essais : demande un nouveau code.');
      if (code.trim() != a.code) {
        a.codeTries++;
        markDirty();
        throw AccountError('Code incorrect.');
      }
      a
        ..verified = true
        ..code = '';
    }
    return (a, _session(a));
  }

  /// Marks an account verified without its email code (beta servers).
  (Account, String) verifyWithoutCode(String email) {
    final a = _byEmail[email.trim().toLowerCase()];
    if (a == null) throw AccountError('Aucun compte pour cette adresse.');
    a
      ..verified = true
      ..code = '';
    markDirty();
    return (a, _session(a));
  }

  /// Login with email or username.
  (Account, String) login(String login, String password) {
    final l = login.trim().toLowerCase();
    final a = _byEmail[l] ?? _byName[l];
    if (a == null || _hash(a.salt, password) != a.hash) {
      throw AccountError('Identifiants incorrects.');
    }
    if (!a.verified) throw AccountError('verify:${a.email}');
    return (a, _session(a));
  }

  String _session(Account a) {
    final t = _hex(24);
    a.tokens.add(t);
    while (a.tokens.length > 5) {
      _byToken.remove(a.tokens.removeAt(0));
    }
    _byToken[t] = a;
    markDirty();
    return t;
  }

  /// Removes the account and every index pointing at it (RGPD / App Store
  /// account deletion). Backups age out within 48 h.
  void delete(Account a) {
    _byId.remove(a.id);
    if (_byEmail[a.email.toLowerCase()] == a) _byEmail.remove(a.email.toLowerCase());
    if (_byName[a.username.toLowerCase()] == a) _byName.remove(a.username.toLowerCase());
    _byOAuth.removeWhere((_, v) => v == a);
    _byToken.removeWhere((_, v) => v == a);
    a.tokens.clear();
    markDirty();
  }

  void logout(Account a, String token) {
    a.tokens.remove(token);
    _byToken.remove(token);
    markDirty();
  }

  /// Buys a hero with gold.
  void buy(Account a, int hero) {
    if (hero < 0 || hero >= Heroes.all.length) throw AccountError('Héros inconnu.');
    if (a.owns(hero)) throw AccountError('Tu possèdes déjà ce héros.');
    final price = HeroShop.price(hero);
    if (a.gold < price) throw AccountError('Pas assez d\'or (${a.gold}/$price).');
    a.gold -= price;
    a.owned.add(hero);
    markDirty();
  }

  /// Master leaderboard (best Elo first), then the best of the rest.
  List<Account> leaderboard([int n = 100]) {
    final l = _byId.values.where((a) => a.verified && a.rankedGames > 0).toList()
      ..sort((a, b) {
        final ma = Ranks.isMaster(a.rankPoints), mb = Ranks.isMaster(b.rankPoints);
        if (ma != mb) return ma ? -1 : 1;
        if (ma) return b.elo.compareTo(a.elo);
        return b.rankPoints.compareTo(a.rankPoints);
      });
    return l.take(n).toList();
  }

  /// 5v5 ladder: highest rank first.
  List<Account> mobaLeaderboard([int n = 100]) {
    final l = _byId.values.where((a) => a.verified && a.mobaRankedGames > 0).toList()
      ..sort((a, b) => b.mobaRank != a.mobaRank ? b.mobaRank.compareTo(a.mobaRank) : b.mobaWins.compareTo(a.mobaWins));
    return l.take(n).toList();
  }
}
