// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'crop_command.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CropCommand _$CropCommandFromJson(Map<String, dynamic> json) => CropCommand(
      (json['left'] as num).toInt(),
      (json['top'] as num).toInt(),
      (json['right'] as num).toInt(),
      (json['bottom'] as num).toInt(),
      (json['maxResolution'] as num).toInt(),
      version: (json['version'] as num?)?.toInt(),
      type: json['type'] as String? ?? SerializerType.CROP_COMMAND,
    );

Map<String, dynamic> _$CropCommandToJson(CropCommand instance) =>
    <String, dynamic>{
      'left': instance.left,
      'top': instance.top,
      'right': instance.right,
      'bottom': instance.bottom,
      'maxResolution': instance.maxResolution,
      'version': instance.version,
      'type': instance.type,
    };
