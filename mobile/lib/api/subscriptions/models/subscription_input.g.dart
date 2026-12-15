// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscription_input.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SubscriptionInput _$SubscriptionInputFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const ['name', 'amount', 'cycle', 'next_due_date', 'accent'],
    disallowNullValues: const [
      'name',
      'amount',
      'cycle',
      'next_due_date',
      'accent',
      'auto_renew',
    ],
  );
  return SubscriptionInput(
    name: json['name'] as String,
    amount: SubscriptionInput._read_amount(json['amount']),
    cycle: SubscriptionInput._read_cycle(json['cycle']),
    nextDueDate: json['next_due_date'] as String,
    paymentLabel: json['payment_label'] as String?,
    accent: SubscriptionInput._read_accent(json['accent']),
    autoRenew: SubscriptionInput._presentValue(json, 'auto_renew') == null
        ? true
        : SubscriptionInput._read_autoRenew(
            SubscriptionInput._presentValue(json, 'auto_renew') as Object,
          ),
    additionalProperties:
        SubscriptionInput._extras(json, 'additionalProperties') == null
        ? const {}
        : SubscriptionInput._readExtras(
            SubscriptionInput._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$SubscriptionInputToJson(SubscriptionInput instance) =>
    <String, dynamic>{
      'name': instance.name,
      'amount': ?SubscriptionInput._write_amount(instance.amount),
      'cycle': ?SubscriptionInput._write_cycle(instance.cycle),
      'next_due_date': instance.nextDueDate,
      'payment_label': ?instance.paymentLabel,
      'accent': ?SubscriptionInput._write_accent(instance.accent),
      'auto_renew': ?SubscriptionInput._write_autoRenew(instance.autoRenew),
    };
