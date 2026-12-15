// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'payment_input.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PaymentInput _$PaymentInputFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const ['status'],
    disallowNullValues: const ['status'],
  );
  return PaymentInput(
    status: PaymentInput._read_status(json['status']),
    additionalProperties:
        PaymentInput._extras(json, 'additionalProperties') == null
        ? const {}
        : PaymentInput._readExtras(
            PaymentInput._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$PaymentInputToJson(PaymentInput instance) =>
    <String, dynamic>{'status': ?PaymentInput._write_status(instance.status)};
