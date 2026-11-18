import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/slide_store.dart';
import 'capture_screen.dart';
import 'library_screen.dart';
import 'quiz_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Pages: 0 library, 1 search, 2 quiz, 3 settings.
  // Nav bar has a 5th slot in the middle (index 2) that opens the camera.
  int _page = 0;

  void _openCapture() => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CaptureScreen()),
      );

  @override
  Widget build(BuildContext context) {
    final due = context.watch<SlideStore>().dueSlides.length;
    final cs = Theme.of(context).colorScheme;

    Widget cameraIcon() => Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [cs.primary, cs.tertiary]),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.camera_alt, color: Colors.white, size: 22),
        );

    return Scaffold(
      body: IndexedStack(
        index: _page,
        children: const [
          LibraryScreen(),
          SearchScreen(),
          QuizScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _page < 2 ? _page : _page + 1,
        onDestinationSelected: (i) {
          if (i == 2) {
            _openCapture();
            return;
          }
          setState(() => _page = i < 2 ? i : i - 1);
        },
        destinations: [
          const NavigationDestination(
              icon: Icon(Icons.collections_outlined),
              selectedIcon: Icon(Icons.collections),
              label: 'مكتبتي'),
          const NavigationDestination(
              icon: Icon(Icons.search), label: 'بحث'),
          NavigationDestination(
              icon: cameraIcon(), selectedIcon: cameraIcon(), label: 'تصوير'),
          NavigationDestination(
            icon: Badge.count(
                count: due,
                isLabelVisible: due > 0,
                child: const Icon(Icons.psychology_outlined)),
            selectedIcon: Badge.count(
                count: due,
                isLabelVisible: due > 0,
                child: const Icon(Icons.psychology)),
            label: 'الذاكرة',
          ),
          const NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'الإعدادات'),
        ],
      ),
    );
  }
}
