// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'delete_me.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

DeleteMe _$DeleteMeFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const ['confirm'],
    disallowNullValues: const ['confirm'],
  );
  return DeleteMe(
    confirm: DeleteMe._read_confirm(json['confirm']),
    additionalProperties: DeleteMe._extras(json, 'additionalProperties') == null
        ? const {}
        : DeleteMe._readExtras(DeleteMe._extras(json, 'additionalProperties')),
  );
}

Map<String, dynamic> _$DeleteMeToJson(DeleteMe instance) => <String, dynamic>{
  'confirm': ?DeleteMe._write_confirm(instance.confirm),
};
