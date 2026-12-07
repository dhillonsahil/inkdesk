import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inkdesk/settings/screens/settings_screen.dart';
import 'package:inkdesk/ui/screens/custom_notebook_screen.dart';
import 'package:inkdesk/ui/screens/home_screen.dart';
import 'package:inkdesk/ui/screens/pdf_notebook_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Named route paths for InkDesk desktop navigation.
abstract final class AppRoutes {
  /// Home & recent documents hub.
  static const String home = '/';

  /// PDF annotation notebook workspace.
  static const String pdfNotebook = '/pdf';

  /// Custom ruled/graph/dot-grid notebook workspace.
  static const String customNotebook = '/notebook';

  /// Application settings & Wacom/shortcut configuration.
  static const String settings = '/settings';
}

/// Riverpod provider exposing the configured [GoRouter].
final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.home,
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.home,
        pageBuilder: (context, state) => const NoTransitionPage<void>(
          child: HomeScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.pdfNotebook,
        pageBuilder: (context, state) => const NoTransitionPage<void>(
          child: PdfNotebookScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.customNotebook,
        pageBuilder: (context, state) => const NoTransitionPage<void>(
          child: CustomNotebookScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.settings,
        pageBuilder: (context, state) => const NoTransitionPage<void>(
          child: SettingsScreen(),
        ),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Text('Route not found: ${state.uri}'),
      ),
    ),
  );
});
