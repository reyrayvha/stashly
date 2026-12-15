// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'me_update.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

MeUpdate _$MeUpdateFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    disallowNullValues: const ['display_name', 'tz', 'notify_enabled'],
  );
  return MeUpdate(
    displayName: json['display_name'] as String?,
    tz: json['tz'] as String?,
    notifyEnabled: json['notify_enabled'] as bool?,
    additionalProperties: MeUpdate._extras(json, 'additionalProperties') == null
        ? const {}
        : MeUpdate._readExtras(MeUpdate._extras(json, 'additionalProperties')),
  );
}

Map<String, dynamic> _$MeUpdateToJson(MeUpdate instance) => <String, dynamic>{
  'display_name': ?instance.displayName,
  'tz': ?instance.tz,
  'notify_enabled': ?instance.notifyEnabled,
};
