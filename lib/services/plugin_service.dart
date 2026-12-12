import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class PluginAction {
  final String type;
  final String label;
  final String value;

  const PluginAction({
    required this.type,
    required this.label,
    required this.value,
  });

  Map<String, dynamic> toJson() => {
        'type': type,
        'label': label,
        'value': value,
      };

  factory PluginAction.fromJson(Map<String, dynamic> json) => PluginAction(
        type: (json['type'] ?? '').toString(),
        label: (json['label'] ?? '').toString(),
        value: (json['value'] ?? '').toString(),
      );
}

class PluginManifest {
  final String id;
  final String name;
  final String version;
  final String description;
  final bool enabled;
  final List<PluginAction> actions;

  const PluginManifest({
    required this.id,
    required this.name,
    required this.version,
    required this.description,
    required this.enabled,
    required this.actions,
  });

  Map<String, dynamic> toJson() => {
        'schemaVersion': 1,
        'id': id,
        'name': name,
        'version': version,
        'description': description,
        'enabled': enabled,
        'actions': actions.map((action) => action.toJson()).toList(),
      };

  factory PluginManifest.fromJson(Map<String, dynamic> json) {
    if (json['schemaVersion'] != 1) {
      throw const FormatException('不支持的插件清单版本');
    }

    final id = (json['id'] ?? '').toString().trim();
    final name = (json['name'] ?? '').toString().trim();
    if (id.length < 3 ||
        id.length > 64 ||
        !RegExp(r'^[a-z0-9][a-z0-9._-]*$').hasMatch(id)) {
      throw const FormatException('插件 id 格式无效');
    }
    if (name.isEmpty || name.length > 60) {
      throw const FormatException('插件名称不能为空且不能超过 60 个字符');
    }

    final version = (json['version'] ?? '1.0').toString();
    final description = (json['description'] ?? '').toString();
    if (version.length > 24 || description.length > 300) {
      throw const FormatException('插件版本或描述过长');
    }

    final rawActions = json['actions'];
    if (rawActions is! List || rawActions.isEmpty || rawActions.length > 12) {
      throw const FormatException('actions 必须是 1 到 12 个操作的数组');
    }

    const allowedTypes = {'open_url', 'open_builtin'};
    const allowedPages = {'settings', 'schedule', 'downloads', 'offline_cache'};
    final actions = <PluginAction>[];
    for (final raw in rawActions) {
      if (raw is! Map) {
        throw const FormatException('操作格式无效');
      }
      final action = PluginAction.fromJson(Map<String, dynamic>.from(raw));
      if (!allowedTypes.contains(action.type)) {
        throw FormatException('不允许的操作类型：${action.type}');
      }
      if (action.label.trim().isEmpty ||
          action.label.length > 40 ||
          action.value.length > 2048) {
        throw const FormatException('操作名称或参数长度无效');
      }
      if (action.type == 'open_url') {
        final uri = Uri.tryParse(action.value);
        if (uri == null ||
            (uri.scheme != 'https' && uri.scheme != 'http') ||
            !uri.hasAuthority ||
            uri.userInfo.isNotEmpty) {
          throw const FormatException('open_url 仅允许不含用户凭据的完整 HTTP/HTTPS 地址');
        }
      }
      if (action.type == 'open_builtin' && !allowedPages.contains(action.value)) {
        throw const FormatException('未知的内置页面标识');
      }
      actions.add(action);
    }

    return PluginManifest(
      id: id,
      name: name,
      version: version,
      description: description,
      enabled: json['enabled'] != false,
      actions: List.unmodifiable(actions),
    );
  }

  PluginManifest copyWith({bool? enabled}) => PluginManifest(
        id: id,
        name: name,
        version: version,
        description: description,
        enabled: enabled ?? this.enabled,
        actions: actions,
      );
}

class PluginService {
  static const _key = 'installed_manifest_plugins_v1';

  Future<List<PluginManifest>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final plugins = <PluginManifest>[];
      final seenIds = <String>{};
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final plugin = PluginManifest.fromJson(Map<String, dynamic>.from(item));
          if (seenIds.add(plugin.id)) plugins.add(plugin);
        } on FormatException {
          // Keep valid installed plugins even if one saved entry is corrupted.
        }
      }
      return plugins;
    } on FormatException {
      return [];
    }
  }

  Future<void> _save(List<PluginManifest> plugins) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(plugins.map((plugin) => plugin.toJson()).toList()),
    );
  }

  Future<void> installFromJson(String source) async {
    if (source.length > 64 * 1024) {
      throw const FormatException('插件清单不能超过 64 KB');
    }
    final decoded = jsonDecode(source);
    if (decoded is! Map) {
      throw const FormatException('插件文件顶层必须是 JSON 对象');
    }
    final manifest = PluginManifest.fromJson(Map<String, dynamic>.from(decoded));
    final plugins = await load();
    final index = plugins.indexWhere((plugin) => plugin.id == manifest.id);
    if (index >= 0) {
      plugins[index] = manifest;
    } else {
      plugins.add(manifest);
    }
    await _save(plugins);
  }

  Future<void> setEnabled(String id, bool enabled) async {
    final plugins = await load();
    final index = plugins.indexWhere((plugin) => plugin.id == id);
    if (index < 0) return;
    plugins[index] = plugins[index].copyWith(enabled: enabled);
    await _save(plugins);
  }

  Future<void> remove(String id) async {
    final plugins = await load();
    plugins.removeWhere((plugin) => plugin.id == id);
    await _save(plugins);
  }
}
