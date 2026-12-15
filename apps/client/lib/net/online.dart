import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:game_core/game_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/settings.dart';
import 'connection.dart';

/// Account profile as sent by the server.
class Profile {
  final String user, email, rank;
  final int gold, rp, elo, games, wins, top3, kills, ranked;
  final Set<int> owned;

  Profile.fromJson(Map<String, dynamic> m)
      : user = m['user'] as String? ?? '',
        email = m['email'] as String? ?? '',
        rank = m['rank'] as String? ?? '',
        gold = _i(m['gold']),
        rp = _i(m['rp']),
        elo = _i(m['elo']),
        games = _i(m['games']),
        wins = _i(m['wins']),
        top3 = _i(m['top3']),
        kills = _i(m['kills']),
        ranked = _i(m['ranked']),
        owned = {for (final v in (m['owned'] as List? ?? const [])) _i(v)};

  bool owns(int hero) => owned.contains(hero);
}

class PartyMember {
  final String user, rank;
  final int rp, hero;
  PartyMember.fromJson(Map<String, dynamic> m)
      : user = m['user'] as String? ?? '',
        rank = m['rank'] as String? ?? '',
        rp = _i(m['rp']),
        hero = _i(m['hero']);
}

class PartyInfo {
  final int id;
  final String leader;
  final GameMode mode;
  final bool ranked, searching;
  final List<PartyMember> members;
  PartyInfo.fromJson(Map<String, dynamic> m)
      : id = _i(m['id']),
        leader = m['leader'] as String? ?? '',
        mode = _mode(m['mode']),
        ranked = m['ranked'] == true,
        searching = m['searching'] == true,
        members = [for (final x in (m['members'] as List? ?? const [])) PartyMember.fromJson(x as Map<String, dynamic>)];
}

class DraftSeatInfo {
  final String user;
  final int hero;
  final bool locked, me;
  DraftSeatInfo.fromJson(Map<String, dynamic> m)
      : user = m['user'] as String? ?? '',
        hero = _i(m['hero']),
        locked = m['locked'] == true,
        me = m['me'] == true;
}

class DraftInfo {
  final int time, players;
  final GameMode mode;
  final bool ranked;
  final List<DraftSeatInfo> team;
  final Set<int> owned;
  DraftInfo.fromJson(Map<String, dynamic> m)
      : time = _i(m['time']),
        players = _i(m['players']),
        mode = _mode(m['mode']),
        ranked = m['ranked'] == true,
        team = [for (final x in (m['team'] as List? ?? const [])) DraftSeatInfo.fromJson(x as Map<String, dynamic>)],
        owned = {for (final v in (m['owned'] as List? ?? const [])) _i(v)};

  DraftSeatInfo? get me => team.where((s) => s.me).firstOrNull;
}

class BoardEntry {
  final String user, rank;
  final int rp, elo, games;
  BoardEntry.fromJson(Map<String, dynamic> m)
      : user = m['user'] as String? ?? '',
        rank = m['rank'] as String? ?? '',
        rp = _i(m['rp']),
        elo = _i(m['elo']),
        games = _i(m['games']);
}

class BoardInfo {
  final List<BoardEntry> top;
  final String myRank;
  final int myPos;
  BoardInfo.fromJson(Map<String, dynamic> m)
      : top = [for (final x in (m['top'] as List? ?? const [])) BoardEntry.fromJson(x as Map<String, dynamic>)],
        myRank = (m['me'] as Map<String, dynamic>?)?['rank'] as String? ?? '',
        myPos = _i((m['me'] as Map<String, dynamic>?)?['pos']);
}

class ResultInfo {
  final int placement, places, gold, lp;
  final bool ranked;
  final String before, after;
  ResultInfo.fromJson(Map<String, dynamic> m)
      : placement = _i(m['placement']),
        places = _i(m['places']),
        gold = _i(m['gold']),
        lp = _i(m['lp']),
        ranked = m['ranked'] == true,
        before = m['before'] as String? ?? '',
        after = m['after'] as String? ?? '';
}

class InviteInfo {
  final int party;
  final String from;
  const InviteInfo(this.party, this.from);
}

enum NetState { offline, connecting, online }

int _i(Object? v) => (v as num? ?? 0).toInt();
GameMode _mode(Object? v) => GameMode.values[_i(v).clamp(0, GameMode.values.length - 1)];

/// Account session with the server: one WebSocket carries the lobby (JSON)
/// and, once a match starts, the game itself (binary).
class OnlineService {
  OnlineService._();
  static final OnlineService I = OnlineService._();

  final ValueNotifier<NetState> state = ValueNotifier(NetState.offline);
  final ValueNotifier<Profile?> profile = ValueNotifier(null);
  final ValueNotifier<PartyInfo?> party = ValueNotifier(null);
  final ValueNotifier<InviteInfo?> invite = ValueNotifier(null);

  /// Seconds spent searching (null = not searching).
  final ValueNotifier<int?> searching = ValueNotifier(null);
  final ValueNotifier<DraftInfo?> draft = ValueNotifier(null);
  final ValueNotifier<BoardInfo?> board = ValueNotifier(null);
  final ValueNotifier<ResultInfo?> result = ValueNotifier(null);

  /// Email waiting for its verification code.
  final ValueNotifier<String?> verifyEmail = ValueNotifier(null);

  /// Apple / Google sign-in of a new player: (ticket, suggested username).
  final ValueNotifier<(String, String)?> oauthPending = ValueNotifier(null);
  bool mailConfigured = true;

  /// Last error per request type (forms show it).
  final ValueNotifier<(String, String)?> lastError = ValueNotifier(null);

  /// Toasts: (isError, text).
  final StreamController<(bool, String)> messages = StreamController.broadcast();

  /// Opens screens (installed by the UI layer).
  void Function(DraftInfo first)? onDraft;
  void Function(MatchStartMsg start, WsConnection conn)? onMatch;

  /// Back in the menus after a match (results can be shown).
  void Function()? onLobby;

  /// "Play again" pressed on the end screen: search once the match is left.
  bool searchAfterMatch = false;

  WsConnection? _conn;
  StreamSubscription<Map<String, dynamic>>? _jsonSub;
  StreamSubscription<void>? _binSub;
  Completer<bool>? _connecting;
  Timer? _retry;
  String _token = '';
  bool inMatch = false;
  SharedPreferences? _prefs;

  /// Bumped on every new session (login, register, token resume).
  final ValueNotifier<int> sessions = ValueNotifier(0);

  /// The last session came from creating an account (register / first
  /// Apple or Google sign-in with its username).
  bool sessionIsNew = false;
  bool _creating = false;

  bool get loggedIn => profile.value != null;
  String get me => profile.value?.user ?? '';
  bool get isLeader => party.value == null || party.value!.leader == me;
  bool get hasToken => _token.isNotEmpty;

  Future<void> init() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      _token = _prefs?.getString('token') ?? '';
    } catch (_) {}
    unawaited(connect());
  }

  /// Switches to another game server and connects to it. Returns false if
  /// it cannot be reached within a few seconds.
  Future<bool> setServer(String url) async {
    final u = normalizeServer(url);
    if (u.isEmpty) return false;
    _retry?.cancel();
    final old = _conn;
    if (old != null && u != Settings.server) {
      _conn = null;
      _jsonSub?.cancel();
      _binSub?.cancel();
      old.close();
      state.value = NetState.offline;
      party.value = null;
      searching.value = null;
    }
    Settings.server = u;
    Settings.serverCustom = u != normalizeServer(Settings.builtInServer);
    await Settings.save();
    return connect().timeout(const Duration(seconds: 8), onTimeout: () => false);
  }

  /// Opens the socket (and resumes the session if a token is saved).
  Future<bool> connect() async {
    final c = _conn;
    if (c != null && !c.closed) return true;
    final pending = _connecting;
    if (pending != null) return pending.future;
    if (Settings.server.isEmpty) return false;
    final done = _connecting = Completer<bool>();
    state.value = NetState.connecting;
    var ok = false;
    try {
      final conn = await WsConnection.connect(wsUrlFrom(Settings.server));
      _attach(conn);
      state.value = NetState.online;
      if (_token.isNotEmpty) conn.sendJson({'t': 'auth', 'token': _token, 'v': protocolVersion});
      ok = true;
    } catch (_) {
      state.value = NetState.offline;
      _scheduleRetry();
    }
    _connecting = null;
    done.complete(ok);
    return ok;
  }

  void _attach(WsConnection c) {
    _jsonSub?.cancel();
    _binSub?.cancel();
    _conn = c;
    c.onRelease = _matchDone;
    _jsonSub = c.onJson.listen(_onJson);
    _binSub = c.onMessage.listen((_) => _drainBinary(), onDone: () => _onClosed(c));
  }

  void _scheduleRetry() {
    if (_token.isEmpty) return;
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 4), () {
      if (!inMatch) connect();
    });
  }

  void _drainBinary() {
    final c = _conn;
    if (c == null || inMatch) return;
    final msgs = c.poll();
    for (var i = 0; i < msgs.length; i++) {
      if (Msg.typeOf(msgs[i]) == Msg.matchStart) {
        inMatch = true;
        c.requeue(msgs.sublist(i + 1));
        draft.value = null;
        searching.value = null;
        result.value = null;
        onMatch?.call(MatchStartMsg.decode(msgs[i]), c);
        return;
      }
    }
    if (c.closed) _onClosed(c);
  }

  /// The match screen closed: the socket goes back to the lobby.
  void _matchDone() {
    inMatch = false;
    final c = _conn;
    if (c == null) return;
    c.poll(); // stale snapshots
    if (c.closed) {
      _onClosed(c);
    } else {
      send({'t': 'profile'});
      if (searchAfterMatch && isLeader) search();
    }
    searchAfterMatch = false;
    onLobby?.call();
  }

  void _onClosed(WsConnection c) {
    if (_conn != c) return;
    _conn = null;
    _jsonSub?.cancel();
    _binSub?.cancel();
    state.value = NetState.offline;
    party.value = null;
    searching.value = null;
    if (!inMatch) draft.value = null;
    _scheduleRetry();
  }

  void _say(String msg, {bool error = false}) => messages.add((error, msg));

  void _onJson(Map<String, dynamic> m) {
    switch (m['t']) {
      case 'session':
        _token = m['token'] as String? ?? '';
        _prefs?.setString('token', _token);
        profile.value = Profile.fromJson(m['profile'] as Map<String, dynamic>);
        verifyEmail.value = null;
        oauthPending.value = null;
        lastError.value = null;
        Settings.name = profile.value!.user;
        Settings.save();
        sessionIsNew = _creating;
        _creating = false;
        sessions.value++;
      case 'profile':
        profile.value = Profile.fromJson(m['profile'] as Map<String, dynamic>);
      case 'needUsername':
        oauthPending.value = (m['ticket'] as String? ?? '', m['suggest'] as String? ?? '');
        lastError.value = null;
      case 'needVerify':
        mailConfigured = m['mail'] == true;
        verifyEmail.value = m['email'] as String? ?? '';
        lastError.value = null;
      case 'err':
        final f = m['for'] as String? ?? '';
        final msg = m['msg'] as String? ?? 'Erreur';
        lastError.value = (f, msg);
        if (f == 'auth') _forget();
        _say(msg, error: true);
      case 'info':
        _say(m['msg'] as String? ?? '');
      case 'kicked':
        _say(m['msg'] as String? ?? 'Déconnecté.', error: true);
        profile.value = null;
        party.value = null;
        searching.value = null;
      case 'loggedOut':
        _forget();
      case 'deleted':
        _forget();
        _say('Compte supprimé. Toutes tes données ont été effacées.');
      case 'party':
        party.value = PartyInfo.fromJson(m);
        if (!party.value!.searching) searching.value = null;
      case 'invite':
        invite.value = InviteInfo(_i(m['party']), m['from'] as String? ?? '');
      case 'searching':
        searching.value = _i(m['secs']);
      case 'idle':
        searching.value = null;
        final msg = m['msg'] as String?;
        if (msg != null) _say(msg);
      case 'draft':
        final first = draft.value == null;
        final d = DraftInfo.fromJson(m);
        draft.value = d;
        searching.value = null;
        if (first) onDraft?.call(d);
      case 'board':
        board.value = BoardInfo.fromJson(m);
      case 'result':
        result.value = ResultInfo.fromJson(m);
        final p = m['profile'];
        if (p is Map<String, dynamic>) profile.value = Profile.fromJson(p);
    }
  }

  void _forget() {
    _token = '';
    _prefs?.remove('token');
    profile.value = null;
    party.value = null;
    searching.value = null;
  }

  // ---------------------------------------------------------------- actions

  Future<bool> send(Map<String, Object?> m) async {
    if (!await connect()) {
      _say('Serveur injoignable. Vérifie l\'adresse du serveur.', error: true);
      return false;
    }
    _conn?.sendJson(m);
    return true;
  }

  void register(String email, String user, String pass) {
    lastError.value = null;
    _creating = true;
    send({'t': 'register', 'email': email, 'user': user, 'pass': pass, 'v': protocolVersion});
  }

  void verify(String code) =>
      send({'t': 'verify', 'email': verifyEmail.value ?? '', 'code': code, 'v': protocolVersion});
  void resend() => send({'t': 'resend', 'email': verifyEmail.value ?? ''});

  void login(String login, String pass) {
    lastError.value = null;
    _creating = false;
    send({'t': 'login', 'login': login, 'pass': pass, 'v': protocolVersion});
  }

  /// Signs in with a provider ID token ('apple' or 'google').
  Future<void> oauth(String provider, String idToken, {String name = ''}) async {
    lastError.value = null;
    _creating = false;
    await connect();
    send({'t': 'oauth', 'provider': provider, 'token': idToken, 'name': name, 'v': protocolVersion});
  }

  /// Username chosen by a new Apple / Google player.
  void oauthName(String user) {
    final p = oauthPending.value;
    if (p == null) return;
    lastError.value = null;
    _creating = true;
    send({'t': 'oauthName', 'ticket': p.$1, 'user': user});
  }

  void logout() {
    send({'t': 'logout'});
    _forget();
  }

  /// Permanently deletes the account on the server (App Store requirement).
  void deleteAccount() => send({'t': 'deleteAccount'});

  void buy(int hero) => send({'t': 'buy', 'hero': hero});
  void requestBoard() => send({'t': 'board'});
  void inviteUser(String user) => send({'t': 'invite', 'user': user});

  void answerInvite(bool yes) {
    final inv = invite.value;
    invite.value = null;
    if (inv != null) send({'t': yes ? 'accept' : 'decline', 'party': inv.party});
  }

  void leaveParty() => send({'t': 'leaveParty'});
  void kick(String user) => send({'t': 'kick', 'user': user});
  void setMode(GameMode mode, bool ranked) => send({'t': 'mode', 'mode': mode.index, 'ranked': ranked});
  void search() => send({'t': 'search'});
  void cancel() => send({'t': 'cancel'});
  void pick(int hero) => send({'t': 'pick', 'hero': hero});
  void lock() => send({'t': 'lock'});
}
