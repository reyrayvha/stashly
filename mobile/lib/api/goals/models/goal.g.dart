// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'goal.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Goal _$GoalFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const [
      'name',
      'target_amount',
      'target_date',
      'accent',
      'shape',
      'id',
      'saved',
      'remaining',
      'percent',
      'days_left',
      'simulation',
    ],
    disallowNullValues: const [
      'name',
      'target_amount',
      'target_date',
      'accent',
      'shape',
      'id',
      'saved',
      'remaining',
      'percent',
      'days_left',
      'simulation',
    ],
  );
  return Goal(
    name: json['name'] as String,
    targetAmount: Goal._read_targetAmount(json['target_amount']),
    targetDate: json['target_date'] as String,
    accent: Goal._read_accent(json['accent']),
    shape: Goal._read_shape(json['shape']),
    id: json['id'] as String,
    saved: Goal._read_saved(json['saved']),
    remaining: Goal._read_remaining(json['remaining']),
    percent: Goal._read_percent(json['percent']),
    daysLeft: Goal._read_daysLeft(json['days_left']),
    simulation: Simulation.fromJson(json['simulation'] as Map<String, dynamic>),
    additionalProperties: Goal._extras(json, 'additionalProperties') == null
        ? const {}
        : Goal._readExtras(Goal._extras(json, 'additionalProperties')),
  );
}

Map<String, dynamic> _$GoalToJson(Goal instance) => <String, dynamic>{
  'name': instance.name,
  'target_amount': ?Goal._write_targetAmount(instance.targetAmount),
  'target_date': instance.targetDate,
  'accent': ?Goal._write_accent(instance.accent),
  'shape': ?Goal._write_shape(instance.shape),
  'id': instance.id,
  'saved': ?Goal._write_saved(instance.saved),
  'remaining': ?Goal._write_remaining(instance.remaining),
  'percent': ?Goal._write_percent(instance.percent),
  'days_left': ?Goal._write_daysLeft(instance.daysLeft),
  'simulation': instance.simulation.toJson(),
};
