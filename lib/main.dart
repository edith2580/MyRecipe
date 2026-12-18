import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'data/recipe_db.dart';
import 'data/recipe_store.dart';
import 'platform/persistent_storage.dart';
import 'screens/home_screen.dart';
import 'services/image_storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 웹: 레시피가 브라우저 정리 대상(임시 저장소)이 되지 않도록 영구 저장을 요청한다.
  // Firefox 는 허용 여부를 물어볼 수 있어 기다리지 않는다.
  if (kIsWeb) unawaited(requestPersistentStorage());
  await ImageStorage.init();
  final store = RecipeStore(await RecipeDb.open());
  await store.load();
  // 편집 도중 앱이 종료되어 남은 사진 파일 정리
  ImageStorage.removeUnreferenced(store.referencedPhotos);
  runApp(ChangeNotifierProvider.value(value: store, child: const MyRecipeApp()));
}

class MyRecipeApp extends StatelessWidget {
  const MyRecipeApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFFE8642C);
    return MaterialApp(
      title: '나만의 레시피',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ko', 'KR'),
      supportedLocales: const [Locale('ko', 'KR'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
      ),
      home: const HomeScreen(),
    );
  }
}
