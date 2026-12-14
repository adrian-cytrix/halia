part of 'asset_bloc.dart';

sealed class AssetEvent extends Equatable {
  const AssetEvent();

  @override
  List<Object?> get props => [];
}

final class LoadAssets extends AssetEvent {
  const LoadAssets();
}

/// Adds or replaces an asset. Never moves cash.
final class SaveAsset extends AssetEvent {
  const SaveAsset(this.asset);

  final PersonalAsset asset;

  @override
  List<Object?> get props => [asset];
}

final class DeleteAsset extends AssetEvent {
  const DeleteAsset(this.id);

  final String id;

  @override
  List<Object?> get props => [id];
}
