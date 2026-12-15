// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_detail.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

VaultDetail _$VaultDetailFromJson(Map<String, dynamic> json) {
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
      'my_role',
      'members',
      'others_contribution',
      'archived',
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
      'my_role',
      'invite_code',
      'members',
      'others_contribution',
      'archived',
    ],
  );
  return VaultDetail(
    id: json['id'] as String,
    name: json['name'] as String,
    total: VaultDetail._read_total(json['total']),
    targetAmount: VaultDetail._read_targetAmount(json['target_amount']),
    targetDate: json['target_date'] as String,
    percent: VaultDetail._read_percent(json['percent']),
    memberCount: VaultDetail._read_memberCount(json['member_count']),
    myContribution: VaultDetail._read_myContribution(json['my_contribution']),
    avatars: (json['avatars'] as List<dynamic>)
        .map((e) => VaultSummaryAvatarsItem.fromJson(e as Map<String, dynamic>))
        .toList(),
    myRole: VaultDetail._read_myRole(json['my_role']),
    inviteCode: json['invite_code'] as String?,
    members: (json['members'] as List<dynamic>)
        .map((e) => VaultMember.fromJson(e as Map<String, dynamic>))
        .toList(),
    othersContribution: VaultDetail._read_othersContribution(
      json['others_contribution'],
    ),
    archived: json['archived'] as bool,
    additionalProperties:
        VaultDetail._extras(json, 'additionalProperties') == null
        ? const {}
        : VaultDetail._readExtras(
            VaultDetail._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$VaultDetailToJson(VaultDetail instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'total': ?VaultDetail._write_total(instance.total),
      'target_amount': ?VaultDetail._write_targetAmount(instance.targetAmount),
      'target_date': instance.targetDate,
      'percent': ?VaultDetail._write_percent(instance.percent),
      'member_count': ?VaultDetail._write_memberCount(instance.memberCount),
      'my_contribution': ?VaultDetail._write_myContribution(
        instance.myContribution,
      ),
      'avatars': instance.avatars.map((e) => e.toJson()).toList(),
      'my_role': ?VaultDetail._write_myRole(instance.myRole),
      'invite_code': ?instance.inviteCode,
      'members': instance.members.map((e) => e.toJson()).toList(),
      'others_contribution': ?VaultDetail._write_othersContribution(
        instance.othersContribution,
      ),
      'archived': instance.archived,
    };
