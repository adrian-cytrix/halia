import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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

  /// System keychain for the assistant's API keys. On macOS the login
  /// keychain, which needs no Keychain Sharing entitlement.
  @lazySingleton
  FlutterSecureStorage get secureStorage => const FlutterSecureStorage(
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );
}
