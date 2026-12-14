import 'package:cocoon/cocoon.dart';
import 'package:injectable/injectable.dart';

import '../../domain/clock.dart';
import '../../domain/failures.dart';
import '../../domain/models/personal_asset.dart';
import '../../domain/repositories/asset_repository.dart';
import '../cocoon/docs/asset_doc.dart';
import '../core/storage_guard.dart';
import '../mappers/asset_mapper.dart';

@Scope('session')
@LazySingleton(as: AssetRepository)
final class CocoonAssetRepository implements AssetRepository {
  CocoonAssetRepository(this._db, this._clock);

  final Cocoon _db;
  final Clock _clock;

  CollectionRef<AssetDoc> get _assets => _db.collection(assets);

  @override
  Stream<List<PersonalAsset>> watchAssets() => _assets
      .orderBy(AssetDoc$.acquiredAt, descending: true)
      .watch()
      .map((page) => [for (final s in page.docs) s.toDomain()])
      .guarded('watchAssets');

  @override
  Future<void> saveAsset(PersonalAsset asset) async {
    if (asset.name.trim().isEmpty) {
      throw const ValidationFailure('Give the asset a name.');
    }
    if (!asset.cost.isPositive) {
      throw const ValidationFailure('Enter what it cost.');
    }
    if (asset.usefulLifeMonths <= 0) {
      throw const ValidationFailure('Enter how long it will last.');
    }
    return guardStorage(
      'saveAsset',
      () => _db.runTransaction((tx) async {
        final ref = _assets.doc(asset.id);
        final old = await tx.get(ref);
        await tx.set(
          ref,
          asset.toDoc(now: _clock.now(), createdAt: old?.data.createdAt),
        );
      }),
    );
  }

  @override
  Future<void> deleteAsset(String id) =>
      guardStorage('deleteAsset', () => _assets.doc(id).delete());
}
