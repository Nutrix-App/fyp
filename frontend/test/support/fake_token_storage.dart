import 'package:nutrix/services/token_storage.dart';

/// In-memory [TokenStorage] for widget tests — avoids touching the real
/// flutter_secure_storage platform channel, which isn't available under
/// `flutter test`.
class FakeTokenStorage implements TokenStorage {
  String? savedToken;

  @override
  Future<void> saveToken(String token) async => savedToken = token;

  @override
  Future<String?> readToken() async => savedToken;

  @override
  Future<void> deleteToken() async => savedToken = null;
}
