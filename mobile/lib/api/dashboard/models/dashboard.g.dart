// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'dashboard.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Dashboard _$DashboardFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const [
      'total_savings',
      'goal_count',
      'vault_count',
      'monthly_net_burn',
      'monthly_gross',
      'daily_target',
      'due_soon',
      'goals',
      'vaults',
      'family_plans',
    ],
    disallowNullValues: const [
      'total_savings',
      'goal_count',
      'vault_count',
      'monthly_net_burn',
      'monthly_gross',
      'daily_target',
      'due_soon',
      'goals',
      'vaults',
      'family_plans',
    ],
  );
  return Dashboard(
    totalSavings: Dashboard._read_totalSavings(json['total_savings']),
    growthPercentThisMonth: Dashboard._read_growthPercentThisMonth(
      json['growth_percent_this_month'],
    ),
    goalCount: Dashboard._read_goalCount(json['goal_count']),
    vaultCount: Dashboard._read_vaultCount(json['vault_count']),
    monthlyNetBurn: Dashboard._read_monthlyNetBurn(json['monthly_net_burn']),
    monthlyGross: Dashboard._read_monthlyGross(json['monthly_gross']),
    dailyTarget: Dashboard._read_dailyTarget(json['daily_target']),
    dueSoon: (json['due_soon'] as List<dynamic>)
        .map((e) => Subscription.fromJson(e as Map<String, dynamic>))
        .toList(),
    goals: (json['goals'] as List<dynamic>)
        .map((e) => Goal.fromJson(e as Map<String, dynamic>))
        .toList(),
    vaults: (json['vaults'] as List<dynamic>)
        .map((e) => VaultSummary.fromJson(e as Map<String, dynamic>))
        .toList(),
    familyPlans: (json['family_plans'] as List<dynamic>)
        .map(
          (e) => DashboardFamilyPlansItem.fromJson(e as Map<String, dynamic>),
        )
        .toList(),
    additionalProperties:
        Dashboard._extras(json, 'additionalProperties') == null
        ? const {}
        : Dashboard._readExtras(
            Dashboard._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$DashboardToJson(Dashboard instance) => <String, dynamic>{
  'total_savings': ?Dashboard._write_totalSavings(instance.totalSavings),
  'growth_percent_this_month': ?Dashboard._write_growthPercentThisMonth(
    instance.growthPercentThisMonth,
  ),
  'goal_count': ?Dashboard._write_goalCount(instance.goalCount),
  'vault_count': ?Dashboard._write_vaultCount(instance.vaultCount),
  'monthly_net_burn': ?Dashboard._write_monthlyNetBurn(instance.monthlyNetBurn),
  'monthly_gross': ?Dashboard._write_monthlyGross(instance.monthlyGross),
  'daily_target': ?Dashboard._write_dailyTarget(instance.dailyTarget),
  'due_soon': instance.dueSoon.map((e) => e.toJson()).toList(),
  'goals': instance.goals.map((e) => e.toJson()).toList(),
  'vaults': instance.vaults.map((e) => e.toJson()).toList(),
  'family_plans': instance.familyPlans.map((e) => e.toJson()).toList(),
};
