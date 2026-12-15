// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'goal_patch.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

GoalPatch _$GoalPatchFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    disallowNullValues: const [
      'name',
      'target_amount',
      'target_date',
      'accent',
      'shape',
    ],
  );
  return GoalPatch(
    name: json['name'] as String?,
    targetAmount: GoalPatch._read_targetAmount(json['target_amount']),
    targetDate: json['target_date'] as String?,
    accent: GoalPatch._read_accent(json['accent']),
    shape: GoalPatch._read_shape(json['shape']),
    additionalProperties:
        GoalPatch._extras(json, 'additionalProperties') == null
        ? const {}
        : GoalPatch._readExtras(
            GoalPatch._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$GoalPatchToJson(GoalPatch instance) => <String, dynamic>{
  'name': ?instance.name,
  'target_amount': ?GoalPatch._write_targetAmount(instance.targetAmount),
  'target_date': ?instance.targetDate,
  'accent': ?GoalPatch._write_accent(instance.accent),
  'shape': ?GoalPatch._write_shape(instance.shape),
};
