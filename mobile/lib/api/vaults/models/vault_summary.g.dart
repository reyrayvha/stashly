// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_summary.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

VaultSummary _$VaultSummaryFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const [
      'id',
      'name',
      'total',
      'target_amount',
      'target_date',
      'percent',
      'member_count',
      'my_contribution',
      'avatars',
    ],
    disallowNullValues: const [
      'id',
      'name',
      'total',
      'target_amount',
      'target_date',
      'percent',
      'member_count',
      'my_contribution',
      'avatars',
    ],
  );
  return VaultSummary(
    id: json['id'] as String,
    name: json['name'] as String,
    total: VaultSummary._read_total(json['total']),
    targetAmount: VaultSummary._read_targetAmount(json['target_amount']),
    targetDate: json['target_date'] as String,
    percent: VaultSummary._read_percent(json['percent']),
    memberCount: VaultSummary._read_memberCount(json['member_count']),
    myContribution: VaultSummary._read_myContribution(json['my_contribution']),
    avatars: (json['avatars'] as List<dynamic>)
        .map((e) => VaultSummaryAvatarsItem.fromJson(e as Map<String, dynamic>))
        .toList(),
    additionalProperties:
        VaultSummary._extras(json, 'additionalProperties') == null
        ? const {}
        : VaultSummary._readExtras(
            VaultSummary._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$VaultSummaryToJson(VaultSummary instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'total': ?VaultSummary._write_total(instance.total),
      'target_amount': ?VaultSummary._write_targetAmount(instance.targetAmount),
      'target_date': instance.targetDate,
      'percent': ?VaultSummary._write_percent(instance.percent),
      'member_count': ?VaultSummary._write_memberCount(instance.memberCount),
      'my_contribution': ?VaultSummary._write_myContribution(
        instance.myContribution,
      ),
      'avatars': instance.avatars.map((e) => e.toJson()).toList(),
    };
