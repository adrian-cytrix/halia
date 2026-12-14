part of 'asset_bloc.dart';

sealed class AssetState extends Equatable {
  const AssetState();

  @override
  List<Object?> get props => [];
}

final class AssetLoading extends AssetState {
  const AssetLoading();
}

final class AssetLoaded extends AssetState {
  const AssetLoaded(this.assets, {this.failure, this.failureSeq = 0});

  /// Newest purchase first.
  final List<PersonalAsset> assets;

  /// The last write that failed, shown once by the UI.
  final Failure? failure;
  final int failureSeq;

  PersonalAsset? byId(String id) => assets.where((a) => a.id == id).firstOrNull;

  AssetLoaded withFailure(Failure f, int seq) =>
      AssetLoaded(assets, failure: f, failureSeq: seq);

  @override
  List<Object?> get props => [assets, failure, failureSeq];
}

final class AssetError extends AssetState {
  const AssetError(this.failure);

  final Failure failure;

  @override
  List<Object?> get props => [failure];
}
