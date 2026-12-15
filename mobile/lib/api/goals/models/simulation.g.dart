// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'simulation.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Simulation _$SimulationFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const ['state', 'daily', 'weekly'],
    disallowNullValues: const ['state', 'daily', 'weekly'],
  );
  return Simulation(
    state: Simulation._read_state(json['state']),
    daily: Simulation._read_daily(json['daily']),
    weekly: Simulation._read_weekly(json['weekly']),
    additionalProperties:
        Simulation._extras(json, 'additionalProperties') == null
        ? const {}
        : Simulation._readExtras(
            Simulation._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$SimulationToJson(Simulation instance) =>
    <String, dynamic>{
      'state': ?Simulation._write_state(instance.state),
      'daily': ?Simulation._write_daily(instance.daily),
      'weekly': ?Simulation._write_weekly(instance.weekly),
    };
