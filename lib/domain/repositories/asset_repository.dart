import '../models/personal_asset.dart';

/// Personal assets. Saving or deleting one never moves an account balance:
/// the cash side is the expense that paid for it, if any.
abstract class AssetRepository {
  /// Every asset, newest purchase first.
  Stream<List<PersonalAsset>> watchAssets();

  /// Adds or replaces the asset with [asset]'s id.
  Future<void> saveAsset(PersonalAsset asset);

  Future<void> deleteAsset(String id);
}
