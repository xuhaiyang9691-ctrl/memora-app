/// 零外部依赖的 RFC 4180 标准 CSV 编解码工具
/// 支持 UTF-8 BOM、双引号转义、字段内逗号与换行符
class CsvCodec {
  /// 将二维表格编码为标准 CSV 字符串（默认附带 UTF-8 BOM 便于 Excel 直接打开中文）
  static String encode(List<List<String>> rows, {bool includeBom = false}) {
    final buffer = StringBuffer();
    if (includeBom) {
      buffer.write('\uFEFF');
    }
    for (int i = 0; i < rows.length; i++) {
      final row = rows[i];
      for (int j = 0; j < row.length; j++) {
        if (j > 0) buffer.write(',');
        buffer.write(_escapeField(row[j]));
      }
      if (i < rows.length - 1) {
        buffer.write('\r\n');
      }
    }
    return buffer.toString();
  }

  /// 将 CSV 字符串解析为二维字符串列表
  static List<List<String>> decode(String input) {
    if (input.isEmpty) return [];

    // 去除 UTF-8 BOM
    String text = input.startsWith('\uFEFF') ? input.substring(1) : input;

    final List<List<String>> rows = [];
    List<String> currentRow = [];
    final StringBuffer currentField = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < text.length; i++) {
      final ch = text[i];

      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            // 转义双引号 ""
            currentField.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          currentField.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == ',') {
          currentRow.add(currentField.toString());
          currentField.clear();
        } else if (ch == '\r') {
          if (i + 1 < text.length && text[i + 1] == '\n') {
            i++;
          }
          currentRow.add(currentField.toString());
          currentField.clear();
          rows.add(currentRow);
          currentRow = [];
        } else if (ch == '\n') {
          currentRow.add(currentField.toString());
          currentField.clear();
          rows.add(currentRow);
          currentRow = [];
        } else {
          currentField.write(ch);
        }
      }
    }

    // 处理最后一行
    if (currentField.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(currentField.toString());
      rows.add(currentRow);
    }

    // 过滤完全空白的行
    return rows
        .where((row) => row.any((cell) => cell.trim().isNotEmpty))
        .toList();
  }

  static String _escapeField(String field) {
    final needsQuotes = field.contains(',') ||
        field.contains('"') ||
        field.contains('\n') ||
        field.contains('\r');
    if (!needsQuotes) return field;
    final escaped = field.replaceAll('"', '""');
    return '"$escaped"';
  }
}
