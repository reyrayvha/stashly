// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'family_plan_patch.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

FamilyPlanPatch _$FamilyPlanPatchFromJson(Map<String, dynamic> json) {
  $checkKeys(json, disallowNullValues: const ['name', 'price', 'total_slots']);
  return FamilyPlanPatch(
    name: json['name'] as String?,
    price: FamilyPlanPatch._read_price(json['price']),
    totalSlots: FamilyPlanPatch._read_totalSlots(json['total_slots']),
    subscriptionId: json['subscription_id'] as String?,
    additionalProperties:
        FamilyPlanPatch._extras(json, 'additionalProperties') == null
        ? const {}
        : FamilyPlanPatch._readExtras(
            FamilyPlanPatch._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$FamilyPlanPatchToJson(FamilyPlanPatch instance) =>
    <String, dynamic>{
      'name': ?instance.name,
      'price': ?FamilyPlanPatch._write_price(instance.price),
      'total_slots': ?FamilyPlanPatch._write_totalSlots(instance.totalSlots),
      'subscription_id': ?instance.subscriptionId,
    };
