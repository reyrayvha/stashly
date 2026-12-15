// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_member.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

VaultMember _$VaultMemberFromJson(Map<String, dynamic> json) {
  $checkKeys(
    json,
    requiredKeys: const [
      'user_id',
      'display_name',
      'role',
      'accent',
      'shape',
      'contribution',
    ],
    disallowNullValues: const [
      'user_id',
      'display_name',
      'role',
      'accent',
      'shape',
      'contribution',
    ],
  );
  return VaultMember(
    userId: json['user_id'] as String,
    displayName: json['display_name'] as String,
    role: VaultMember._read_role(json['role']),
    accent: VaultMember._read_accent(json['accent']),
    shape: VaultMember._read_shape(json['shape']),
    contribution: VaultMember._read_contribution(json['contribution']),
    additionalProperties:
        VaultMember._extras(json, 'additionalProperties') == null
        ? const {}
        : VaultMember._readExtras(
            VaultMember._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$VaultMemberToJson(VaultMember instance) =>
    <String, dynamic>{
      'user_id': instance.userId,
      'display_name': instance.displayName,
      'role': ?VaultMember._write_role(instance.role),
      'accent': ?VaultMember._write_accent(instance.accent),
      'shape': ?VaultMember._write_shape(instance.shape),
      'contribution': ?VaultMember._write_contribution(instance.contribution),
    };
