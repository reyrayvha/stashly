// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'dashboard_family_plans_item.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

DashboardFamilyPlansItem _$DashboardFamilyPlansItemFromJson(
  Map<String, dynamic> json,
) {
  $checkKeys(
    json,
    requiredKeys: const [
      'id',
      'name',
      'filled_slots',
      'total_slots',
      'unpaid_count',
    ],
    disallowNullValues: const [
      'id',
      'name',
      'filled_slots',
      'total_slots',
      'unpaid_count',
    ],
  );
  return DashboardFamilyPlansItem(
    id: json['id'] as String,
    name: json['name'] as String,
    filledSlots: DashboardFamilyPlansItem._read_filledSlots(
      json['filled_slots'],
    ),
    totalSlots: DashboardFamilyPlansItem._read_totalSlots(json['total_slots']),
    unpaidCount: DashboardFamilyPlansItem._read_unpaidCount(
      json['unpaid_count'],
    ),
    additionalProperties:
        DashboardFamilyPlansItem._extras(json, 'additionalProperties') == null
        ? const {}
        : DashboardFamilyPlansItem._readExtras(
            DashboardFamilyPlansItem._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$DashboardFamilyPlansItemToJson(
  DashboardFamilyPlansItem instance,
) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'filled_slots': ?DashboardFamilyPlansItem._write_filledSlots(
    instance.filledSlots,
  ),
  'total_slots': ?DashboardFamilyPlansItem._write_totalSlots(
    instance.totalSlots,
  ),
  'unpaid_count': ?DashboardFamilyPlansItem._write_unpaidCount(
    instance.unpaidCount,
  ),
};
