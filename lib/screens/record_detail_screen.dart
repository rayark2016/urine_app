import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../ble_service.dart';
import '../models/record_list.dart';
import '../models/recording_data.dart';

class RecordDetailScreen extends StatefulWidget {
  final BLEService bleService;
  final RecordSummary recordSummary;

  const RecordDetailScreen({
    super.key,
    required this.bleService,
    required this.recordSummary,
  });

  @override
  State<RecordDetailScreen> createState() => _RecordDetailScreenState();
}

class _RecordDetailScreenState extends State<RecordDetailScreen> {
  RecordingInfo? _recordingInfo;
  bool _isLoading = false;
  String? _errorMessage;
  StreamSubscription<String>? _recordDataSubscription;

  @override
  void initState() {
    super.initState();
    
    // 監聽記錄內容
    _recordDataSubscription = widget.bleService.recordDataStream.listen((jsonString) {
      print('[RecordDetail] 收到記錄內容 (${jsonString.length} bytes)');
      print('[RecordDetail] JSON: $jsonString');
      
      try {
        // 忽略錯誤訊息
        if (jsonString.contains('"error"')) {
          print('[RecordDetail] ⚠️  收到錯誤訊息，忽略');
          return;
        }
        
        // 如果已經有資料了，忽略重複的通知
        if (_recordingInfo != null) {
          print('[RecordDetail] ⚠️  已有資料，忽略重複通知');
          return;
        }
        
        final Map<String, dynamic> json = jsonDecode(jsonString);
        print('[RecordDetail] ✅ JSON 解析成功');
        
        final recordingInfo = RecordingInfo.fromJson(json);
        print('[RecordDetail] ✅ RecordingInfo 建立成功');
        
        setState(() {
          _recordingInfo = recordingInfo;
          _isLoading = false;
          _errorMessage = null;
        });
      } catch (e, stackTrace) {
        print('[RecordDetail] ❌ 解析錯誤: $e');
        print('[RecordDetail] Stack trace: $stackTrace');
        setState(() {
          _errorMessage = '解析記錄失敗: $e';
          _isLoading = false;
        });
      }
    });
    
    // 自動載入記錄內容
    _loadRecordData();
  }

  @override
  void dispose() {
    _recordDataSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadRecordData() async {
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

    final success = await widget.bleService.requestRecordData(widget.recordSummary.filename);
    if (!success) {
      setState(() {
        _errorMessage = '請求記錄內容失敗';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('記錄詳情'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _isLoading ? null : _loadRecordData,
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
              onPressed: _loadRecordData,
              icon: const Icon(Icons.refresh),
              label: const Text('重試'),
            ),
          ],
        ),
      );
    }

    // 顯示載入中
    if (_isLoading || _recordingInfo == null) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text(
              '正在載入記錄內容...',
              style: TextStyle(fontSize: 16),
            ),
          ],
        ),
      );
    }

    // 顯示記錄詳情
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 狀態卡片
            _buildStatusCard(),
            const SizedBox(height: 16),
            
            // 自動記錄資料
            _buildAutoDataCard(),
            const SizedBox(height: 16),
            
            // 使用者填寫資料
            _buildUserDataCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard() {
    final status = _recordingInfo!.status;
    final isCompleted = status == 'completed';
    
    return Card(
      color: isCompleted ? Colors.green.shade50 : Colors.orange.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              isCompleted ? Icons.check_circle : Icons.pending,
              color: isCompleted ? Colors.green : Colors.orange,
              size: 32,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isCompleted ? '已完成' : '待填寫',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isCompleted ? Colors.green : Colors.orange,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isCompleted ? '此記錄已包含完整資料' : '尚未填寫使用者資料',
                    style: TextStyle(
                      fontSize: 14,
                      color: isCompleted ? Colors.green[700] : Colors.orange[700],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAutoDataCard() {
    final autoData = _recordingInfo!.autoData;
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.info_outline, color: Colors.blue),
                const SizedBox(width: 8),
                const Text(
                  '自動記錄資料',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            
            _buildInfoRow(Icons.access_time, '排尿時間', autoData.urinationTime),
            const SizedBox(height: 12),
            _buildInfoRow(Icons.device_hub, '裝置 ID', autoData.deviceId),
            const SizedBox(height: 12),
            _buildInfoRow(Icons.timer, '記錄時長', '${autoData.recordingDurationSec} 秒'),
            const SizedBox(height: 12),
            _buildInfoRow(Icons.audiotrack, '音檔名稱', autoData.wavFilename),
          ],
        ),
      ),
    );
  }

  Widget _buildUserDataCard() {
    final userData = _recordingInfo!.userData;
    
    if (userData == null) {
      return Card(
        color: Colors.grey.shade50,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Icon(Icons.edit_note, size: 48, color: Colors.grey[400]),
              const SizedBox(height: 8),
              Text(
                '尚未填寫使用者資料',
                style: TextStyle(fontSize: 16, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      );
    }
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.person, color: Colors.green),
                const SizedBox(width: 8),
                const Text(
                  '使用者填寫資料',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            
            _buildInfoRow(
              Icons.accessibility_new,
              '排尿姿勢',
              userData.posture == 'sitting' ? '坐姿' : '站姿',
            ),
            const SizedBox(height: 12),
            _buildInfoRow(
              Icons.speed,
              '急迫感程度',
              '${userData.urgencyLevel} / 4',
            ),
            const SizedBox(height: 12),
            _buildInfoRow(
              Icons.change_circle,
              '排尿中斷次數',
              '${userData.intermittencyCount} 次',
            ),
            const SizedBox(height: 12),
            _buildInfoRow(
              Icons.water_drop,
              '滴尿',
              userData.hasDribbling ? '是' : '否',
            ),
            const SizedBox(height: 12),
            _buildInfoRow(
              Icons.hourglass_empty,
              '延遲時間',
              '${userData.hesitancySec} 秒',
            ),
            const SizedBox(height: 12),
            _buildInfoRow(
              Icons.volume_up,
              '噪音干擾',
              userData.hasNoiseInterference ? '是' : '否',
            ),
            
            if (userData.notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.note, size: 20, color: Colors.grey),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '備註',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          userData.notes,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Colors.grey),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(fontSize: 14),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
