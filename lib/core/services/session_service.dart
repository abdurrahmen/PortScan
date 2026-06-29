import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SessionService {
  static const _companyIdKey  = 'ps_company_id';
  static const _memberIdKey   = 'ps_member_id';
  static const _roleKey       = 'ps_role';
  static const _nameKey       = 'ps_member_name';
  static const _companyNameKey = 'ps_company_name';
  static const _joinCodeKey   = 'ps_join_code';

  final _storage = const FlutterSecureStorage();

  Future<void> saveSession({
    required String companyId,
    required String memberId,
    required String role,
    required String name,
    required String joinCode,
    String companyName = '',
  }) async {
    await _storage.write(key: _companyIdKey, value: companyId);
    await _storage.write(key: _memberIdKey, value: memberId);
    await _storage.write(key: _roleKey, value: role);
    await _storage.write(key: _nameKey, value: name);
    await _storage.write(key: _companyNameKey, value: companyName);
    await _storage.write(key: _joinCodeKey, value: joinCode);
  }

  Future<AppSession?> loadSession() async {
    final companyId = await _storage.read(key: _companyIdKey);
    final memberId = await _storage.read(key: _memberIdKey);
    final role = await _storage.read(key: _roleKey);
    final name = await _storage.read(key: _nameKey);
    final companyName = await _storage.read(key: _companyNameKey);
    final joinCode = await _storage.read(key: _joinCodeKey);

    if (companyId != null && memberId != null && role != null && name != null && joinCode != null) {
      return AppSession(
        companyId: companyId,
        memberId: memberId,
        role: role,
        name: name,
        companyName: companyName ?? '',
        joinCode: joinCode,
      );
    }
    return null;
  }

  Future<void> clearSession() async {
    await _storage.delete(key: _companyIdKey);
    await _storage.delete(key: _memberIdKey);
    await _storage.delete(key: _roleKey);
    await _storage.delete(key: _nameKey);
    await _storage.delete(key: _companyNameKey);
    await _storage.delete(key: _joinCodeKey);
  }

  Future<void> clearMemberOnly() async {
    await _storage.delete(key: _memberIdKey);
    await _storage.delete(key: _roleKey);
    await _storage.delete(key: _nameKey);
  }
}

class AppSession {
  final String companyId;
  final String memberId;
  final String role;        // 'boss' | 'employee'
  final String name;
  final String companyName;
  final String joinCode;

  AppSession({
    required this.companyId,
    required this.memberId,
    required this.role,
    required this.name,
    this.companyName = '',
    required this.joinCode,
  });

  String get memberName => name;

  String get displayCompanyName =>
      companyName.isNotEmpty ? companyName : 'Mon entreprise';
}

class SessionNotifier extends StateNotifier<AppSession?> {
  final SessionService _sessionService = SessionService();

  SessionNotifier() : super(null);

  Future<void> init() async {
    try {
      state = await _sessionService.loadSession();
    } catch (e) {
      debugPrint('[SESSION] Failed to load session: $e');
      state = null;
    }
  }

  Future<void> setSession(AppSession session) async {
    await _sessionService.saveSession(
      companyId: session.companyId,
      memberId: session.memberId,
      role: session.role,
      name: session.name,
      companyName: session.companyName,
      joinCode: session.joinCode,
    );
    state = session;
  }

  Future<void> logout() async {
    await _sessionService.clearSession();
    state = null;
  }

  Future<void> switchProfile() async {
    final current = state;
    if (current != null) {
      await _sessionService.clearMemberOnly();
      state = AppSession(
        companyId: current.companyId,
        memberId: '',
        role: '',
        name: '',
        companyName: current.companyName,
        joinCode: current.joinCode,
      );
    }
  }

  Future<void> updateCompanyIdOnly(String newCompanyId, String joinCode) async {
    await _sessionService.saveSession(
      companyId: newCompanyId,
      memberId: '',
      role: '',
      name: '',
      joinCode: joinCode,
    );
    state = AppSession(
      companyId: newCompanyId,
      memberId: '',
      role: '',
      name: '',
      companyName: '',
      joinCode: joinCode,
    );
  }
}

final sessionProvider = StateNotifierProvider<SessionNotifier, AppSession?>((ref) {
  return SessionNotifier();
});

class AppException implements Exception {
  final String message;
  AppException(this.message);

  @override
  String toString() => message;
}
