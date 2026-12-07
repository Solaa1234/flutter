import 'package:flutter/material.dart';

import 'models/art_assets.dart';
import 'models/card_repository.dart';
import 'screens/lobby_screen.dart';
import 'services/game_save_service.dart';
import 'services/sound_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ArtAssets.loadCardImageManifest();
  await CardRepository().load();
  await GameSaveService().load();
  SoundService().syncFromSave();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '괴리성 밀리언 아서 오마주',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      builder: (context, child) {
        return ColoredBox(
          color: Colors.black,
          child: Center(
            child: AspectRatio(
              aspectRatio: 16 / 9, // 안드로이드 가로 화면비(16:9) 고정
              child: FittedBox(
                child: SizedBox(
                  width: 1280,
                  height: 720,
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      size: const Size(1280, 720),
                      textScaler: TextScaler.noScaling,
                    ),
                    child: child ?? const SizedBox(),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      home: const LobbyScreen(),
    );
  }
}
