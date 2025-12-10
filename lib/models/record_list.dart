// record_list.dart - 歷史記錄列表資料模型
import 'dart:convert';

/// 記錄摘要 - 用於列表顯示
class RecordSummary {
  final String filename;
  final int size;
  final String? timestamp;  // 可選，格式: YYYYMMDD_HHMMSS

  RecordSummary({
    required this.filename,
    required this.size,
    this.timestamp,
  });

  factory RecordSummary.fromJson(Map<String, dynamic> json) {
    return RecordSummary(
      filename: json['filename'] as String,
      size: json['size'] as int,
      timestamp: json['timestamp'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'filename': filename,
      'size': size,
      if (timestamp != null) 'timestamp': timestamp,
    };
  }

  /// 從檔名提取日期時間字串（例如：REC_20251120_162625.json -> 2025-11-20 16:26:25）
  String get dateTimeString {
    try {
      // 移除前綴和副檔名：REC_20251120_162625.json -> 20251120_162625
      String cleaned = filename
          .replaceAll('REC_', '')
          .replaceAll('.json', '');
      
      // 分割日期和時間：20251120_162625 -> [20251120, 162625]
      List<String> parts = cleaned.split('_');
      if (parts.length != 2) return filename;
      
      String datePart = parts[0]; // 20251120
      String timePart = parts[1]; // 162625
      
      // 格式化日期：20251120 -> 2025-11-20
      String year = datePart.substring(0, 4);
      String month = datePart.substring(4, 6);
      String day = datePart.substring(6, 8);
      
      // 格式化時間：162625 -> 16:26:25
      String hour = timePart.substring(0, 2);
      String minute = timePart.substring(2, 4);
      String second = timePart.substring(4, 6);
      
      return '$year-$month-$day $hour:$minute:$second';
    } catch (e) {
      return filename;
    }
  }

  /// 簡短的日期顯示（例如：11/20 16:26）
  String get shortDateString {
    try {
      String cleaned = filename
          .replaceAll('REC_', '')
          .replaceAll('.json', '');
      
      List<String> parts = cleaned.split('_');
      if (parts.length != 2) return filename;
      
      String datePart = parts[0];
      String timePart = parts[1];
      
      String month = datePart.substring(4, 6);
      String day = datePart.substring(6, 8);
      
      String hour = timePart.substring(0, 2);
      String minute = timePart.substring(2, 4);
      
      return '$month/$day $hour:$minute';
    } catch (e) {
      return filename;
    }
  }
}

/// 記錄列表
class RecordList {
  final int total;           // 總記錄數
  final int page;            // 當前頁碼
  final int pageSize;        // 每頁筆數
  final bool hasMore;        // 是否有下一頁
  final List<RecordSummary> records;

  RecordList({
    required this.total,
    required this.page,
    required this.pageSize,
    required this.hasMore,
    required this.records,
  });

  factory RecordList.fromJson(Map<String, dynamic> json) {
    return RecordList(
      total: json['total'] as int,
      page: json['page'] as int? ?? 0,
      pageSize: json['page_size'] as int? ?? 20,
      hasMore: json['has_more'] as bool? ?? false,
      records: (json['records'] as List<dynamic>)
          .map((item) => RecordSummary.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  factory RecordList.fromJsonString(String jsonString) {
    final Map<String, dynamic> json = jsonDecode(jsonString);
    return RecordList.fromJson(json);
  }

  Map<String, dynamic> toJson() {
    return {
      'total': total,
      'page': page,
      'page_size': pageSize,
      'has_more': hasMore,
      'records': records.map((r) => r.toJson()).toList(),
    };
  }

  /// 空列表
  static RecordList empty() {
    return RecordList(
      total: 0,
      page: 0,
      pageSize: 20,
      hasMore: false,
      records: [],
    );
  }
}
