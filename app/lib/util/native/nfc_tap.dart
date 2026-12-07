import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:localsend_app/provider/device_info_provider.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
import 'package:localsend_app/util/native/file_picker.dart';
import 'package:localsend_app/widget/dialogs/add_file_dialog.dart';
import 'package:localsend_app/widget/nfc/tap_glow.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:logging/logging.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

final _logger = Logger('NfcTap');
const _channel = MethodChannel('org.localsend.localsend_app/nfc');

bool _initialized = false;
Ref? _ref;

/// Wires the native NFC bridge into Flutter.
///
/// Safe to call repeatedly: the handler is installed once, the payload is
/// refreshed every time (the local IP or the server port may have changed).
void ensureNfcTap(Ref ref) {
  _ref = ref;
  if (!_initialized) {
    _initialized = true;
    _channel.setMethodCallHandler(_handleCall);
  }
  _syncPayload(ref);
}

Future<dynamic> _handleCall(MethodCall call) async {
  switch (call.method) {
    case 'touched':
      unawaited(showTapGlow());
      break;
    case 'peerFound':
      final raw = call.arguments;
      if (raw is String) {
        await _onPeerFound(raw);
      }
      break;
  }
  return null;
}

void _syncPayload(Ref ref) {
  try {
    final device = ref.read(deviceFullInfoProvider);
    if (device.port <= 0 || device.ip == null || device.ip == '-') {
      return;
    }
    final payload = jsonEncode({
      'ip': device.ip,
      'version': device.version,
      'port': device.port,
      'https': device.https,
      'fingerprint': device.fingerprint,
      'alias': device.alias,
      'deviceModel': device.deviceModel,
      'deviceType': device.deviceType.name,
      'download': device.download,
    });
    unawaited(
      _channel.invokeMethod<void>('setPayload', {'payload': payload}).catchError((Object e) {
        _logger.fine('Could not update NFC payload', e);
      }),
    );
  } catch (e) {
    _logger.fine('Could not build NFC payload', e);
  }
}

Future<void> _onPeerFound(String raw) async {
  final ref = _ref;
  if (ref == null) {
    return;
  }

  final Device device;
  try {
    device = _deviceFromJson(jsonDecode(raw) as Map<String, dynamic>);
  } catch (e) {
    _logger.warning('Ignoring invalid NFC payload', e);
    return;
  }

  unawaited(showTapGlow(alias: device.alias));
  final context = Routerino.context;

  var files = ref.read(selectedSendingFilesProvider);
  if (files.isEmpty) {
    await AddFileDialog.open(
      context: context,
      options: FilePickerOption.getOptionsForPlatform(),
    );
    files = ref.read(selectedSendingFilesProvider);
  }
  if (files.isEmpty) {
    return;
  }

  await ref.notifier(sendProvider).startSession(
    target: device,
    files: files,
    background: false,
  );
}

Device _deviceFromJson(Map<String, dynamic> map) {
  final ip = map['ip'] as String?;
  final port = map['port'] as int?;
  final fingerprint = map['fingerprint'] as String?;
  if (ip == null || port == null || fingerprint == null || fingerprint.isEmpty || port <= 0) {
    throw const FormatException('Incomplete LocalSend device descriptor');
  }

  final https = map['https'] as bool? ?? true;
  final typeName = map['deviceType'] as String?;
  final deviceType = DeviceType.values.firstWhere(
    (e) => e.name == typeName,
    orElse: () => DeviceType.mobile,
  );

  return Device(
    signalingId: null,
    ip: ip,
    version: map['version'] as String? ?? '',
    port: port,
    https: https,
    fingerprint: fingerprint,
    alias: map['alias'] as String? ?? 'LocalSend',
    deviceModel: map['deviceModel'] as String?,
    deviceType: deviceType,
    download: map['download'] as bool? ?? false,
    channels: [HttpChannel(host: ip, port: port, https: https)],
  );
}

/// Starts NFC reader mode. Returns false when NFC is missing or disabled.
Future<bool> startNfcScan() async {
  try {
    return await _channel.invokeMethod<bool>('startScan') ?? false;
  } catch (e) {
    _logger.warning('Could not start NFC scan', e);
    return false;
  }
}

Future<void> stopNfcScan() async {
  try {
    await _channel.invokeMethod<void>('stopScan');
  } catch (e) {
    _logger.fine('Could not stop NFC scan', e);
  }
}
