import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:grabitt/widgets/offline_banner.dart';
import 'package:provider/provider.dart';
import 'package:grabitt/services/notification_service.dart';
import 'package:grabitt/app_State/locale_provider.dart';
import 'package:grabitt/l10n/app_localizations.dart';
import 'theme/app_theme.dart';
import 'pages/splash_page.dart';

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      NotificationService.instance.checkAndNotify();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: LocaleProvider.instance,
      child: Consumer<LocaleProvider>(
        builder: (context, localeProvider, _) {
          return MaterialApp(
            navigatorKey: NotificationService.navigatorKey,
            title: 'GraBiTT',
            debugShowCheckedModeBanner: false,
            theme: lightTheme,
            darkTheme: darkTheme,
            themeMode: ThemeMode.light,
            locale: localeProvider.locale,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: LocaleProvider.supportedLocales,
            builder: (context, child) {
              final media = MediaQuery.of(context);
              final maxScale = media.size.width < 350 ? 1.05 : 1.15;
              final factor = media.textScaler
                  .scale(1.0)
                  .clamp(1.0, maxScale)
                  .toDouble();
              return MediaQuery(
                data: media.copyWith(textScaler: TextScaler.linear(factor)),
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: const OfflineBanner(child: SplashPage()),
          );
        },
      ),
    );
  }
}
