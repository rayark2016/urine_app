import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/recording_data.dart';

class UserInputFormDialog extends StatefulWidget {
  final RecordingInfo recordingInfo;
  final Function(UserData) onSubmit;
  final VoidCallback onCancel;

  const UserInputFormDialog({
    super.key,
    required this.recordingInfo,
    required this.onSubmit,
    required this.onCancel,
  });

  @override
  State<UserInputFormDialog> createState() => _UserInputFormDialogState();
}

class _UserInputFormDialogState extends State<UserInputFormDialog> {
  final _formKey = GlobalKey<FormState>();
  
  // 表單欄位
  String _posture = 'sitting';
  double _urgencyLevel = 2.0;
  final TextEditingController _intermittencyController = TextEditingController(text: '0');
  bool _hasDribbling = false;
  final TextEditingController _hesitancyController = TextEditingController(text: '0');
  bool _hasNoiseInterference = false;
  final TextEditingController _notesController = TextEditingController();

  @override
  void dispose() {
    _intermittencyController.dispose();
    _hesitancyController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _handleSubmit() {
    if (_formKey.currentState!.validate()) {
      final userData = UserData(
        posture: _posture,
        urgencyLevel: _urgencyLevel.round(),
        intermittencyCount: int.tryParse(_intermittencyController.text) ?? 0,
        hasDribbling: _hasDribbling,
        hesitancySec: int.tryParse(_hesitancyController.text) ?? 0,
        hasNoiseInterference: _hasNoiseInterference,
        notes: _notesController.text,
      );
      
      widget.onSubmit(userData);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 標題
                  Row(
                    children: [
                      const Icon(Icons.mic, size: 32, color: Colors.blue),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          '錄音完成',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: widget.onCancel,
                      ),
                    ],
                  ),
                  const Divider(height: 32),
                  
                  // 錄音資訊
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildInfoRow(Icons.audiotrack, '檔案', widget.recordingInfo.autoData.wavFilename),
                        const SizedBox(height: 8),
                        _buildInfoRow(Icons.timer, '時長', '${widget.recordingInfo.autoData.recordingDurationSec} 秒'),
                        const SizedBox(height: 8),
                        _buildInfoRow(Icons.access_time, '時間', widget.recordingInfo.autoData.urinationTime),
                      ],
                    ),
                  ),
                  
                  const SizedBox(height: 24),
                  const Text(
                    '請填寫排尿狀態',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  
                  // 排尿姿勢
                  _buildSectionTitle('排尿姿勢'),
                  DropdownButtonFormField<String>(
                    value: _posture,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'sitting', child: Text('坐姿')),
                      DropdownMenuItem(value: 'standing', child: Text('站姿')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() {
                          _posture = value;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  
                  // 急迫感
                  _buildSectionTitle('急迫感程度'),
                  Row(
                    children: [
                      const Text('輕微'),
                      Expanded(
                        child: Slider(
                          value: _urgencyLevel,
                          min: 1,
                          max: 4,
                          divisions: 3,
                          label: _urgencyLevel.round().toString(),
                          onChanged: (value) {
                            setState(() {
                              _urgencyLevel = value;
                            });
                          },
                        ),
                      ),
                      const Text('急迫'),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${_urgencyLevel.round()}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  
                  // 排尿中斷次數
                  _buildSectionTitle('排尿中斷（Intermittency）'),
                  TextFormField(
                    controller: _intermittencyController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      hintText: '輸入中斷次數',
                      suffixText: '次',
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) return '請輸入次數';
                      if (int.tryParse(value) == null) return '請輸入有效數字';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  
                  // 滴尿
                  _buildSwitchTile(
                    '滴尿（Dribbling）',
                    _hasDribbling,
                    (value) {
                      setState(() {
                        _hasDribbling = value;
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  
                  // 延遲
                  _buildSectionTitle('延遲（Hesitancy）'),
                  TextFormField(
                    controller: _hesitancyController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      hintText: '輸入延遲秒數',
                      suffixText: '秒',
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) return '請輸入秒數';
                      if (int.tryParse(value) == null) return '請輸入有效數字';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  
                  // 噪音干擾
                  _buildSwitchTile(
                    '有無噪音干擾？',
                    _hasNoiseInterference,
                    (value) {
                      setState(() {
                        _hasNoiseInterference = value;
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  
                  // 備註
                  _buildSectionTitle('備註'),
                  TextFormField(
                    controller: _notesController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      hintText: '輸入其他需要記錄的資訊...',
                      contentPadding: EdgeInsets.all(12),
                    ),
                  ),
                  const SizedBox(height: 24),
                  
                  // 按鈕
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: widget.onCancel,
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                          child: const Text('取消'),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: _handleSubmit,
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            backgroundColor: Colors.blue,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text(
                            '儲存',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Colors.blue.shade700),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            color: Colors.grey.shade700,
            fontWeight: FontWeight.w500,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildSwitchTile(String title, bool value, ValueChanged<bool> onChanged) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(8),
      ),
      child: SwitchListTile(
        title: Text(title),
        value: value,
        onChanged: onChanged,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      ),
    );
  }
}
