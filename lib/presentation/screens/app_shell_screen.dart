import 'package:flutter/material.dart';

import '../controllers/model_manager_controller.dart';
import '../controllers/studio_controller.dart';
import 'home_screen.dart';
import 'model_manager_screen.dart';

class AppShellScreen extends StatefulWidget {
  const AppShellScreen({
    super.key,
    required this.studioController,
    required this.modelManagerController,
  });

  final StudioController studioController;
  final ModelManagerController modelManagerController;

  @override
  State<AppShellScreen> createState() => _AppShellScreenState();
}

class _AppShellScreenState extends State<AppShellScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studioController,
      builder: (context, _) {
        final titles = const ['Audio Studio', 'مدير النماذج'];
        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                const Icon(Icons.graphic_eq_rounded, color: Color(0xFF10B981)),
                const SizedBox(width: 10),
                Text(
                  titles[_tabIndex],
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: widget.studioController.isDarkMode
                    ? 'الوضع النهاري'
                    : 'الوضع الليلي',
                onPressed: widget.studioController.toggleTheme,
                icon: Icon(
                  widget.studioController.isDarkMode
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_rounded,
                ),
              ),
            ],
          ),
          body: IndexedStack(
            index: _tabIndex,
            children: [
              HomeScreen(
                controller: widget.studioController,
                onOpenModelManager: () => setState(() => _tabIndex = 1),
              ),
              ModelManagerScreen(controller: widget.modelManagerController),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.mic_none_rounded),
                selectedIcon: Icon(Icons.mic_rounded),
                label: 'التفريغ',
              ),
              NavigationDestination(
                icon: Icon(Icons.model_training_outlined),
                selectedIcon: Icon(Icons.model_training_rounded),
                label: 'النماذج',
              ),
            ],
          ),
        );
      },
    );
  }
}
