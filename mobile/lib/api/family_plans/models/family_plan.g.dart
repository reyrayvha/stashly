// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'family_plan.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

FamilyPlan _$FamilyPlanFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const [
      'id',
      'name',
      'price',
      'total_slots',
      'filled_slots',
      'share_per_slot',
      'host_net_cost',
      'period',
      'unpaid_count',
      'members',
    ],
    disallowNullValues: const [
      'id',
      'name',
      'price',
      'total_slots',
      'filled_slots',
      'share_per_slot',
      'host_net_cost',
      'period',
      'unpaid_count',
      'members',
    ],
  );
  return FamilyPlan(
    id: json['id'] as String,
    name: json['name'] as String,
    price: FamilyPlan._read_price(json['price']),
    totalSlots: FamilyPlan._read_totalSlots(json['total_slots']),
    filledSlots: FamilyPlan._read_filledSlots(json['filled_slots']),
    sharePerSlot: FamilyPlan._read_sharePerSlot(json['share_per_slot']),
    hostNetCost: FamilyPlan._read_hostNetCost(json['host_net_cost']),
    period: json['period'] as String,
    unpaidCount: FamilyPlan._read_unpaidCount(json['unpaid_count']),
    subscriptionId: json['subscription_id'] as String?,
    members: (json['members'] as List<dynamic>)
        .map((e) => FamilyPlanMember.fromJson(e as Map<String, dynamic>))
        .toList(),
    additionalProperties:
        FamilyPlan._extras(json, 'additionalProperties') == null
        ? const {}
        : FamilyPlan._readExtras(
            FamilyPlan._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$FamilyPlanToJson(FamilyPlan instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'price': ?FamilyPlan._write_price(instance.price),
      'total_slots': ?FamilyPlan._write_totalSlots(instance.totalSlots),
      'filled_slots': ?FamilyPlan._write_filledSlots(instance.filledSlots),
      'share_per_slot': ?FamilyPlan._write_sharePerSlot(instance.sharePerSlot),
      'host_net_cost': ?FamilyPlan._write_hostNetCost(instance.hostNetCost),
      'period': instance.period,
      'unpaid_count': ?FamilyPlan._write_unpaidCount(instance.unpaidCount),
      'subscription_id': ?instance.subscriptionId,
      'members': instance.members.map((e) => e.toJson()).toList(),
    };
