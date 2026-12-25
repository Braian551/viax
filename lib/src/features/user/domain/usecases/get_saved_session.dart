import 'package:viax/src/core/error/result.dart';
import '../entities/auth_session.dart';
import '../repositories/user_repository.dart';

/// Recupera la sesión guardada sin borrarla al vencer el acceso breve.
class GetSavedSession {
  final UserRepository repository;

  GetSavedSession(this.repository);

  Future<Result<AuthSession?>> call() {
    return repository.getSavedSession();
  }
}
