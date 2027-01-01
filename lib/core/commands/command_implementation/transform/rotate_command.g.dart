// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'rotate_command.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

RotateCommand _$RotateCommandFromJson(Map<String, dynamic> json) =>
    RotateCommand(
      $enumDecode(_$RotateDirectionEnumMap, json['rotateDirection']),
      version: (json['version'] as num?)?.toInt(),
      type: json['type'] as String? ?? SerializerType.ROTATE_COMMAND,
    );

Map<String, dynamic> _$RotateCommandToJson(RotateCommand instance) =>
    <String, dynamic>{
      'rotateDirection': _$RotateDirectionEnumMap[instance.rotateDirection]!,
      'version': instance.version,
      'type': instance.type,
    };

const _$RotateDirectionEnumMap = {
  RotateDirection.rotateLeft: 'rotateLeft',
  RotateDirection.rotateRight: 'rotateRight',
};
