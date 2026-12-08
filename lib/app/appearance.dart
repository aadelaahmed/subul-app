import 'package:material_ui/material_ui.dart';

import '../core/session.dart';
import '../common/widgets.dart';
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

  /// The labels, short enough to sit side by side on the account tab's switch.
  static String label(ThemeMode mode) => switch (mode) {
        ThemeMode.system => 'حسب الجهاز',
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

/// "المظهر" in the account tab (signed in or not): the three choices side by side, the phone's setting first.
/// [card] false when it sits inside the account's [GroupCard].
class AppearanceSection extends StatelessWidget {
  const AppearanceSection({super.key, required this.appearance, this.card = true});

  final Appearance appearance;
  final bool card;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final body = ListenableBuilder(
      listenable: appearance,
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const GroupRow(icon: Icons.contrast, title: 'المظهر', subtitle: 'فاتح أو داكن، أو حسب إعداد الجهاز'),
        _ModeSwitch(
          mode: appearance.mode,
          onChanged: appearance.set,
          track: colors.chip,
        ),
        const SizedBox(height: 14),
      ]),
    );
    if (!card) return body;
    return Card(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: body));
  }
}

/// حسب الجهاز · فاتح · داكن on one track, the chosen one lit; one under the other when they would not fit.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.mode, required this.onChanged, required this.track});

  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;
  final Color track;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final stacked = (constraints.maxWidth - 16) / 3 < 84 * scale;
        final options = [
          for (final m in const [ThemeMode.system, ThemeMode.light, ThemeMode.dark])
            _ModeOption(label: Appearance.label(m), selected: m == mode, onTap: () => onChanged(m)),
        ];
        return Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: track, borderRadius: BorderRadius.circular(16)),
          child: stacked
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: options)
              : Row(children: [for (final o in options) Expanded(child: o)]),
        );
      });
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected ? colors.accent : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text(label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                      color: selected ? colors.onAccent : colors.muted,
                    )),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
