import 'dart:async';

import 'package:minimal_ui/minimal_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'injection.dart';
import 'presentation/app/halia_app.dart';
import 'presentation/bloc/session/session_cubit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await minimalLoadFonts(); // bundled Geist faces, before the first frame
  configureInjection();
  unawaited(getIt<SessionCubit>().start());
  runApp(const HaliaApp());
}
