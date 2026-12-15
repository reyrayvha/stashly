// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'family_plan_input.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

FamilyPlanInput _$FamilyPlanInputFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const ['name', 'total_slots'],
    disallowNullValues: const ['name', 'price', 'total_slots'],
  );
  return FamilyPlanInput(
    name: json['name'] as String,
    price: FamilyPlanInput._read_price(json['price']),
    totalSlots: FamilyPlanInput._read_totalSlots(json['total_slots']),
    subscriptionId: json['subscription_id'] as String?,
    additionalProperties:
        FamilyPlanInput._extras(json, 'additionalProperties') == null
        ? const {}
        : FamilyPlanInput._readExtras(
            FamilyPlanInput._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$FamilyPlanInputToJson(FamilyPlanInput instance) =>
    <String, dynamic>{
      'name': instance.name,
      'price': ?FamilyPlanInput._write_price(instance.price),
      'total_slots': ?FamilyPlanInput._write_totalSlots(instance.totalSlots),
      'subscription_id': ?instance.subscriptionId,
    };
