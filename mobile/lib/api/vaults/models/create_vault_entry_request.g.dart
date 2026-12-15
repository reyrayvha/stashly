// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'create_vault_entry_request.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CreateVaultEntryRequest _$CreateVaultEntryRequestFromJson(
  Map<String, dynamic> json,
) {
  $checkKeys(
    json,
    requiredKeys: const ['amount'],
    disallowNullValues: const ['amount', 'note'],
  );
  return CreateVaultEntryRequest(
    amount: CreateVaultEntryRequest._read_amount(json['amount']),
    note: json['note'] as String?,
    additionalProperties:
        CreateVaultEntryRequest._extras(json, 'additionalProperties') == null
        ? const {}
        : CreateVaultEntryRequest._readExtras(
            CreateVaultEntryRequest._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$CreateVaultEntryRequestToJson(
  CreateVaultEntryRequest instance,
) => <String, dynamic>{
  'amount': ?CreateVaultEntryRequest._write_amount(instance.amount),
  'note': ?instance.note,
};
