import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../services/auth_service.dart';

class AuthProvider extends ChangeNotifier {
  final AuthService _authService;

  AppUser? _user;
  bool _isInitializing = true;
  bool _isLoading = false;
  String? _error;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<AppUser?>? _profileSub;

  AuthProvider(this._authService) {
    _listenToAuth();
  }

  AppUser? get user => _user;
  bool get isInitializing => _isInitializing;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isAuthenticated => _user != null;

  void _listenToAuth() {
    _authSub = _authService.authStateChanges.listen((firebaseUser) {
      _profileSub?.cancel();
      if (firebaseUser == null) {
        _user = null;
        _isInitializing = false;
        notifyListeners();
        return;
      }

      _profileSub = _authService.watchUserProfile(firebaseUser.uid).listen(
        (profile) {
          if (profile != null && !profile.isActive) {
            _error = 'Your account has been deactivated by an administrator.';
            _authService.signOut();
            _user = null;
          } else {
            _user = profile;
          }
          _isInitializing = false;
          notifyListeners();
        },
        onError: (e) {
          _error = e.toString();
          _isInitializing = false;
          notifyListeners();
        },
      );
    });
  }

  Future<bool> signIn(String email, String password) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _user = await _authService.signIn(email: email, password: password);
      _isLoading = false;
      notifyListeners();
      return true;
    } on FirebaseAuthException catch (e) {
      _error = _friendlyAuthError(e);
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> signOut() async {
    _error = null;
    await _authService.signOut();
    _user = null;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  String _friendlyAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Invalid email or password.';
      case 'user-disabled':
        return e.message ?? 'This account has been disabled.';
      case 'email-already-in-use':
        return 'An account with this email already exists.';
      case 'weak-password':
        return 'Password should be at least 6 characters.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      default:
        return e.message ?? 'Authentication failed (${e.code}).';
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _profileSub?.cancel();
    super.dispose();
  }
}
