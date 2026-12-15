// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscription_list.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SubscriptionList _$SubscriptionListFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const ['items', 'monthly_gross', 'active_count'],
    disallowNullValues: const ['items', 'monthly_gross', 'active_count'],
  );
  return SubscriptionList(
    items: (json['items'] as List<dynamic>)
        .map((e) => Subscription.fromJson(e as Map<String, dynamic>))
        .toList(),
    monthlyGross: SubscriptionList._read_monthlyGross(json['monthly_gross']),
    activeCount: SubscriptionList._read_activeCount(json['active_count']),
    additionalProperties:
        SubscriptionList._extras(json, 'additionalProperties') == null
        ? const {}
        : SubscriptionList._readExtras(
            SubscriptionList._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$SubscriptionListToJson(
  SubscriptionList instance,
) => <String, dynamic>{
  'items': instance.items.map((e) => e.toJson()).toList(),
  'monthly_gross': ?SubscriptionList._write_monthlyGross(instance.monthlyGross),
  'active_count': ?SubscriptionList._write_activeCount(instance.activeCount),
};
