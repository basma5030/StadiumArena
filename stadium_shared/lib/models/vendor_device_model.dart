import '../models/show_model.dart';
import '../services/show_service.dart';


class VendorDeviceModel {
  final String id;
  final String fcmToken;
  final String platform;
  final bool enabled;

  const VendorDeviceModel({
    required this.id,
    required this.fcmToken,
    required this.platform,
    required this.enabled,
  });

  bool get isAndroid => platform == 'android';

  bool get isIOS => platform == 'ios';

  Map<String, dynamic> toFirestore() {
    return {
      'fcmToken': fcmToken,
      'platform': platform,
      'enabled': enabled,
    };
  }

  factory VendorDeviceModel.fromMap(
      String id,
      Map<String, dynamic> data,
      ) {
    return VendorDeviceModel(
      id: id,
      fcmToken: data['fcmToken'] as String? ?? '',
      platform: data['platform'] as String? ?? '',
      enabled: data['enabled'] as bool? ?? false,
    );
  }
}
