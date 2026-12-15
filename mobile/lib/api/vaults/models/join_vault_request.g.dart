// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'join_vault_request.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

JoinVaultRequest _$JoinVaultRequestFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const ['invite_code'],
    disallowNullValues: const ['invite_code'],
  );
  return JoinVaultRequest(
    inviteCode: json['invite_code'] as String,
    additionalProperties:
        JoinVaultRequest._extras(json, 'additionalProperties') == null
        ? const {}
        : JoinVaultRequest._readExtras(
            JoinVaultRequest._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$JoinVaultRequestToJson(JoinVaultRequest instance) =>
    <String, dynamic>{'invite_code': instance.inviteCode};
