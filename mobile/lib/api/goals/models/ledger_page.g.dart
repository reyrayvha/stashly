// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ledger_page.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

LedgerPage _$LedgerPageFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const ['items'],
    disallowNullValues: const ['items'],
  );
  return LedgerPage(
    items: (json['items'] as List<dynamic>)
        .map((e) => LedgerEntry.fromJson(e as Map<String, dynamic>))
        .toList(),
    nextCursor: json['next_cursor'] as String?,
    additionalProperties:
        LedgerPage._extras(json, 'additionalProperties') == null
        ? const {}
        : LedgerPage._readExtras(
            LedgerPage._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$LedgerPageToJson(LedgerPage instance) =>
    <String, dynamic>{
      'items': instance.items.map((e) => e.toJson()).toList(),
      'next_cursor': ?instance.nextCursor,
    };
