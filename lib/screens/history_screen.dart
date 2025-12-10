import 'dart:async';
import 'package:flutter/material.dart';
import '../ble_service.dart';
import '../models/record_list.dart';
import 'record_detail_screen.dart';

class HistoryScreen extends StatefulWidget {
  final BLEService bleService;

  const HistoryScreen({
    super.key,
    required this.bleService,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final List<RecordSummary> _allRecords = [];
  int _totalRecords = 0;
  int _currentPage = 0;
  bool _hasMore = false;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  String? _errorMessage;
  StreamSubscription<String>? _recordListSubscription;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    
    // 監聽記錄列表
    _recordListSubscription = widget.bleService.recordListStream.listen((jsonString) {
      print('[HistoryScreen] 收到記錄列表 JSON (${jsonString.length} bytes)');
      print('[HistoryScreen] 原始 JSON: $jsonString');
      
      try {
        final recordList = RecordList.fromJsonString(jsonString);
        print('[HistoryScreen] ✅ 解析成功');
        print('[HistoryScreen] - 頁碼: ${recordList.page}');
        print('[HistoryScreen] - 總數: ${recordList.total}');
        print('[HistoryScreen] - 本頁筆數: ${recordList.records.length}');
        print('[HistoryScreen] - 是否有更多: ${recordList.hasMore}');
        
        setState(() {
          // 如果是第一頁，清空舊資料
          if (recordList.page == 0) {
            _allRecords.clear();
          }
          
          // 添加新資料
          _allRecords.addAll(recordList.records);
          _totalRecords = recordList.total;
          _currentPage = recordList.page;
          _hasMore = recordList.hasMore;
          _isLoading = false;
          _isLoadingMore = false;
          _errorMessage = null;
        });
      } catch (e, stackTrace) {
        print('[HistoryScreen] ❌ 解析錯誤: $e');
        print('[HistoryScreen] Stack trace: $stackTrace');
        setState(() {
          _errorMessage = '解析記錄列表失敗: $e';
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    });
    
    // 設置滾動監聽（接近底部時自動載入下一頁）
    _scrollController.addListener(_onScroll);
    
    // 自動載入第一頁
    _loadRecordList();
  }

  @override
  void dispose() {
    _recordListSubscription?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    // 當滾動到距離底部 200 像素時，載入下一頁
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
      if (_hasMore && !_isLoadingMore) {
        _loadMoreRecords();
      }
    }
  }

  Future<void> _loadRecordList() async {
    if (!widget.bleService.isConnected) {
      setState(() {
        _errorMessage = '未連接到裝置';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    print('[HistoryScreen] 請求第 0 頁...');
    final success = await widget.bleService.requestRecordList(page: 0, pageSize: 20);
    if (!success) {
      setState(() {
        _errorMessage = '請求記錄列表失敗';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMoreRecords() async {
    if (!widget.bleService.isConnected || !_hasMore || _isLoadingMore) {
      return;
    }

    setState(() {
      _isLoadingMore = true;
    });

    final nextPage = _currentPage + 1;
    print('[HistoryScreen] 請求第 $nextPage 頁...');
    
    final success = await widget.bleService.requestRecordList(page: nextPage, pageSize: 20);
    if (!success) {
      setState(() {
        _errorMessage = '載入更多記錄失敗';
        _isLoadingMore = false;
      });
    }
  }

  void _openRecordDetail(RecordSummary record) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RecordDetailScreen(
          bleService: widget.bleService,
          recordSummary: record,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('歷史記錄'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _isLoading ? null : _loadRecordList,
            tooltip: '重新載入',
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    // 顯示錯誤訊息
    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              _errorMessage!,
              style: const TextStyle(fontSize: 16, color: Colors.red),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadRecordList,
              icon: const Icon(Icons.refresh),
              label: const Text('重試'),
            ),
          ],
        ),
      );
    }

    // 顯示載入中
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text(
              '正在載入記錄...',
              style: TextStyle(fontSize: 16),
            ),
          ],
        ),
      );
    }

    // 顯示空列表
    if (_totalRecords == 0 && !_isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.folder_open, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              '目前沒有任何記錄',
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(
              '開始錄音後，記錄會顯示在這裡',
              style: TextStyle(fontSize: 14, color: Colors.grey[500]),
            ),
          ],
        ),
      );
    }

    // 顯示記錄列表
    return Column(
      children: [
        // 統計資訊卡片
        Container(
          padding: const EdgeInsets.all(16),
          color: Colors.blue.shade50,
          child: Row(
            children: [
              const Icon(Icons.folder, color: Colors.blue),
              const SizedBox(width: 12),
              Text(
                '共 $_totalRecords 筆記錄 (已載入 ${_allRecords.length} 筆)',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.blue,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        
        // 記錄列表
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            itemCount: _allRecords.length + (_hasMore ? 1 : 0),
            itemBuilder: (context, index) {
              // 如果是最後一個項目且還有更多資料，顯示載入指示器
              if (index == _allRecords.length) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  alignment: Alignment.center,
                  child: _isLoadingMore
                      ? const Column(
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 8),
                            Text('載入更多...'),
                          ],
                        )
                      : const SizedBox.shrink(),
                );
              }
              
              final record = _allRecords[index];
              return _buildRecordItem(record, index);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRecordItem(RecordSummary record, int index) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: InkWell(
        onTap: () => _openRecordDetail(record),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              // 序號
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.blue.shade100,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    '${index + 1}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.blue,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              
              // 記錄資訊
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 日期時間
                    Row(
                      children: [
                        const Icon(Icons.calendar_today, size: 16, color: Colors.grey),
                        const SizedBox(width: 4),
                        Text(
                          record.shortDateString,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    
                    // 檔案名稱
                    Text(
                      record.filename,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 4),
                    
                    // 檔案大小
                    Text(
                      '${(record.size / 1024).toStringAsFixed(1)} KB',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[500],
                      ),
                    ),
                  ],
                ),
              ),
              
              // 箭頭圖示
              const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}
