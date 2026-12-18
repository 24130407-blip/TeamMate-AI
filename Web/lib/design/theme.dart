import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const ink = Color(0xff172b4d);
const primary = Color(0xff635bff);
const blue = Color(0xff3b82f6);
const success = Color(0xff22c55e);
const warning = Color(0xfff59e0b);
const danger = Color(0xffef4444);
const violet = Color(0xff8b5cf6);
const canvas = Color(0xfff6f7fb);
const teal = primary;
const stateColors = {
  'todo': Color(0xff94a3b8),
  'progress': blue,
  'review': warning,
  'done': success,
};
const priorityColors = {
  'low': Color(0xff64748b),
  'medium': blue,
  'high': Color(0xffc76b09),
  'urgent': danger,
};

class Appearance extends ChangeNotifier {
  ThemeMode mode = ThemeMode.system;
  Future<void> init() async {
    final saved = (await SharedPreferences.getInstance()).getString(
      'appearance',
    );
    mode =
        ThemeMode.values.where((m) => m.name == saved).firstOrNull ??
        ThemeMode.system;
    notifyListeners();
  }

  Future<void> change(ThemeMode next) async {
    mode = next;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(
      'appearance',
      next.name,
    );
  }
}

ThemeData design(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final text = dark ? const Color(0xffe7ecff) : ink;
  final sheet = dark ? const Color(0xff1d2539) : Colors.white;
  final background = dark ? const Color(0xff101728) : canvas;
  final colors =
      ColorScheme.fromSeed(seedColor: primary, brightness: brightness).copyWith(
        primary: dark ? const Color(0xffb5afff) : primary,
        secondary: dark ? const Color(0xff91b6ff) : blue,
        surface: sheet,
        onSurface: text,
        error: dark ? const Color(0xffff9898) : const Color(0xffc83142),
        outlineVariant: dark
            ? const Color(0xff36405b)
            : const Color(0xffe6eaf3),
      );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(15),
    borderSide: BorderSide(color: colors.outlineVariant),
  );
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'BeVietnamPro',
    colorScheme: colors,
    scaffoldBackgroundColor: background,
  );
  return base.copyWith(
    textTheme: base.textTheme
        .apply(bodyColor: text, displayColor: text)
        .copyWith(
          titleLarge: TextStyle(
            fontSize: 20,
            letterSpacing: -.55,
            fontWeight: FontWeight.w700,
            color: text,
          ),
          titleMedium: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: text,
          ),
          bodyMedium: TextStyle(fontSize: 14, height: 1.48, color: text),
        ),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: text,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'BeVietnamPro',
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: text,
      ),
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, thickness: 1),
    cardTheme: CardThemeData(
      color: sheet,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: sheet,
      height: 74,
      indicatorColor: colors.primary.withValues(alpha: .12),
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontSize: 11, color: text, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: sheet,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: colors.primary, width: 1.6),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    iconButtonTheme: const IconButtonThemeData(
      style: ButtonStyle(minimumSize: WidgetStatePropertyAll(Size.square(48))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}

class Tag extends StatelessWidget {
  const Tag(this.text, this.color, {super.key});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final foreground = Color.lerp(
      color,
      dark ? Colors.white : Colors.black,
      dark ? 0.45 : 0.25,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Text(
          text,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 11,
            color: foreground,
          ),
        ),
      ),
    );
  }
}

class Skeleton extends StatefulWidget {
  const Skeleton({super.key});
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 820),
  )..repeat(reverse: true);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: SafeArea(
      child: FadeTransition(
        opacity: Tween(begin: .42, end: .95).animate(controller),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            for (final h in [50.0, 168.0, 38.0, 84.0, 84.0, 84.0])
              Container(
                height: h,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
