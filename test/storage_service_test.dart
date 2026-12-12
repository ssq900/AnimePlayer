import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:anime_aggregator/services/storage_service.dart';
import 'package:anime_aggregator/models/rule.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late StorageService storage;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = StorageService();
  });

  test('rules round-trip through the current StorageService API', () async {
    final rule = AnimeRule(id: 'r1', name: 'source',
        baseUrl: 'https://example.com', searchSelector: '//div');
    await storage.saveRules([rule]);
    final loaded = await storage.loadRules();
    expect(loaded, hasLength(1));
    expect(loaded.single.id, 'r1');
    expect(loaded.single.baseUrl, 'https://example.com');
  });

  test('corrupt rule JSON returns an empty list without crashing', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('anime_rules', '{broken json');
    expect(await storage.loadRules(), isEmpty);
  });
}
