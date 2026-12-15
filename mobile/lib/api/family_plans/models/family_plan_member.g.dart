// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'family_plan_member.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

FamilyPlanMember _$FamilyPlanMemberFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const ['id', 'slot_no', 'display_name', 'is_host', 'status'],
    disallowNullValues: const [
      'id',
      'slot_no',
      'display_name',
      'is_host',
      'status',
    ],
  );
  return FamilyPlanMember(
    id: json['id'] as String,
    slotNo: FamilyPlanMember._read_slotNo(json['slot_no']),
    displayName: json['display_name'] as String,
    isHost: json['is_host'] as bool,
    status: FamilyPlanMember._read_status(json['status']),
    additionalProperties:
        FamilyPlanMember._extras(json, 'additionalProperties') == null
        ? const {}
        : FamilyPlanMember._readExtras(
            FamilyPlanMember._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$FamilyPlanMemberToJson(FamilyPlanMember instance) =>
    <String, dynamic>{
      'id': instance.id,
      'slot_no': ?FamilyPlanMember._write_slotNo(instance.slotNo),
      'display_name': instance.displayName,
      'is_host': instance.isHost,
      'status': ?FamilyPlanMember._write_status(instance.status),
    };
