// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'smudge_tool_options_state_data.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
    'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models');

/// @nodoc
mixin _$SmudgeToolOptionsStateData {
  double get pressure => throw _privateConstructorUsedError;
  double get drag => throw _privateConstructorUsedError;

  @JsonKey(ignore: true)
  $SmudgeToolOptionsStateDataCopyWith<SmudgeToolOptionsStateData>
      get copyWith => throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $SmudgeToolOptionsStateDataCopyWith<$Res> {
  factory $SmudgeToolOptionsStateDataCopyWith(SmudgeToolOptionsStateData value,
          $Res Function(SmudgeToolOptionsStateData) then) =
      _$SmudgeToolOptionsStateDataCopyWithImpl<$Res,
          SmudgeToolOptionsStateData>;
  @useResult
  $Res call({double pressure, double drag});
}

/// @nodoc
class _$SmudgeToolOptionsStateDataCopyWithImpl<$Res,
        $Val extends SmudgeToolOptionsStateData>
    implements $SmudgeToolOptionsStateDataCopyWith<$Res> {
  _$SmudgeToolOptionsStateDataCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? pressure = null,
    Object? drag = null,
  }) {
    return _then(_value.copyWith(
      pressure: null == pressure
          ? _value.pressure
          : pressure // ignore: cast_nullable_to_non_nullable
              as double,
      drag: null == drag
          ? _value.drag
          : drag // ignore: cast_nullable_to_non_nullable
              as double,
    ) as $Val);
  }
}

/// @nodoc
abstract class _$$SmudgeToolOptionsStateDataImplCopyWith<$Res>
    implements $SmudgeToolOptionsStateDataCopyWith<$Res> {
  factory _$$SmudgeToolOptionsStateDataImplCopyWith(
          _$SmudgeToolOptionsStateDataImpl value,
          $Res Function(_$SmudgeToolOptionsStateDataImpl) then) =
      __$$SmudgeToolOptionsStateDataImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({double pressure, double drag});
}

/// @nodoc
class __$$SmudgeToolOptionsStateDataImplCopyWithImpl<$Res>
    extends _$SmudgeToolOptionsStateDataCopyWithImpl<$Res,
        _$SmudgeToolOptionsStateDataImpl>
    implements _$$SmudgeToolOptionsStateDataImplCopyWith<$Res> {
  __$$SmudgeToolOptionsStateDataImplCopyWithImpl(
      _$SmudgeToolOptionsStateDataImpl _value,
      $Res Function(_$SmudgeToolOptionsStateDataImpl) _then)
      : super(_value, _then);

  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? pressure = null,
    Object? drag = null,
  }) {
    return _then(_$SmudgeToolOptionsStateDataImpl(
      pressure: null == pressure
          ? _value.pressure
          : pressure // ignore: cast_nullable_to_non_nullable
              as double,
      drag: null == drag
          ? _value.drag
          : drag // ignore: cast_nullable_to_non_nullable
              as double,
    ));
  }
}

/// @nodoc

class _$SmudgeToolOptionsStateDataImpl implements _SmudgeToolOptionsStateData {
  const _$SmudgeToolOptionsStateDataImpl(
      {this.pressure = 50.0, this.drag = 50.0});

  @override
  @JsonKey()
  final double pressure;
  @override
  @JsonKey()
  final double drag;

  @override
  String toString() {
    return 'SmudgeToolOptionsStateData(pressure: $pressure, drag: $drag)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$SmudgeToolOptionsStateDataImpl &&
            (identical(other.pressure, pressure) ||
                other.pressure == pressure) &&
            (identical(other.drag, drag) || other.drag == drag));
  }

  @override
  int get hashCode => Object.hash(runtimeType, pressure, drag);

  @JsonKey(ignore: true)
  @override
  @pragma('vm:prefer-inline')
  _$$SmudgeToolOptionsStateDataImplCopyWith<_$SmudgeToolOptionsStateDataImpl>
      get copyWith => __$$SmudgeToolOptionsStateDataImplCopyWithImpl<
          _$SmudgeToolOptionsStateDataImpl>(this, _$identity);
}

abstract class _SmudgeToolOptionsStateData
    implements SmudgeToolOptionsStateData {
  const factory _SmudgeToolOptionsStateData(
      {final double pressure,
      final double drag}) = _$SmudgeToolOptionsStateDataImpl;

  @override
  double get pressure;
  @override
  double get drag;
  @override
  @JsonKey(ignore: true)
  _$$SmudgeToolOptionsStateDataImplCopyWith<_$SmudgeToolOptionsStateDataImpl>
      get copyWith => throw _privateConstructorUsedError;
}
