sealed class AppFailure implements Exception {
  final String message;
  AppFailure(this.message);
  @override
  String toString() => message;
}

class NetworkFailure extends AppFailure {
  NetworkFailure(super.message);
}

class ParseFailure extends AppFailure {
  ParseFailure(super.message);
}

class ChallengeFailure extends AppFailure {
  ChallengeFailure() : super('遭遇站点安全验证');
}

class SourceUnavailableFailure extends AppFailure {
  SourceUnavailableFailure(super.message);
}
