// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'regenerate_invite_code_response200.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

RegenerateInviteCodeResponse200 _$RegenerateInviteCodeResponse200FromJson(
  Map<String, dynamic> json,
) {
  $checkKeys(
    json,
    requiredKeys: const ['invite_code'],
    disallowNullValues: const ['invite_code'],
  );
  return RegenerateInviteCodeResponse200(
    inviteCode: json['invite_code'] as String,
    additionalProperties:
        RegenerateInviteCodeResponse200._extras(json, 'additionalProperties') ==
            null
        ? const {}
        : RegenerateInviteCodeResponse200._readExtras(
            RegenerateInviteCodeResponse200._extras(
              json,
              'additionalProperties',
            ),
          ),
  );
}

Map<String, dynamic> _$RegenerateInviteCodeResponse200ToJson(
  RegenerateInviteCodeResponse200 instance,
) => <String, dynamic>{'invite_code': instance.inviteCode};
