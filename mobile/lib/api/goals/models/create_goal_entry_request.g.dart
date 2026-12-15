// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'create_goal_entry_request.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CreateGoalEntryRequest _$CreateGoalEntryRequestFromJson(
  Map<String, dynamic> json,
) {
  $checkKeys(
    json,
    requiredKeys: const ['kind', 'amount'],
    disallowNullValues: const ['kind', 'amount', 'note'],
  );
  return CreateGoalEntryRequest(
    kind: CreateGoalEntryRequest._read_kind(json['kind']),
    amount: CreateGoalEntryRequest._read_amount(json['amount']),
    note: json['note'] as String?,
    additionalProperties:
        CreateGoalEntryRequest._extras(json, 'additionalProperties') == null
        ? const {}
        : CreateGoalEntryRequest._readExtras(
            CreateGoalEntryRequest._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$CreateGoalEntryRequestToJson(
  CreateGoalEntryRequest instance,
) => <String, dynamic>{
  'kind': ?CreateGoalEntryRequest._write_kind(instance.kind),
  'amount': ?CreateGoalEntryRequest._write_amount(instance.amount),
  'note': ?instance.note,
};
