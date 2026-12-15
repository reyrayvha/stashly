// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'goal_input.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

GoalInput _$GoalInputFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const [
      'name',
      'target_amount',
      'target_date',
      'accent',
      'shape',
    ],
    disallowNullValues: const [
      'name',
      'target_amount',
      'target_date',
      'accent',
      'shape',
    ],
  );
  return GoalInput(
    name: json['name'] as String,
    targetAmount: GoalInput._read_targetAmount(json['target_amount']),
    targetDate: json['target_date'] as String,
    accent: GoalInput._read_accent(json['accent']),
    shape: GoalInput._read_shape(json['shape']),
    additionalProperties:
        GoalInput._extras(json, 'additionalProperties') == null
        ? const {}
        : GoalInput._readExtras(
            GoalInput._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$GoalInputToJson(GoalInput instance) => <String, dynamic>{
  'name': instance.name,
  'target_amount': ?GoalInput._write_targetAmount(instance.targetAmount),
  'target_date': instance.targetDate,
  'accent': ?GoalInput._write_accent(instance.accent),
  'shape': ?GoalInput._write_shape(instance.shape),
};
