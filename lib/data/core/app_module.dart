import 'package:http/http.dart' as http;
import 'package:injectable/injectable.dart';

import '../../domain/clock.dart';

/// App-wide third-party instances.
@module
abstract class AppModule {
  @lazySingleton
  http.Client get httpClient => http.Client();

  @lazySingleton
  Clock get clock => const Clock();
}
