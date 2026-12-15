// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'member_name.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

MemberName _$MemberNameFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const ['display_name'],
    disallowNullValues: const ['display_name'],
  );
  return MemberName(
    displayName: json['display_name'] as String,
    additionalProperties:
        MemberName._extras(json, 'additionalProperties') == null
        ? const {}
        : MemberName._readExtras(
            MemberName._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$MemberNameToJson(MemberName instance) =>
    <String, dynamic>{'display_name': instance.displayName};
