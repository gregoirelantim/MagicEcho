import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/display.dart';
import 'app/settings.dart';
import 'audio/sound.dart';
import 'net/online.dart';
import 'ui/auth_gate.dart';
import 'ui/home_screen.dart';
import 'ui/online_flow.dart';
import 'ui/server_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await Settings.load();
  unawaited(applyDisplayMode());
  installOnlineFlow();
  OnlineService.I.init();
  await Sound.I.init();
  Sound.I.playMusic('menu');
  AppLifecycleListener(
    onHide: () => Sound.I.pauseAll(true),
    onShow: () => Sound.I.pauseAll(false),
  );
  runApp(const MagicEchoApp());
}

class MagicEchoApp extends StatelessWidget {
  const MagicEchoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Magic Echo',
      navigatorKey: navKey,
      scaffoldMessengerKey: messengerKey,
      debugShowCheckedModeBanner: false,
      theme: magicTheme(),
      // First touch unlocks audio in browsers.
      builder: (context, child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => Sound.I.unlock(),
        child: child,
      ),
      // server reachable -> signed in (mandatory) -> lobby
      home: const _OrientationGate(child: StartupGate(child: AuthGate(child: HomeScreen()))),
    );
  }
}

/// On phones held in portrait (web), ask to rotate.
class _OrientationGate extends StatelessWidget {
  final Widget child;
  const _OrientationGate({required this.child});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    if (size.height > size.width && size.width < 700) {
      return const Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.screen_rotation_rounded, size: 64, color: Colors.white70),
            SizedBox(height: 16),
            Text('Tournez votre téléphone',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            SizedBox(height: 6),
            Text('Magic Echo se joue en paysage', style: TextStyle(color: Colors.white60)),
          ]),
        ),
      );
    }
    return child;
  }
}
