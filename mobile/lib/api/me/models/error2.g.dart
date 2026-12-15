// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'error2.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Error2 _$Error2FromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const ['code', 'message'],
    disallowNullValues: const ['code', 'message', 'fields'],
  );
  return Error2(
    code: Error2._read_code(json['code']),
    message: json['message'] as String,
    fields: (json['fields'] as Map<String, dynamic>?)?.map(
      (k, e) => MapEntry(k, e as String),
    ),
    additionalProperties: Error2._extras(json, 'additionalProperties') == null
        ? const {}
        : Error2._readExtras(Error2._extras(json, 'additionalProperties')),
  );
}

Map<String, dynamic> _$Error2ToJson(Error2 instance) => <String, dynamic>{
  'code': ?Error2._write_code(instance.code),
  'message': instance.message,
  'fields': ?instance.fields,
};
