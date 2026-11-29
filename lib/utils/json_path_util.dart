class JsonPathUtil {
  /// 极简版 JSONPath 提取器
  /// 支持格式如：$.data.list、data.list、$.result[*]、data.books
  static List<dynamic> extractList(dynamic json, String path) {
    if (json == null || path.isEmpty) return [];
    
    // 清理路径符号
    String cleanPath = path.trim();
    // 🔥 修复：使用 r 前缀将字符串变为 raw string，避免 $ 被当作变量插值
    if (cleanPath.startsWith(r'$.')) {
      cleanPath = cleanPath.substring(2);
    } else if (cleanPath.startsWith(r'$')) {
      cleanPath = cleanPath.substring(1);
    }
    if (cleanPath.startsWith('.')) cleanPath = cleanPath.substring(1);
    
    // 移除通配符 [*]
    cleanPath = cleanPath.replaceAll('[*]', '');

    final keys = cleanPath.split('.');
    dynamic current = json;

    for (final key in keys) {
      if (key.isEmpty) continue;
      
      if (current is Map) {
        current = current[key];
      } else if (current is List) {
        // 如果遇到列表，默认取第一个元素的对应字段
        if (current.isNotEmpty) {
          current = current[0];
          if (current is Map) {
            current = current[key];
          }
        } else {
          return [];
        }
      } else {
        return [];
      }

      if (current == null) return [];
    }

    if (current is List) {
      return current;
    } else if (current != null) {
      return [current];
    }
    return [];
  }

  /// 从单个 JSON 节点中提取字符串字段
  static String extractString(dynamic node, String key) {
    if (node is Map && node.containsKey(key)) {
      return node[key]?.toString() ?? '';
    }
    return '';
  }
}
