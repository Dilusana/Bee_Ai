import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../state/app_controller.dart';
import 'main_navigation_shell.dart';

class BeeApp extends StatefulWidget {
  const BeeApp({
    super.key,
    this.controller,
  });

  final AppController? controller;

  @override
  State<BeeApp> createState() => _BeeAppState();
}

class _BeeAppState extends State<BeeApp> with WidgetsBindingObserver {
  late final AppController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? AppController();
    _controller.initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Automatically drain & display WhatsApp/Gmail alerts captured while
      // the phone was locked or while using other apps.
      _controller.refreshNotificationMonitorStatus();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bee',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: MainNavigationShell(controller: _controller),
    );
  }
}
