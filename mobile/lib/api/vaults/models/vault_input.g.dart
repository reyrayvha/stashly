// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_input.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

VaultInput _$VaultInputFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const ['name', 'target_amount', 'target_date'],
    disallowNullValues: const ['name', 'target_amount', 'target_date'],
  );
  return VaultInput(
    name: json['name'] as String,
    targetAmount: VaultInput._read_targetAmount(json['target_amount']),
    targetDate: json['target_date'] as String,
    additionalProperties:
        VaultInput._extras(json, 'additionalProperties') == null
        ? const {}
        : VaultInput._readExtras(
            VaultInput._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$VaultInputToJson(VaultInput instance) =>
    <String, dynamic>{
      'name': instance.name,
      'target_amount': ?VaultInput._write_targetAmount(instance.targetAmount),
      'target_date': instance.targetDate,
    };
