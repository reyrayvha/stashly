// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'device_register.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

DeviceRegister _$DeviceRegisterFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const ['fcm_token', 'platform'],
    disallowNullValues: const ['fcm_token', 'platform'],
  );
  return DeviceRegister(
    fcmToken: json['fcm_token'] as String,
    platform: DeviceRegister._read_platform(json['platform']),
    additionalProperties:
        DeviceRegister._extras(json, 'additionalProperties') == null
        ? const {}
        : DeviceRegister._readExtras(
            DeviceRegister._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$DeviceRegisterToJson(DeviceRegister instance) =>
    <String, dynamic>{
      'fcm_token': instance.fcmToken,
      'platform': ?DeviceRegister._write_platform(instance.platform),
    };
