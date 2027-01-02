// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'smudge_command.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SmudgeCommand _$SmudgeCommandFromJson(Map<String, dynamic> json) =>
    SmudgeCommand(
      const PaintConverter().fromJson(json['paint'] as Map<String, dynamic>),
      const Uint8ListBase64Converter().fromJson(json['imageData'] as String),
      (json['points'] as List<dynamic>)
          .map((e) =>
              const OffsetConverter().fromJson(e as Map<String, dynamic>))
          .toList(),
      (json['maxPressure'] as num).toDouble(),
      (json['maxSize'] as num).toDouble(),
      (json['minSize'] as num).toDouble(),
      (json['canvasWidth'] as num).toDouble(),
      (json['canvasHeight'] as num).toDouble(),
      version: (json['version'] as num?)?.toInt(),
      type: json['type'] as String? ?? SerializerType.SMUDGE_COMMAND,
    );

Map<String, dynamic> _$SmudgeCommandToJson(SmudgeCommand instance) =>
    <String, dynamic>{
      'paint': const PaintConverter().toJson(instance.paint),
      'imageData': const Uint8ListBase64Converter().toJson(instance.imageData),
      'points': instance.points.map(const OffsetConverter().toJson).toList(),
      'maxPressure': instance.maxPressure,
      'maxSize': instance.maxSize,
      'minSize': instance.minSize,
      'canvasWidth': instance.canvasWidth,
      'canvasHeight': instance.canvasHeight,
      'version': instance.version,
      'type': instance.type,
    };
