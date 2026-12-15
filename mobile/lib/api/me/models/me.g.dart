// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'me.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Me _$MeFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const ['id', 'display_name', 'tz', 'notify_enabled'],
    disallowNullValues: const ['id', 'display_name', 'tz', 'notify_enabled'],
  );
  return Me(
    id: json['id'] as String,
    displayName: json['display_name'] as String,
    email: json['email'] as String?,
    tz: json['tz'] as String,
    notifyEnabled: json['notify_enabled'] as bool,
    additionalProperties: Me._extras(json, 'additionalProperties') == null
        ? const {}
        : Me._readExtras(Me._extras(json, 'additionalProperties')),
  );
}

Map<String, dynamic> _$MeToJson(Me instance) => <String, dynamic>{
  'id': instance.id,
  'display_name': instance.displayName,
  'email': ?instance.email,
  'tz': instance.tz,
  'notify_enabled': instance.notifyEnabled,
};
