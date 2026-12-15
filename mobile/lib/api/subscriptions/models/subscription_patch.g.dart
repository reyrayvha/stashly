// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscription_patch.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SubscriptionPatch _$SubscriptionPatchFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    disallowNullValues: const [
      'name',
      'amount',
      'cycle',
      'next_due_date',
      'accent',
      'auto_renew',
    ],
  );
  return SubscriptionPatch(
    name: json['name'] as String?,
    amount: SubscriptionPatch._read_amount(json['amount']),
    cycle: SubscriptionPatch._read_cycle(json['cycle']),
    nextDueDate: json['next_due_date'] as String?,
    paymentLabel: json['payment_label'] as String?,
    accent: SubscriptionPatch._read_accent(json['accent']),
    autoRenew: json['auto_renew'] as bool?,
    additionalProperties:
        SubscriptionPatch._extras(json, 'additionalProperties') == null
        ? const {}
        : SubscriptionPatch._readExtras(
            SubscriptionPatch._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$SubscriptionPatchToJson(SubscriptionPatch instance) =>
    <String, dynamic>{
      'name': ?instance.name,
      'amount': ?SubscriptionPatch._write_amount(instance.amount),
      'cycle': ?SubscriptionPatch._write_cycle(instance.cycle),
      'next_due_date': ?instance.nextDueDate,
      'payment_label': ?instance.paymentLabel,
      'accent': ?SubscriptionPatch._write_accent(instance.accent),
      'auto_renew': ?instance.autoRenew,
    };
