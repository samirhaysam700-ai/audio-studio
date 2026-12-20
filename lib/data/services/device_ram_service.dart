import 'package:flutter/services.dart';

import '../../domain/entities/device_memory_info.dart';

class DeviceRamService {
  static const MethodChannel _channel =
      MethodChannel('com.audiostudio.app/device');

  Future<DeviceMemoryInfo> getMemoryInfo() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getMemoryInfo',
      );
      if (result == null) return DeviceMemoryInfo.fallback;
      return DeviceMemoryInfo(
        totalRamMb: (result['totalRamMb'] as num?)?.toInt() ?? 4096,
        availableRamMb: (result['availableRamMb'] as num?)?.toInt() ?? 1800,
        lowMemory: result['lowMemory'] as bool? ?? false,
        cpuCores: (result['cpuCores'] as num?)?.toInt() ?? 4,
      );
    } catch (_) {
      return DeviceMemoryInfo.fallback;
    }
  }
}
