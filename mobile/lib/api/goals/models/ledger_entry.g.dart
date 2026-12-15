// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ledger_entry.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

LedgerEntry _$LedgerEntryFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const [
      'id',
      'kind',
      'amount',
      'occurred_at',
      'reversed',
      'is_mine',
    ],
    disallowNullValues: const [
      'id',
      'kind',
      'amount',
      'occurred_at',
      'reversed',
      'is_mine',
    ],
  );
  return LedgerEntry(
    id: json['id'] as String,
    kind: LedgerEntry._read_kind(json['kind']),
    amount: LedgerEntry._read_amount(json['amount']),
    note: json['note'] as String?,
    occurredAt: LedgerEntry._read_occurredAt(json['occurred_at']),
    reversed: json['reversed'] as bool,
    reversesId: json['reverses_id'] as String?,
    authorName: json['author_name'] as String?,
    isMine: json['is_mine'] as bool,
    additionalProperties:
        LedgerEntry._extras(json, 'additionalProperties') == null
        ? const {}
        : LedgerEntry._readExtras(
            LedgerEntry._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$LedgerEntryToJson(LedgerEntry instance) =>
    <String, dynamic>{
      'id': instance.id,
      'kind': ?LedgerEntry._write_kind(instance.kind),
      'amount': ?LedgerEntry._write_amount(instance.amount),
      'note': ?instance.note,
      'occurred_at': ?LedgerEntry._write_occurredAt(instance.occurredAt),
      'reversed': instance.reversed,
      'reverses_id': ?instance.reversesId,
      'author_name': ?instance.authorName,
      'is_mine': instance.isMine,
    };
