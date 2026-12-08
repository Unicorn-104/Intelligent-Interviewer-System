import 'package:flutter/foundation.dart';

/// Global notification for an authenticated request rejected with 401.
///
/// The login page is mounted for the whole application lifetime and listens to
/// this controller. When a token expires, it clears the local session and swaps
/// the authenticated shell for the login view immediately.
class SessionExpiryController extends ChangeNotifier {
  SessionExpiryController._();

  static final SessionExpiryController instance = SessionExpiryController._();

  /// Emits one event for each unauthorized authenticated request.
  ///
  /// The login page guards against overlapping events, so repeated 401s from
  /// concurrent requests cannot produce multiple session resets.
  void expire() => notifyListeners();
}
