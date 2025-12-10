import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'ble_service.dart';
import 'models/recording_data.dart';
import 'widgets/user_input_form_dialog.dart';
import 'screens/history_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final BLEService _bleService = BLEService();
  bool _isScanning = false;
  bool _isRecording = false;
  List<ScanResult> _scanResults = [];
  String _systemStatus = '未連接';
  String _lastFilename = '';
  bool _showAllDevices = false; // 是否顯示所有裝置（不過濾距離）
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<String>? _systemStatusSubscription;
  StreamSubscription<RecordingInfo>? _recordingInfoSubscription;
  StreamSubscription<Map<String, dynamic>>? _confirmSubscription;
  StreamSubscription<bool>? _connectionSubscription;
  RecordingInfo? _currentRecordingInfo; // 儲存錄音完成後的資訊

  @override
  void initState() {
    super.initState();
    
    // 監聽系統狀態（儲存訂閱以便取消）
    _systemStatusSubscription = _bleService.systemStatusStream.listen((status) {
      if (mounted) {
        setState(() {
          _systemStatus = status;
        });
      }
    });

    // 監聽錄音完成資訊（JSON 格式）（儲存訂閱以便取消）
    _recordingInfoSubscription = _bleService.recordingInfoStream.listen((recordingInfo) {
      if (mounted) {
        setState(() {
          _currentRecordingInfo = recordingInfo;
          _lastFilename = recordingInfo.autoData.wavFilename;
          _isRecording = false;
        });
        // 顯示使用者輸入表單
        _showUserInputDialog(recordingInfo);
      }
    });

    // 監聽儲存確認訊息（儲存訂閱以便取消）
    _confirmSubscription = _bleService.confirmStream.listen((message) {
      if (!mounted) return;
      
      final status = message['status'] as String? ?? '';
      final messageType = message['message'] as String? ?? '';
      
      // 只處理使用者資料儲存的確認，忽略時間同步的確認
      if (messageType.contains('Time synchronized')) {
        // 時間同步成功，不顯示訊息（避免干擾使用者）
        print('[HomeScreen] 時間同步成功');
        return;
      }
      
      if (messageType.contains('Time sync failed')) {
        // 時間同步失敗，顯示警告但不影響使用
        print('[HomeScreen] ⚠️ 時間同步失敗');
        return;
      }
      
      // 使用者資料儲存的確認訊息才顯示 SnackBar
      if (status.contains('success') && message.containsKey('wav_filename')) {
        _showMessage('✅ 資料已儲存');
      } else if (status.contains('error') && !messageType.contains('Time')) {
        _showMessage('❌ 儲存失敗', isError: true);
      }
    });

    // 監聽連接狀態（儲存訂閱以便取消）
    _connectionSubscription = _bleService.connectionStream.listen((connected) {
      if (mounted && !connected) {
        setState(() {
          _systemStatus = '已斷線';
          _isRecording = false;
        });
      }
    });
  }

  @override
  void dispose() {
    // 取消所有 Stream 訂閱，防止記憶體洩漏和重複觸發
    _scanSubscription?.cancel();
    _systemStatusSubscription?.cancel();
    _recordingInfoSubscription?.cancel();
    _confirmSubscription?.cancel();
    _connectionSubscription?.cancel();
    _bleService.dispose();
    super.dispose();
  }

  // 過濾和排序掃描結果
  List<ScanResult> _filterAndSortResults(List<ScanResult> results) {
    List<ScanResult> filtered = results;
    
    // 如果不是「顯示全部」模式，則過濾信號強度
    if (!_showAllDevices) {
      filtered = results.where((result) {
        // 只顯示信號強度 > -70 dBm 的裝置（近距離）
        return result.rssi > -70;
      }).toList();
    }
    
    // 排序：ESP32 裝置優先，然後按信號強度排序
    filtered.sort((a, b) {
      final aName = a.device.platformName.isEmpty 
          ? a.advertisementData.advName 
          : a.device.platformName;
      final bName = b.device.platformName.isEmpty 
          ? b.advertisementData.advName 
          : b.device.platformName;
      
      // 檢查是否為 ESP32 裝置
      final aIsESP32 = aName.contains('ESP32') || 
                       aName.contains('Urination') || 
                       aName.contains('Recorder');
      final bIsESP32 = bName.contains('ESP32') || 
                       bName.contains('Urination') || 
                       bName.contains('Recorder');
      
      // ESP32 裝置排在最前面
      if (aIsESP32 && !bIsESP32) return -1;
      if (!aIsESP32 && bIsESP32) return 1;
      
      // 相同類型的裝置，按信號強度排序（信號越強越靠前）
      return b.rssi.compareTo(a.rssi);
    });
    
    return filtered;
  }

  // 開始掃描（實時顯示）
  Future<void> _startScan() async {
    print('[HomeScreen] ========== 開始實時掃描 ==========');
    print('[HomeScreen] 當前時間: ${DateTime.now()}');
    print('[HomeScreen] 過濾模式: ${_showAllDevices ? "顯示全部" : "僅顯示近距離 (>-70dBm)"}');
    
    setState(() {
      _isScanning = true;
      _scanResults.clear();
    });
    
    print('[HomeScreen] UI 狀態已更新: _isScanning = true, _scanResults 已清空');

    try {
      // 取消之前的訂閱（如果有）
      await _scanSubscription?.cancel();
      
      // 訂閱掃描結果流，實時更新 UI
      _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
        print('[HomeScreen] 收到掃描結果更新: ${results.length} 個裝置');
        
        setState(() {
          _scanResults = results;
        });
        
        // 檢查是否找到 ESP32
        final esp32Found = results.any((r) {
          final name = r.device.platformName.isEmpty 
              ? r.advertisementData.advName 
              : r.device.platformName;
          return name.contains('ESP32') || name.contains('Urination');
        });
        
        if (esp32Found) {
          print('[HomeScreen] ✅ 已找到 ESP32 裝置！');
        }
      });
      
      // 開始掃描（5 秒）
      print('[HomeScreen] 開始 BLE 掃描 (timeout: 5秒)...');
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 5),
        androidUsesFineLocation: true, // Android 使用精確定位（更準確的 RSSI）
      );
      
      print('[HomeScreen] ========== 掃描完成 ==========');
      
      setState(() {
        _isScanning = false;
      });
      
      // 應用過濾和排序
      final filtered = _filterAndSortResults(_scanResults);
      
      print('[HomeScreen] 掃描統計:');
      print('[HomeScreen]   原始裝置數: ${_scanResults.length}');
      print('[HomeScreen]   過濾後裝置數: ${filtered.length}');
      
      // 記錄 ESP32 裝置數量（用於 debug）
      final esp32Count = filtered.where((r) {
        final name = r.device.platformName.isEmpty 
            ? r.advertisementData.advName 
            : r.device.platformName;
        return name.contains('ESP32') || name.contains('Urination');
      }).length;
      
      if (esp32Count > 0) {
        print('[HomeScreen] ✅ 找到 $esp32Count 個 ESP32 裝置');
      } else if (filtered.isNotEmpty) {
        print('[HomeScreen] 找到 ${filtered.length} 個附近裝置（無 ESP32）');
      } else {
        print('[HomeScreen] ⚠️ 未找到任何裝置');
      }
      
    } catch (e) {
      print('[HomeScreen] ========== 掃描錯誤 ==========');
      print('[HomeScreen] 錯誤: $e');
      setState(() {
        _isScanning = false;
      });
      _showMessage('掃描失敗: $e', isError: true);
    }
  }

  // 連接裝置
  Future<void> _connectToDevice(BluetoothDevice device) async {
    print('[HomeScreen] ========== 開始連接流程 ==========');
    print('[HomeScreen] 裝置名稱: ${device.platformName}');
    print('[HomeScreen] 裝置 ID: ${device.remoteId}');
    print('[HomeScreen] 當前時間: ${DateTime.now()}');
    
    // 防止重複點擊
    if (_bleService.isConnected) {
      print('[HomeScreen] 已經連接，忽略重複連接請求');
      _showMessage('已經連接到裝置');
      return;
    }
    
    // 顯示連接對話框
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text('正在連接到 ${device.platformName}...'),
            const SizedBox(height: 8),
            Text(
              '${device.remoteId}',
              style: const TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
    
    print('[HomeScreen] 調用 BLEService.connectToDevice...');
    final success = await _bleService.connectToDevice(device);
    print('[HomeScreen] 連接結果: $success');
    
    // 關閉連接對話框
    if (mounted) {
      Navigator.of(context).pop();
      print('[HomeScreen] 已關閉連接對話框');
    }
    
    if (success) {
      setState(() {
        _systemStatus = '已連接';
        _scanResults.clear();
      });
      _showMessage('✅ 連接成功！');
      print('[HomeScreen] ========== 連接成功 ==========');
    } else {
      _showMessage('❌ 連接失敗，請重試', isError: true);
      print('[HomeScreen] ========== 連接失敗 ==========');
    }
  }

  // 斷開連接
  Future<void> _disconnect() async {
    await _bleService.disconnect();
    _showMessage('已斷開連接');
  }

  // 開始/停止錄音
  Future<void> _toggleRecording() async {
    if (_isRecording) {
      // 停止錄音
      final success = await _bleService.stopRecording();
      if (success) {
        setState(() {
          _isRecording = false;
        });
        _showMessage('已停止錄音，請稍候...');
      } else {
        _showMessage('停止錄音失敗', isError: true);
      }
    } else {
      // 開始錄音
      final success = await _bleService.startRecording();
      if (success) {
        setState(() {
          _isRecording = true;
        });
        _showMessage('已開始錄音');
      } else {
        _showMessage('開始錄音失敗', isError: true);
      }
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showUserInputDialog(RecordingInfo recordingInfo) {
    showDialog(
      context: context,
      barrierDismissible: false, // 防止點擊外部關閉
      builder: (context) => UserInputFormDialog(
        recordingInfo: recordingInfo,
        onSubmit: (userData) async {
          // 關閉對話框
          Navigator.of(context).pop();
          
          // 顯示載入中
          _showMessage('正在儲存資料...');
          
          // 傳送使用者資料給 ESP32
          try {
            await _bleService.sendUserData(
              recordingInfo.autoData.wavFilename,
              userData,
            );
            // confirmStream 會自動顯示成功或失敗訊息
          } catch (e) {
            _showMessage('❌ 傳送資料失敗: $e', isError: true);
          }
        },
        onCancel: () {
          Navigator.of(context).pop();
          _showMessage('已取消填寫，資料狀態為待填寫', isError: true);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('排尿記錄系統'),
        actions: [
          if (_bleService.isConnected) ...[
            IconButton(
              icon: const Icon(Icons.history),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => HistoryScreen(bleService: _bleService),
                  ),
                );
              },
              tooltip: '歷史記錄',
            ),
            IconButton(
              icon: const Icon(Icons.bluetooth_disabled),
              onPressed: _disconnect,
              tooltip: '斷開連接',
            ),
          ],
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 連接狀態卡片
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _bleService.isConnected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                          color: _bleService.isConnected ? Colors.blue : Colors.grey,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '狀態: $_systemStatus',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    if (_lastFilename.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text('最後檔案: $_lastFilename', style: const TextStyle(fontSize: 12)),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // 掃描/連接區域
            if (!_bleService.isConnected) ...[
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _isScanning ? null : _startScan,
                      icon: _isScanning
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.bluetooth_searching),
                      label: Text(_isScanning ? '掃描中...' : '掃描裝置'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // 顯示全部/僅附近 切換按鈕
                  IconButton(
                    onPressed: () {
                      setState(() {
                        _showAllDevices = !_showAllDevices;
                      });
                      print('[HomeScreen] 切換顯示模式: ${_showAllDevices ? "顯示全部" : "僅附近"}');
                      if (_scanResults.isNotEmpty) {
                        final filtered = _filterAndSortResults(_scanResults);
                        _showMessage(
                          _showAllDevices 
                              ? '顯示全部 ${_scanResults.length} 個裝置' 
                              : '顯示 ${filtered.length} 個附近裝置',
                        );
                      }
                    },
                    icon: Icon(
                      _showAllDevices ? Icons.filter_alt_off : Icons.filter_alt,
                      size: 28,
                    ),
                    tooltip: _showAllDevices ? '僅顯示附近' : '顯示全部',
                    style: IconButton.styleFrom(
                      backgroundColor: _showAllDevices ? Colors.orange : Colors.blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.all(16),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _scanResults.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _isScanning ? Icons.bluetooth_searching : Icons.bluetooth,
                              size: 64,
                              color: _isScanning ? Colors.blue : Colors.grey,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _isScanning ? '正在搜尋裝置...' : '請點擊上方按鈕掃描裝置',
                              style: TextStyle(
                                fontSize: 16,
                                color: _isScanning ? Colors.blue : Colors.grey,
                                fontWeight: _isScanning ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              '提示：確保 ESP32 已開啟並顯示藍燈閃爍',
                              style: TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                            if (_isScanning) ...[
                              const SizedBox(height: 16),
                              const CircularProgressIndicator(),
                            ],
                          ],
                        ),
                      )
                    : Column(
                        children: [
                          // 頂部信息欄
                          Container(
                            padding: const EdgeInsets.all(12.0),
                            color: Colors.blue.shade50,
                            child: Row(
                              children: [
                                Icon(
                                  _showAllDevices ? Icons.list : Icons.near_me,
                                  color: Colors.blue,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _showAllDevices
                                        ? '顯示全部 ${_scanResults.length} 個裝置'
                                        : '顯示 ${_filterAndSortResults(_scanResults).length} 個附近裝置 (${_scanResults.length} 個總數)',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blue,
                                    ),
                                  ),
                                ),
                                if (_isScanning)
                                  const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          // 裝置列表
                          Expanded(
                            child: Builder(
                              builder: (context) {
                                // 應用過濾和排序
                                final filteredResults = _filterAndSortResults(_scanResults);
                                
                                if (filteredResults.isEmpty) {
                                  // 如果正在掃描中，顯示載入狀態
                                  if (_isScanning) {
                                    return const Center(
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          CircularProgressIndicator(),
                                          SizedBox(height: 16),
                                          Text(
                                            '掃描中...',
                                            style: TextStyle(fontSize: 16, color: Colors.grey),
                                          ),
                                        ],
                                      ),
                                    );
                                  }
                                  
                                  // 掃描完成後才顯示「未找到裝置」
                                  return Center(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.search_off, size: 64, color: Colors.grey),
                                        const SizedBox(height: 16),
                                        Text(
                                          _showAllDevices
                                              ? '未找到任何裝置'
                                              : '未找到附近的裝置',
                                          style: const TextStyle(fontSize: 16, color: Colors.grey),
                                        ),
                                        if (!_showAllDevices) ...[
                                          const SizedBox(height: 8),
                                          TextButton.icon(
                                            onPressed: () {
                                              setState(() {
                                                _showAllDevices = true;
                                              });
                                            },
                                            icon: const Icon(Icons.filter_alt_off),
                                            label: const Text('顯示全部裝置'),
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                }
                                
                                return ListView.builder(
                                  itemCount: filteredResults.length,
                                  itemBuilder: (context, index) {
                                    final result = filteredResults[index];
                                final deviceName = result.device.platformName.isEmpty 
                                    ? result.advertisementData.advName.isNotEmpty
                                        ? result.advertisementData.advName
                                        : '未知裝置'
                                    : result.device.platformName;
                                
                                // 檢查是否為目標裝置
                                final isTargetDevice = deviceName.contains('ESP32') || 
                                                       deviceName.contains('Urination') ||
                                                       deviceName.contains('Recorder');
                                
                                print('[HomeScreen] 渲染裝置 #$index: $deviceName (目標裝置: $isTargetDevice)');
                                
                                return Card(
                                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  elevation: isTargetDevice ? 8 : 2,
                                  color: isTargetDevice ? Colors.blue.shade50 : null,
                                  child: InkWell(
                                    onTap: () {
                                      print('[HomeScreen] ===== 裝置被點擊 =====');
                                      print('[HomeScreen] 點擊的裝置: $deviceName');
                                      print('[HomeScreen] 裝置 MAC: ${result.device.remoteId}');
                                      _connectToDevice(result.device);
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.all(12.0),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.bluetooth,
                                            color: isTargetDevice ? Colors.blue : Colors.grey,
                                            size: isTargetDevice ? 40 : 32,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  deviceName,
                                                  style: TextStyle(
                                                    fontWeight: isTargetDevice ? FontWeight.bold : FontWeight.normal,
                                                    fontSize: isTargetDevice ? 18 : 15,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  result.device.remoteId.toString(),
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: Colors.grey,
                                                  ),
                                                ),
                                                if (result.advertisementData.serviceUuids.isNotEmpty)
                                                  Text(
                                                    '服務數量: ${result.advertisementData.serviceUuids.length}',
                                                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              Text(
                                                '${result.rssi} dBm',
                                                style: TextStyle(
                                                  color: result.rssi > -70 ? Colors.green : Colors.orange,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              if (isTargetDevice) ...[
                                                const SizedBox(height: 4),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.blue,
                                                    borderRadius: BorderRadius.circular(12),
                                                  ),
                                                  child: const Text(
                                                    '推薦',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color: Colors.white,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                              const SizedBox(height: 4),
                                              const Icon(
                                                Icons.arrow_forward_ios,
                                                size: 16,
                                                color: Colors.grey,
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                                  },
                                );
                              },
                            ),
                          ),
                        ],
                      ),
              ),
            ],

            // 錄音控制區域
            if (_bleService.isConnected) ...[
              // 錄音按鈕
              ElevatedButton.icon(
                onPressed: _toggleRecording,
                icon: Icon(_isRecording ? Icons.stop : Icons.fiber_manual_record),
                label: Text(_isRecording ? '停止錄音' : '開始錄音'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _isRecording ? Colors.red : Colors.green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              
              const SizedBox(height: 20),

              // 錄音狀態提示
              if (_isRecording)
                Card(
                  color: Colors.red.shade50,
                  child: const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        Icon(Icons.mic, color: Colors.red),
                        SizedBox(width: 10),
                        Text(
                          '錄音中... (最長 60 秒)',
                          style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),

              const Spacer(),

              // 說明文字
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('使用說明:', style: TextStyle(fontWeight: FontWeight.bold)),
                      SizedBox(height: 5),
                      Text('1. 點擊「開始錄音」按鈕', style: TextStyle(fontSize: 12)),
                      Text('2. 錄音完成後點擊「停止錄音」', style: TextStyle(fontSize: 12)),
                      Text('3. 填寫錄音相關資料（姿勢、急迫感等）', style: TextStyle(fontSize: 12)),
                      Text('4. 系統會將資料儲存為 JSON 檔案', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
