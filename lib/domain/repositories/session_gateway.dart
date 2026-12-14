/// Opens and closes the app's on-device session (its Cocoon file plus the
/// session-scoped repositories).
abstract class SessionGateway {
  Future<void> open();
  Future<void> close();

  /// Closes the session and deletes the data file on this device.
  Future<void> deleteLocalData();
}
