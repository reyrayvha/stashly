// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_summary_avatars_item.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

VaultSummaryAvatarsItem _$VaultSummaryAvatarsItemFromJson(
  Map<String, dynamic> json,
) {
  $checkKeys(json, disallowNullValues: const ['initial', 'accent', 'shape']);
  return VaultSummaryAvatarsItem(
    initial: json['initial'] as String?,
    accent: VaultSummaryAvatarsItem._read_accent(json['accent']),
    shape: VaultSummaryAvatarsItem._read_shape(json['shape']),
    additionalProperties:
        VaultSummaryAvatarsItem._extras(json, 'additionalProperties') == null
        ? const {}
        : VaultSummaryAvatarsItem._readExtras(
            VaultSummaryAvatarsItem._extras(json, 'additionalProperties'),
          ),
  );
}

Map<String, dynamic> _$VaultSummaryAvatarsItemToJson(
  VaultSummaryAvatarsItem instance,
) => <String, dynamic>{
  'initial': ?instance.initial,
  'accent': ?VaultSummaryAvatarsItem._write_accent(instance.accent),
  'shape': ?VaultSummaryAvatarsItem._write_shape(instance.shape),
};
