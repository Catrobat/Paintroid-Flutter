// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'resize_command.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ResizeCommand _$ResizeCommandFromJson(Map<String, dynamic> json) =>
    ResizeCommand(
      (json['newWidth'] as num).toInt(),
      (json['newHeight'] as num).toInt(),
      version: (json['version'] as num?)?.toInt(),
      type: json['type'] as String? ?? SerializerType.RESIZE_COMMAND,
    );

Map<String, dynamic> _$ResizeCommandToJson(ResizeCommand instance) =>
    <String, dynamic>{
      'newWidth': instance.newWidth,
      'newHeight': instance.newHeight,
      'version': instance.version,
      'type': instance.type,
    };
