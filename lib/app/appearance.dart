import 'package:material_ui/material_ui.dart';

import '../core/session.dart';
import 'theme.dart';

/// The user's choice of look: the phone's setting (the default), always light, or always dark.
///
/// Saved on the phone, so it survives restarts. Changing it rebuilds the app with the other theme.
class Appearance extends ChangeNotifier {
  Appearance({required TokenStore store}) : _store = store;

  static const storeKey = 'appearance.mode';

  final TokenStore _store;
  ThemeMode _mode = ThemeMode.system;

  ThemeMode get mode => _mode;

  /// Reads the saved choice. Call once before the first frame so the app opens in the right look.
  Future<void> load() async {
    try {
      _mode = parse(await _store.read(storeKey));
    } catch (_) {
      _mode = ThemeMode.system; // unreadable storage: follow the phone
    }
    notifyListeners();
  }

  Future<void> set(ThemeMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    try {
      await _store.write(storeKey, mode.name);
    } catch (_) {
      // Not saved: the choice still holds until the app closes.
    }
  }

  /// The home screen's button: switch to the other look from the one on screen now.
  /// (From "the phone's setting" this pins the opposite; Account › المظهر goes back to the phone's.)
  Future<void> toggle(Brightness shown) => set(shown == Brightness.dark ? ThemeMode.light : ThemeMode.dark);

  static ThemeMode parse(String? saved) =>
      ThemeMode.values.firstWhere((m) => m.name == saved, orElse: () => ThemeMode.system);

  /// The labels, in the words Android's own settings use.
  static String label(ThemeMode mode) => switch (mode) {
        ThemeMode.system => 'الإعداد التلقائي للنظام',
        ThemeMode.light => 'فاتح',
        ThemeMode.dark => 'داكن',
      };
}

/// The sun/moon button on the home screen: one tap switches between light and dark.
class AppearanceButton extends StatelessWidget {
  const AppearanceButton({super.key, required this.appearance, this.style});

  final Appearance appearance;
  final ButtonStyle? style;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IconButton.filledTonal(
      tooltip: dark ? 'الوضع الفاتح' : 'الوضع الداكن',
      style: style,
      onPressed: () => appearance.toggle(Theme.of(context).brightness),
      icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
    );
  }
}

/// "المظهر" in the account tab (signed in or not): the three choices, the phone's setting first.
class AppearanceSection extends StatelessWidget {
  const AppearanceSection({super.key, required this.appearance});

  final Appearance appearance;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListenableBuilder(
      listenable: appearance,
      builder: (context, _) => Card(
        child: Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                Icon(Icons.contrast, color: colors.primary),
                const SizedBox(width: 16),
                const Expanded(
                  child: Text('المظهر', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
            RadioGroup<ThemeMode>(
              groupValue: appearance.mode,
              onChanged: (mode) {
                if (mode != null) appearance.set(mode);
              },
              child: Column(children: [
                for (final mode in const [ThemeMode.system, ThemeMode.light, ThemeMode.dark])
                  RadioListTile<ThemeMode>(
                    value: mode,
                    title: Text(Appearance.label(mode)),
                    subtitle: mode == ThemeMode.system
                        ? Text('يتبع الوضع الفاتح أو الداكن في إعدادات هاتفك', style: TextStyle(color: colors.muted))
                        : null,
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
