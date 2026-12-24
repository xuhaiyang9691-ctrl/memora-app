import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'screens/ai_tutor_screen.dart';
import 'screens/dictionary_screen.dart';
import 'screens/home_screen.dart';
import 'screens/japanese_hub_screen.dart';
import 'screens/translate_screen.dart';
import 'services/native_bridge_channel.dart';
import 'state/app_scope.dart';
import 'state/vocab_store.dart';
import 'theme/app_theme.dart';
import 'widgets/gemini_bridge_sheet.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VocabDeckApp());
}

/// Memora 应用根组件（V5.0.0：红底巩固实战营 + 四栏极简底栏 + 音节合读 + 词库整合学习页）
class VocabDeckApp extends StatefulWidget {
  final VocabStore? store;

  const VocabDeckApp({super.key, this.store});

  @override
  State<VocabDeckApp> createState() => _VocabDeckAppState();
}

class _VocabDeckAppState extends State<VocabDeckApp>
    with WidgetsBindingObserver {
  late final VocabStore _store;
  late final bool _ownsStore;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsStore = widget.store == null;
    _store = widget.store ?? VocabStore();
    if (_ownsStore) {
      _store.initialize();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 切回前台时自动检查跨日每日更新，并按需静默同步
      _store.checkAndRunDailyAutoUpdates();
      if (_store.syncConfig.autoSync && _store.syncConfig.isConfigured) {
        _store.syncNow(silent: true);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store.stopSpeaking();
    if (_ownsStore) {
      _store.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      store: _store,
      child: AnimatedBuilder(
        animation: _store,
        builder: (context, _) {
          return MaterialApp(
            title: 'Memora',
            debugShowCheckedModeBanner: false,
            scrollBehavior: const _AppScrollBehavior(),
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: _store.settings.themeMode,
            home: _store.isLoading
                ? const _SplashView()
                : const MainNavigationShell(),
          );
        },
      ),
    );
  }
}

class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
      };
}

class _SplashView extends StatelessWidget {
  const _SplashView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset(
                'assets/images/memora_logo.png',
                width: 96,
                height: 96,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Memora',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 16),
            const CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}

/// 底部 5 Tab 极简导航主壳（英语、日语、查词、翻译、AI外教；英语与日语完全独立双轨学习）
class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _currentIndex = 0;

  static const _pages = [
    HomeScreen(),
    JapaneseHubScreen(),
    DictionaryScreen(),
    TranslateScreen(),
    AiTutorScreen(),
  ];

  @override
  void initState() {
    super.initState();
    // 监听从官方 Gemini 客户端通过系统「分享 → Memora」发来的文本，一步自动弹出吸词入库
    NativeBridgeChannel.initialize(
      onSharedText: (sharedText) {
        if (!mounted) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            quickImportFromGeminiText(context, prefilledText: sharedText);
          }
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book_rounded),
            label: '英语',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_florist_outlined),
            selectedIcon: Icon(Icons.local_florist_rounded),
            label: '日语',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_outlined),
            selectedIcon: Icon(Icons.search_rounded),
            label: '查词',
          ),
          NavigationDestination(
            icon: Icon(Icons.translate_outlined),
            selectedIcon: Icon(Icons.translate_rounded),
            label: '翻译',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome_rounded),
            label: 'AI外教',
          ),
        ],
      ),
    );
  }
}
