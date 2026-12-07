import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/app/router.dart';
import 'package:inkdesk/app/theme.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/settings/controllers/settings_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Root InkDesk Flutter application widget configuring Material 3 theming,
/// UI scaling, and GoRouter desktop navigation.
class InkDeskApp extends ConsumerWidget {
  /// Creates an [InkDeskApp].
  const InkDeskApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider).settings;
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: InkDeskTheme.light(),
      darkTheme: InkDeskTheme.dark(),
      themeMode: settings.flutterThemeMode,
      routerConfig: router,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(settings.uiScale),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
