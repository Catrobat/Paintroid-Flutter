// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'flip_command.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

FlipCommand _$FlipCommandFromJson(Map<String, dynamic> json) => FlipCommand(
      $enumDecode(_$FlipDirectionEnumMap, json['flipDirection']),
      version: (json['version'] as num?)?.toInt(),
      type: json['type'] as String? ?? SerializerType.FLIP_COMMAND,
    );

Map<String, dynamic> _$FlipCommandToJson(FlipCommand instance) =>
    <String, dynamic>{
      'flipDirection': _$FlipDirectionEnumMap[instance.flipDirection]!,
      'version': instance.version,
      'type': instance.type,
    };

const _$FlipDirectionEnumMap = {
  FlipDirection.flipHorizontal: 'flipHorizontal',
  FlipDirection.flipVertical: 'flipVertical',
};
