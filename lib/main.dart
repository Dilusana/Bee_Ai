import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/bee_app.dart';
import 'core/theme/app_colors.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: AppColors.bgBar,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const BeeApp());
}
