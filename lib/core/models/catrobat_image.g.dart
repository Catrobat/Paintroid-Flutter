// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'catrobat_image.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CatrobatImage _$CatrobatImageFromJson(Map<String, dynamic> json) =>
    CatrobatImage(
      (json['commands'] as List<dynamic>)
          .map((e) => Command.fromJson(e as Map<String, dynamic>)),
      (json['width'] as num).toInt(),
      (json['height'] as num).toInt(),
      json['backgroundImage'] as String,
      version: (json['version'] as num?)?.toInt(),
      magicValue: json['magicValue'] as String? ?? 'CATROBAT',
      baseWidth: (json['baseWidth'] as num?)?.toInt(),
      baseHeight: (json['baseHeight'] as num?)?.toInt(),
    );

Map<String, dynamic> _$CatrobatImageToJson(CatrobatImage instance) {
  final val = <String, dynamic>{
    'magicValue': instance.magicValue,
    'version': instance.version,
    'width': instance.width,
    'height': instance.height,
  };

  void writeNotNull(String key, dynamic value) {
    if (value != null) {
      val[key] = value;
    }
  }

  writeNotNull('baseWidth', instance.baseWidth);
  writeNotNull('baseHeight', instance.baseHeight);
  val['commands'] = instance.commands.toList();
  val['backgroundImage'] = instance.backgroundImage;
  return val;
}
