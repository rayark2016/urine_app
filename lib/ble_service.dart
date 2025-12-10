import 'dart:async';
import 'dart:convert';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'models/recording_data.dart';

class BLEService {
  // BLE Service 和 Characteristic UUIDs
  static final Guid serviceUuid = Guid("4fafc201-1fb5-459e-8fcc-c5c9c331914b");
  static final Guid recordCharUuid = Guid("beb5483e-36e1-4688-b7f5-ea07361b26a8");
  static final Guid stateCharUuid = Guid("beb5483e-36e1-4688-b7f5-ea07361b26a9");  // 已廢棄
  static final Guid statusCharUuid = Guid("beb5483e-36e1-4688-b7f5-ea07361b26aa");
  static final Guid recordInfoCharUuid = Guid("beb5483e-36e1-4688-b7f5-ea07361b26ab");  // 錄音資訊 JSON
  static final Guid userDataCharUuid = Guid("beb5483e-36e1-4688-b7f5-ea07361b26ac");    // 使用者資料 JSON
  static final Guid confirmCharUuid = Guid("beb5483e-36e1-4688-b7f5-ea07361b26ad");     // 確認訊息
  static final Guid recordListCharUuid = Guid("beb5483e-36e1-4688-b7f5-ea07361b26ae");  // 記錄列表
  static final Guid recordDataCharUuid = Guid("beb5483e-36e1-4688-b7f5-ea07361b26af");  // 記錄內容
  static final Guid timeSyncCharUuid = Guid("beb5483e-36e1-4688-b7f5-ea07361b26b0");    // 時間同步

  BluetoothDevice? connectedDevice;
  BluetoothCharacteristic? recordChar;
  BluetoothCharacteristic? stateChar;  // 已廢棄
  BluetoothCharacteristic? statusChar;
  BluetoothCharacteristic? recordInfoChar;
  BluetoothCharacteristic? userDataChar;
  BluetoothCharacteristic? confirmChar;
  BluetoothCharacteristic? recordListChar;
  BluetoothCharacteristic? recordDataChar;
  BluetoothCharacteristic? timeSyncChar;

  final StreamController<String> _systemStatusController = StreamController<String>.broadcast();
  final StreamController<RecordingInfo> _recordingInfoController = StreamController<RecordingInfo>.broadcast();
  final StreamController<Map<String, dynamic>> _confirmController = StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<bool> _connectionController = StreamController<bool>.broadcast();
  final StreamController<String> _recordListController = StreamController<String>.broadcast();
  final StreamController<String> _recordDataController = StreamController<String>.broadcast();

  Stream<String> get systemStatusStream => _systemStatusController.stream;
  Stream<RecordingInfo> get recordingInfoStream => _recordingInfoController.stream;
  Stream<Map<String, dynamic>> get confirmStream => _confirmController.stream;
  Stream<bool> get connectionStream => _connectionController.stream;
  Stream<String> get recordListStream => _recordListController.stream;
  Stream<String> get recordDataStream => _recordDataController.stream;

  // 用於接收分段 JSON 的暫存
  final Map<String, List<String>> _jsonChunks = {};
  String? _currentJsonKey;

  bool get isConnected => connectedDevice != null;

  // 開始掃描 BLE 裝置
  Future<List<ScanResult>> startScan({Duration timeout = const Duration(seconds: 10)}) async {
    List<ScanResult> results = [];
    
    try {
      // 停止之前的掃描
      await FlutterBluePlus.stopScan();
      
      print('[BLE] 開始掃描裝置...');
      
      // 監聽掃描結果（在開始掃描之前設置）
      StreamSubscription? scanSubscription;
      scanSubscription = FlutterBluePlus.scanResults.listen((scanResults) {
        results = scanResults;
        
        // 打印找到的裝置（只打印新增的）
        for (var result in scanResults) {
          print('[BLE] 找到裝置: ${result.device.platformName} (${result.device.remoteId})');
          if (result.advertisementData.serviceUuids.isNotEmpty) {
            print('  Service UUIDs: ${result.advertisementData.serviceUuids}');
          }
        }
      });
      
      // 開始新的掃描（不過濾 Service UUID，掃描所有裝置）
      await FlutterBluePlus.startScan(
        timeout: timeout,
        // 移除 withServices 過濾，以便掃描到所有裝置
      );

      // 等待掃描完成
      await Future.delayed(timeout);
      
      // 停止掃描
      await FlutterBluePlus.stopScan();
      await scanSubscription.cancel();
      
      print('[BLE] 掃描完成，共找到 ${results.length} 個裝置');
    } catch (e) {
      print('[BLE] 掃描錯誤: $e');
    }

    return results;
  }

  // 連接到 BLE 裝置
  Future<bool> connectToDevice(BluetoothDevice device) async {
    try {
      print('[BLE] 開始連接裝置: ${device.platformName} (${device.remoteId})');
      
      await device.connect(timeout: const Duration(seconds: 15));
      connectedDevice = device;
      print('[BLE] 裝置連接成功');

      // 發現服務
      print('[BLE] 正在發現服務...');
      List<BluetoothService> services = await device.discoverServices();
      print('[BLE] 找到 ${services.length} 個服務');
      
      // 打印所有服務
      for (var service in services) {
        print('[BLE] Service UUID: ${service.uuid}');
      }
      
      // 找到我們的服務
      BluetoothService? targetService;
      for (var service in services) {
        if (service.uuid == serviceUuid) {
          targetService = service;
          break;
        }
      }

      if (targetService == null) {
        print('[BLE] ❌ 未找到目標服務 UUID: $serviceUuid');
        await disconnect();
        return false;
      }
      
      print('[BLE] ✅ 找到目標服務');

      // 取得所有 Characteristics
      print('[BLE] 正在設置 Characteristics...');
      for (var char in targetService.characteristics) {
        print('[BLE] Characteristic UUID: ${char.uuid}');
        
        if (char.uuid == recordCharUuid) {
          recordChar = char;
          print('[BLE] ✅ 找到錄音控制 Characteristic');
        } else if (char.uuid == stateCharUuid) {
          stateChar = char;
          print('[BLE] ✅ 找到狀態控制 Characteristic (已廢棄)');
        } else if (char.uuid == statusCharUuid) {
          statusChar = char;
          print('[BLE] ✅ 找到系統狀態 Characteristic');
          // 訂閱系統狀態通知
          await char.setNotifyValue(true);
          char.lastValueStream.listen((value) {
            if (value.isNotEmpty) {
              String status = String.fromCharCodes(value);
              print('[BLE] 收到系統狀態: $status');
              _systemStatusController.add(status);
            }
          });
        } else if (char.uuid == recordInfoCharUuid) {
          recordInfoChar = char;
          print('[BLE] ✅ 找到錄音資訊 Characteristic');
          // 訂閱錄音資訊通知（JSON 格式，可能分段）
          await char.setNotifyValue(true);
          char.lastValueStream.listen((value) {
            if (value.isNotEmpty) {
              _handleRecordInfoChunk(value);
            }
          });
        } else if (char.uuid == userDataCharUuid) {
          userDataChar = char;
          print('[BLE] ✅ 找到使用者資料 Characteristic');
        } else if (char.uuid == confirmCharUuid) {
          confirmChar = char;
          print('[BLE] ✅ 找到確認訊息 Characteristic');
          // 訂閱確認訊息通知
          await char.setNotifyValue(true);
          char.lastValueStream.listen((value) {
            if (value.isNotEmpty) {
              String confirmMsg = String.fromCharCodes(value);
              print('[BLE] 收到確認訊息: $confirmMsg');
              try {
                final Map<String, dynamic> confirmData = jsonDecode(confirmMsg);
                _confirmController.add(confirmData);
              } catch (e) {
                print('[BLE] 確認訊息解析錯誤: $e');
              }
            }
          });
        } else if (char.uuid == recordListCharUuid) {
          recordListChar = char;
          print('[BLE] ✅ 找到記錄列表 Characteristic');
          // 訂閱記錄列表通知（JSON 格式，可能分段）
          await char.setNotifyValue(true);
          char.lastValueStream.listen((value) {
            if (value.isNotEmpty) {
              _handleRecordListChunk(value);
            }
          });
        } else if (char.uuid == recordDataCharUuid) {
          recordDataChar = char;
          print('[BLE] ✅ 找到記錄內容 Characteristic');
          // 訂閱記錄內容通知（JSON 格式，可能分段）
          await char.setNotifyValue(true);
          char.lastValueStream.listen((value) {
            if (value.isNotEmpty) {
              _handleRecordDataChunk(value);
            }
          });
        } else if (char.uuid == timeSyncCharUuid) {
          timeSyncChar = char;
          print('[BLE] ✅ 找到時間同步 Characteristic');
        }
      }
      
      // 檢查是否所有必要的 Characteristics 都找到了（記錄列表和內容是可選的）
      if (recordChar == null || statusChar == null || recordInfoChar == null || 
          userDataChar == null || confirmChar == null) {
        print('[BLE] ❌ 缺少必要的 Characteristics');
        print('[BLE] recordChar: ${recordChar != null}, statusChar: ${statusChar != null}');
        print('[BLE] recordInfoChar: ${recordInfoChar != null}, userDataChar: ${userDataChar != null}');
        print('[BLE] confirmChar: ${confirmChar != null}');
        await disconnect();
        return false;
      }

      // 監聽連接狀態
      device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          _handleDisconnection();
        }
      });

      _connectionController.add(true);
      print('[BLE] ✅ 連接完成，所有功能已就緒');
      
      // 等待一下再同步時間（確保 BLE 連接穩定）
      await Future.delayed(Duration(milliseconds: 500));
      print('[BLE] 🕐 準備同步時間...');
      final syncResult = await syncTime();
      if (syncResult) {
        print('[BLE] ✅ 時間同步請求已發送');
      } else {
        print('[BLE] ⚠️ 時間同步請求失敗');
      }
      
      return true;
    } catch (e) {
      print('[BLE] ❌ 連接錯誤: $e');
      await disconnect();
      return false;
    }
  }

  // 開始錄音
  Future<bool> startRecording() async {
    if (recordChar == null) return false;
    
    try {
      await recordChar!.write([0x01]);
      return true;
    } catch (e) {
      print('開始錄音錯誤: $e');
      return false;
    }
  }

  // 停止錄音
  Future<bool> stopRecording() async {
    if (recordChar == null) return false;
    
    try {
      await recordChar!.write([0x00]);
      return true;
    } catch (e) {
      print('停止錄音錯誤: $e');
      return false;
    }
  }

  // 設定排尿狀態 (0-8) - 已廢棄，保留相容性
  Future<bool> setUrinationState(int state) async {
    if (stateChar == null || state < 0 || state > 8) return false;
    
    try {
      await stateChar!.write([state]);
      return true;
    } catch (e) {
      print('設定狀態錯誤: $e');
      return false;
    }
  }

  // 處理錄音資訊 JSON 分段接收
  void _handleRecordInfoChunk(List<int> value) {
    String chunk = String.fromCharCodes(value);
    print('[BLE] 收到錄音資訊分段: ${chunk.substring(0, chunk.length > 50 ? 50 : chunk.length)}...');
    
    // 解析分段格式：index/total:data
    final colonIndex = chunk.indexOf(':');
    if (colonIndex == -1) {
      print('[BLE] ❌ 無效的分段格式');
      return;
    }
    
    final header = chunk.substring(0, colonIndex);
    final data = chunk.substring(colonIndex + 1);
    final parts = header.split('/');
    
    if (parts.length != 2) {
      print('[BLE] ❌ 無效的分段標頭');
      return;
    }
    
    final currentIndex = int.tryParse(parts[0]);
    final totalChunks = int.tryParse(parts[1]);
    
    if (currentIndex == null || totalChunks == null) {
      print('[BLE] ❌ 無法解析分段索引');
      return;
    }
    
    print('[BLE] 分段 ${currentIndex + 1}/$totalChunks');
    
    // 初始化或添加分段
    final key = 'recordInfo';
    if (currentIndex == 0) {
      _jsonChunks[key] = [];
      _currentJsonKey = key;
    }
    
    if (_jsonChunks[key] != null) {
      _jsonChunks[key]!.add(data);
      
      // 檢查是否接收完整
      if (_jsonChunks[key]!.length == totalChunks) {
        final completeJson = _jsonChunks[key]!.join('');
        print('[BLE] ✅ 完整 JSON 接收完成 (${completeJson.length} bytes)');
        
        try {
          final recordingInfo = RecordingInfo.fromJsonString(completeJson);
          _recordingInfoController.add(recordingInfo);
          print('[BLE] 錄音資訊解析成功');
        } catch (e) {
          print('[BLE] ❌ JSON 解析錯誤: $e');
        }
        
        // 清除暫存
        _jsonChunks.remove(key);
        _currentJsonKey = null;
      }
    }
  }

  // 傳送使用者資料到 ESP32
  Future<bool> sendUserData(String wavFilename, UserData userData) async {
    if (userDataChar == null) {
      print('[BLE] ❌ userDataChar 未初始化');
      return false;
    }
    
    try {
      // 建立要傳送的 JSON
      final Map<String, dynamic> payload = {
        'wav_filename': wavFilename,
        'user_data': userData.toJson(),
      };
      
      final jsonString = jsonEncode(payload);
      print('[BLE] 傳送使用者資料 (${jsonString.length} bytes)');
      print('[BLE] JSON: $jsonString');
      
      // 轉換為 bytes
      final bytes = utf8.encode(jsonString);
      
      // 寫入資料（BLE 會自動處理大於 MTU 的資料）
      await userDataChar!.write(bytes, withoutResponse: false);
      
      print('[BLE] ✅ 使用者資料傳送成功');
      return true;
    } catch (e) {
      print('[BLE] ❌ 傳送使用者資料錯誤: $e');
      return false;
    }
  }

  // 同步時間到 ESP32 RTC
  Future<bool> syncTime() async {
    if (timeSyncChar == null) {
      print('[BLE] ❌ timeSyncChar 未初始化');
      return false;
    }
    
    try {
      // 取得當前 Unix timestamp (秒)
      final timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      print('[BLE] 同步時間: $timestamp (${DateTime.now()})');
      
      // 轉換為 4 bytes (uint32_t, little-endian)
      final bytes = [
        timestamp & 0xFF,
        (timestamp >> 8) & 0xFF,
        (timestamp >> 16) & 0xFF,
        (timestamp >> 24) & 0xFF,
      ];
      
      // 寫入時間資料
      await timeSyncChar!.write(bytes, withoutResponse: false);
      
      print('[BLE] ✅ 時間同步完成');
      return true;
    } catch (e) {
      print('[BLE] ❌ 時間同步錯誤: $e');
      return false;
    }
  }

  // 斷開連接
  Future<void> disconnect() async {
    try {
      if (connectedDevice != null) {
        await connectedDevice!.disconnect();
      }
    } catch (e) {
      print('斷開連接錯誤: $e');
    } finally {
      _handleDisconnection();
    }
  }

  void _handleDisconnection() {
    connectedDevice = null;
    recordChar = null;
    stateChar = null;
    statusChar = null;
    recordInfoChar = null;
    userDataChar = null;
    confirmChar = null;
    recordListChar = null;
    recordDataChar = null;
    timeSyncChar = null;
    _jsonChunks.clear();
    _currentJsonKey = null;
    _connectionController.add(false);
  }

  // ====== 記錄管理功能 ======
  
  // 請求記錄列表（支援分頁）
  Future<bool> requestRecordList({int page = 0, int pageSize = 20}) async {
    if (recordListChar == null) {
      print('[BLE] ❌ recordListChar 未初始化');
      return false;
    }
    
    try {
      // 建立 JSON 命令
      final command = {
        'cmd': 'LIST',
        'page': page,
        'page_size': pageSize,
      };
      final jsonString = jsonEncode(command);
      
      print('[BLE] 請求記錄列表 (page: $page, pageSize: $pageSize)...');
      print('[BLE] 命令: $jsonString');
      
      // 發送 JSON 命令
      await recordListChar!.write(utf8.encode(jsonString), withoutResponse: false);
      print('[BLE] ✅ 記錄列表請求已發送');
      return true;
    } catch (e) {
      print('[BLE] ❌ 請求記錄列表錯誤: $e');
      return false;
    }
  }

  // 請求單筆記錄內容
  Future<bool> requestRecordData(String filename) async {
    if (recordDataChar == null) {
      print('[BLE] ❌ recordDataChar 未初始化');
      return false;
    }
    
    try {
      print('[BLE] 請求記錄內容: $filename');
      // 發送檔名
      final bytes = utf8.encode(filename);
      await recordDataChar!.write(bytes, withoutResponse: false);
      print('[BLE] ✅ 記錄內容請求已發送');
      return true;
    } catch (e) {
      print('[BLE] ❌ 請求記錄內容錯誤: $e');
      return false;
    }
  }

  // 處理記錄列表分段資料
  void _handleRecordListChunk(List<int> value) {
    String data = String.fromCharCodes(value);
    print('[BLE] 收到記錄列表分段: ${data.length} bytes');
    print('[BLE] 原始資料: $data');
    
    // 忽略命令 echo（檢查是否包含 "cmd" 字段）
    if (data.contains('"cmd"')) {
      print('[BLE] ⚠️  忽略命令 echo');
      return;
    }
    
    // 檢查是否有分段標記（格式：index/total:data）
    if (data.contains(':') && data.contains('/')) {
      int colonIndex = data.indexOf(':');
      String header = data.substring(0, colonIndex);
      String content = data.substring(colonIndex + 1);
      
      print('[BLE] 分段標頭: $header');
      
      List<String> parts = header.split('/');
      if (parts.length == 2) {
        int index = int.parse(parts[0]);
        int total = int.parse(parts[1]);
        
        // 初始化分段暫存
        if (!_jsonChunks.containsKey('recordList')) {
          _jsonChunks['recordList'] = List.filled(total, '');
          print('[BLE] 初始化分段暫存，預期共 $total 段');
        }
        
        // 儲存分段
        _jsonChunks['recordList']![index] = content;
        
        print('[BLE] 收到記錄列表分段 ${index + 1}/$total (${content.length} bytes)');
        
        // 檢查是否收集完所有分段
        if (_jsonChunks['recordList']!.every((chunk) => chunk.isNotEmpty)) {
          String completeJson = _jsonChunks['recordList']!.join('');
          print('[BLE] ✅ 記錄列表接收完成 (${completeJson.length} bytes)');
          print('[BLE] 完整 JSON: $completeJson');
          
          // 發送到 Stream
          _recordListController.add(completeJson);
          
          // 清除暫存
          _jsonChunks.remove('recordList');
        } else {
          int received = _jsonChunks['recordList']!.where((c) => c.isNotEmpty).length;
          print('[BLE] 已接收 $received/$total 段');
        }
      }
    } else {
      // 沒有分段標記，直接發送
      print('[BLE] ✅ 記錄列表接收完成（單段）');
      print('[BLE] 完整資料: $data');
      _recordListController.add(data);
    }
  }

  // 處理記錄內容分段資料
  void _handleRecordDataChunk(List<int> value) {
    String data = String.fromCharCodes(value);
    print('[BLE] 收到記錄內容分段: ${data.length} bytes');
    print('[BLE] 原始資料: $data');
    
    // 忽略檔名 echo（不包含 JSON 結構的純檔名）
    if (!data.contains('{') && !data.contains(':')) {
      print('[BLE] ⚠️  忽略檔名 echo');
      return;
    }
    
    // 忽略錯誤訊息（避免干擾正常資料接收）
    if (data.contains('"error"')) {
      print('[BLE] ⚠️  忽略錯誤訊息');
      return;
    }
    
    // 檢查是否有分段標記（格式：index/total:data）
    if (data.contains(':') && data.contains('/')) {
      int colonIndex = data.indexOf(':');
      String header = data.substring(0, colonIndex);
      String content = data.substring(colonIndex + 1);
      
      List<String> parts = header.split('/');
      if (parts.length == 2) {
        int index = int.parse(parts[0]);
        int total = int.parse(parts[1]);
        
        // 初始化分段暫存
        if (!_jsonChunks.containsKey('recordData')) {
          _jsonChunks['recordData'] = List.filled(total, '');
        }
        
        // 儲存分段
        _jsonChunks['recordData']![index] = content;
        
        print('[BLE] 收到記錄內容分段 ${index + 1}/$total');
        
        // 檢查是否收集完所有分段
        if (_jsonChunks['recordData']!.every((chunk) => chunk.isNotEmpty)) {
          String completeJson = _jsonChunks['recordData']!.join('');
          print('[BLE] ✅ 記錄內容接收完成 (${completeJson.length} bytes)');
          
          // 發送到 Stream
          _recordDataController.add(completeJson);
          
          // 清除暫存
          _jsonChunks.remove('recordData');
        }
      }
    } else {
      // 沒有分段標記，直接發送
      print('[BLE] ✅ 記錄內容接收完成（單段）');
      _recordDataController.add(data);
    }
  }

  // 釋放資源
  void dispose() {
    _systemStatusController.close();
    _recordingInfoController.close();
    _confirmController.close();
    _connectionController.close();
    _recordListController.close();
    _recordDataController.close();
  }
}
