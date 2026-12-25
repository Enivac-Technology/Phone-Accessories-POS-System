import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../models/app_user.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _usersRef =>
      _db.collection('users');

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentFirebaseUser => _auth.currentUser;

  Future<AppUser?> getUserProfile(String uid) async {
    final doc = await _usersRef.doc(uid).get();
    if (!doc.exists || doc.data() == null) return null;
    return AppUser.fromMap(doc.id, doc.data()!);
  }

  Stream<AppUser?> watchUserProfile(String uid) {
    return _usersRef.doc(uid).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return AppUser.fromMap(doc.id, doc.data()!);
    });
  }

  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final uid = credential.user!.uid;
    final profile = await getUserProfile(uid);

    if (profile == null) {
      // Fallback profile if the user was created directly in Firebase Console.
      final fallback = AppUser(
        uid: uid,
        name: credential.user?.displayName ?? email.split('@').first,
        email: email.trim(),
        role: UserRole.cashier,
        isActive: true,
        createdAt: DateTime.now(),
      );
      await _usersRef.doc(uid).set(fallback.toMap());
      return fallback;
    }

    if (!profile.isActive) {
      await _auth.signOut();
      throw FirebaseAuthException(
        code: 'user-disabled',
        message: 'Your account has been deactivated by an administrator.',
      );
    }

    return profile;
  }

  /// Allows an Admin to create a new staff account without signing themselves out.
  Future<AppUser> createStaffAccount({
    required String name,
    required String email,
    required String password,
    required UserRole role,
  }) async {
    FirebaseApp? secondaryApp;
    try {
      secondaryApp = await Firebase.initializeApp(
        name: 'staff_creator_${DateTime.now().millisecondsSinceEpoch}',
        options: Firebase.app().options,
      );
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final credential = await secondaryAuth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final uid = credential.user!.uid;
      await credential.user?.updateDisplayName(name.trim());

      final newUser = AppUser(
        uid: uid,
        name: name.trim(),
        email: email.trim(),
        role: role,
        isActive: true,
        createdAt: DateTime.now(),
      );
      await _usersRef.doc(uid).set(newUser.toMap());
      await secondaryAuth.signOut();
      return newUser;
    } finally {
      await secondaryApp?.delete();
    }
  }

  Future<void> signOut() async {
    await _auth.signOut();
  }
}
