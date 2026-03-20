import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../utils/constants.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _viewMode = AppConstants.viewModeGrid;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _viewMode = prefs.getString(AppConstants.prefViewMode) ??
          AppConstants.viewModeGrid;
      _loading = false;
    });
  }

  Future<void> _setViewMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.prefViewMode, mode);
    if (!mounted) return;
    setState(() => _viewMode = mode);
  }

  Future<void> _resetReaderTips() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.prefReaderTipsShown, false);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('La guía de gestos se mostrará de nuevo.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = MyApp.of(context);
    final currentMode = appState.themeMode;

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Apariencia',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        SegmentedButton<ThemeMode>(
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.system,
                              icon: Icon(Icons.settings_suggest),
                              label: Text('Sistema'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              icon: Icon(Icons.light_mode),
                              label: Text('Claro'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              icon: Icon(Icons.dark_mode),
                              label: Text('Oscuro'),
                            ),
                          ],
                          selected: {currentMode},
                          onSelectionChanged: (selection) {
                            appState.setThemeMode(selection.first);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Biblioteca',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: AppConstants.viewModeGrid,
                              icon: Icon(Icons.grid_view),
                              label: Text('Cuadrícula'),
                            ),
                            ButtonSegment(
                              value: AppConstants.viewModeList,
                              icon: Icon(Icons.view_list),
                              label: Text('Lista'),
                            ),
                          ],
                          selected: {_viewMode},
                          onSelectionChanged: (selection) {
                            _setViewMode(selection.first);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.gesture_outlined),
                    title: const Text('Reiniciar guía de gestos'),
                    subtitle: const Text(
                        'Vuelve a mostrar la ayuda inicial en el lector.'),
                    trailing: const Icon(Icons.refresh),
                    onTap: _resetReaderTips,
                  ),
                ),
              ],
            ),
    );
  }
}
