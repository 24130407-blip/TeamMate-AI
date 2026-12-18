import 'package:material_ui/material_ui.dart';

import '../design/theme.dart';
export '../design/theme.dart';

import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/workspace.dart';
import '../features/auth/auth_screen.dart';
import '../features/dashboard/dashboard.dart';
import '../features/projects/project_screen.dart';
import '../features/teams/group_chat_screen.dart';
import '../features/teams/team_screen.dart';

class TeamMateApp extends StatefulWidget {
  const TeamMateApp({super.key});

  @override
  State<TeamMateApp> createState() => _TeamMateAppState();
}

class _TeamMateAppState extends State<TeamMateApp> {
  final appearance = Appearance()..init();
  late final session = Session(WorkspaceRepository());
  late final router = GoRouter(
    refreshListenable: session,
    initialLocation: '/home',
    redirect: (context, state) {
      final location = state.matchedLocation;
      if (session.creatingAccount) return null;
      if (session.waiting) return location == '/loading' ? null : '/loading';
      if (session.user == null) return location == '/auth' ? null : '/auth';
      if (location == '/auth' || location == '/loading') return '/home';
      return null;
    },
    routes: [
      GoRoute(
        path: '/loading',
        builder: (_, _) =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(path: '/auth', builder: (_, _) => const AuthScreen()),
      GoRoute(
        path: '/home',
        builder: (_, _) => const Dashboard(),
        routes: [
          GoRoute(
            path: 'team/:team',
            builder: (_, state) =>
                TeamScreen(teamId: state.pathParameters['team']!),
            routes: [
              GoRoute(
                path: 'chat',
                builder: (_, state) => GroupChatScreen(
                  teamId: state.pathParameters['team']!,
                  name: state.uri.queryParameters['name'] ?? '',
                  messageId: state.uri.queryParameters['message'],
                ),
              ),
              GoRoute(
                path: 'project/:project',
                builder: (_, state) => ProjectScreen(
                  teamId: state.pathParameters['team']!,
                  projectId: state.pathParameters['project']!,
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  @override
  void dispose() {
    appearance.dispose();
    router.dispose();
    session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider.value(
    value: session,
    child: Provider.value(
      value: session.repository,
      child: ChangeNotifierProvider.value(
        value: appearance,
        child: Consumer<Appearance>(
          builder: (context, prefs, _) => MaterialApp.router(
            locale: const Locale('vi'),
            supportedLocales: const [Locale('vi')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            themeMode: prefs.mode,
            darkTheme: design(Brightness.dark),
            debugShowCheckedModeBanner: false,
            title: 'TeamMate AI',
            routerConfig: router,
            theme: design(Brightness.light),
          ),
        ),
      ),
    ),
  );
}
