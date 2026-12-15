// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscription.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Subscription _$SubscriptionFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const [
      'name',
      'amount',
      'cycle',
      'next_due_date',
      'accent',
      'id',
      'days_until_due',
      'monthly_equivalent',
    ],
    disallowNullValues: const [
      'name',
      'amount',
      'cycle',
      'next_due_date',
      'accent',
      'auto_renew',
      'id',
      'days_until_due',
      'monthly_equivalent',
    ],
  );
  return Subscription(
    name: json['name'] as String,
    amount: Subscription._read_amount(json['amount']),
    cycle: Subscription._read_cycle(json['cycle']),
    nextDueDate: json['next_due_date'] as String,
    paymentLabel: json['payment_label'] as String?,
    accent: Subscription._read_accent(json['accent']),
    autoRenew: Subscription._presentValue(json, 'auto_renew') == null
        ? true
        : Subscription._read_autoRenew(
            Subscription._presentValue(json, 'auto_renew') as Object,
          ),
    id: json['id'] as String,
    daysUntilDue: Subscription._read_daysUntilDue(json['days_until_due']),
    monthlyEquivalent: Subscription._read_monthlyEquivalent(
      json['monthly_equivalent'],
    ),
    familyPlanId: json['family_plan_id'] as String?,
    additionalProperties:
        Subscription._extras(json, 'additionalProperties') == null
        ? const {}
        : Subscription._readExtras(
            Subscription._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$SubscriptionToJson(
  Subscription instance,
) => <String, dynamic>{
  'name': instance.name,
  'amount': ?Subscription._write_amount(instance.amount),
  'cycle': ?Subscription._write_cycle(instance.cycle),
  'next_due_date': instance.nextDueDate,
  'payment_label': ?instance.paymentLabel,
  'accent': ?Subscription._write_accent(instance.accent),
  'auto_renew': ?Subscription._write_autoRenew(instance.autoRenew),
  'id': instance.id,
  'days_until_due': ?Subscription._write_daysUntilDue(instance.daysUntilDue),
  'monthly_equivalent': ?Subscription._write_monthlyEquivalent(
    instance.monthlyEquivalent,
  ),
  'family_plan_id': ?instance.familyPlanId,
};
