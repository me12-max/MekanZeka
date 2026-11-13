// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'types.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$AgentStartResponse {

 String get executionId; String get agentId; String get status;
/// Create a copy of AgentStartResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AgentStartResponseCopyWith<AgentStartResponse> get copyWith => _$AgentStartResponseCopyWithImpl<AgentStartResponse>(this as AgentStartResponse, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as AgentStartResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AgentStartResponse&&(identical(other.executionId, _this.executionId) || other.executionId == _this.executionId)&&(identical(other.agentId, _this.agentId) || other.agentId == _this.agentId)&&(identical(other.status, _this.status) || other.status == _this.status));
}


@override
int get hashCode {
  final _this = this as AgentStartResponse;
  return Object.hash(runtimeType,_this.executionId,_this.agentId,_this.status);
}

@override
String toString() {
  final _this = this as AgentStartResponse;
  return 'AgentStartResponse(executionId: ${_this.executionId}, agentId: ${_this.agentId}, status: ${_this.status})';
}


}

/// @nodoc
abstract mixin class $AgentStartResponseCopyWith<$Res>  {
  factory $AgentStartResponseCopyWith(AgentStartResponse value, $Res Function(AgentStartResponse) _then) = _$AgentStartResponseCopyWithImpl;
@useResult
$Res call({
 String executionId, String agentId, String status
});




}
/// @nodoc
class _$AgentStartResponseCopyWithImpl<$Res>
    implements $AgentStartResponseCopyWith<$Res> {
  _$AgentStartResponseCopyWithImpl(this._self, this._then);

  final AgentStartResponse _self;
  final $Res Function(AgentStartResponse) _then;

/// Create a copy of AgentStartResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? executionId = null,Object? agentId = null,Object? status = null,}) {
  return _then(AgentStartResponse(
executionId: null == executionId ? _self.executionId : executionId // ignore: cast_nullable_to_non_nullable
as String,agentId: null == agentId ? _self.agentId : agentId // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [AgentStartResponse].
extension AgentStartResponsePatterns on AgentStartResponse {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AgentStartResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AgentStartResponse() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AgentStartResponse value)  $default,){
final _that = this;
switch (_that) {
case _AgentStartResponse():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AgentStartResponse value)?  $default,){
final _that = this;
switch (_that) {
case _AgentStartResponse() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String executionId,  String agentId,  String status)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AgentStartResponse() when $default != null:
return $default(_that.executionId,_that.agentId,_that.status);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String executionId,  String agentId,  String status)  $default,) {final _that = this;
switch (_that) {
case _AgentStartResponse():
return $default(_that.executionId,_that.agentId,_that.status);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String executionId,  String agentId,  String status)?  $default,) {final _that = this;
switch (_that) {
case _AgentStartResponse() when $default != null:
return $default(_that.executionId,_that.agentId,_that.status);case _:
  return null;

}
}

}

/// @nodoc


class _AgentStartResponse implements AgentStartResponse {
  const _AgentStartResponse({required this.executionId, required this.agentId, required this.status});
  

@override final  String executionId;
@override final  String agentId;
@override final  String status;

/// Create a copy of AgentStartResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AgentStartResponseCopyWith<_AgentStartResponse> get copyWith => __$AgentStartResponseCopyWithImpl<_AgentStartResponse>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AgentStartResponse&&(identical(other.executionId, executionId) || other.executionId == executionId)&&(identical(other.agentId, agentId) || other.agentId == agentId)&&(identical(other.status, status) || other.status == status));
}


@override
int get hashCode {
    return Object.hash(runtimeType,executionId,agentId,status);
}

@override
String toString() {
    return 'AgentStartResponse(executionId: $executionId, agentId: $agentId, status: $status)';
}


}

/// @nodoc
abstract mixin class _$AgentStartResponseCopyWith<$Res> implements $AgentStartResponseCopyWith<$Res> {
  factory _$AgentStartResponseCopyWith(_AgentStartResponse value, $Res Function(_AgentStartResponse) _then) = __$AgentStartResponseCopyWithImpl;
@override @useResult
$Res call({
 String executionId, String agentId, String status
});




}
/// @nodoc
class __$AgentStartResponseCopyWithImpl<$Res>
    implements _$AgentStartResponseCopyWith<$Res> {
  __$AgentStartResponseCopyWithImpl(this._self, this._then);

  final _AgentStartResponse _self;
  final $Res Function(_AgentStartResponse) _then;

/// Create a copy of AgentStartResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? executionId = null,Object? agentId = null,Object? status = null,}) {
  return _then(_AgentStartResponse(
executionId: null == executionId ? _self.executionId : executionId // ignore: cast_nullable_to_non_nullable
as String,agentId: null == agentId ? _self.agentId : agentId // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$AgentStatusResponse {

 String get executionId; String get agentId; String get objective; String get status; String? get error; PlatformInt64 get startedAt; PlatformInt64? get finishedAt; String? get pendingApprovalId;
/// Create a copy of AgentStatusResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AgentStatusResponseCopyWith<AgentStatusResponse> get copyWith => _$AgentStatusResponseCopyWithImpl<AgentStatusResponse>(this as AgentStatusResponse, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as AgentStatusResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AgentStatusResponse&&(identical(other.executionId, _this.executionId) || other.executionId == _this.executionId)&&(identical(other.agentId, _this.agentId) || other.agentId == _this.agentId)&&(identical(other.objective, _this.objective) || other.objective == _this.objective)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.error, _this.error) || other.error == _this.error)&&(identical(other.startedAt, _this.startedAt) || other.startedAt == _this.startedAt)&&(identical(other.finishedAt, _this.finishedAt) || other.finishedAt == _this.finishedAt)&&(identical(other.pendingApprovalId, _this.pendingApprovalId) || other.pendingApprovalId == _this.pendingApprovalId));
}


@override
int get hashCode {
  final _this = this as AgentStatusResponse;
  return Object.hash(runtimeType,_this.executionId,_this.agentId,_this.objective,_this.status,_this.error,_this.startedAt,_this.finishedAt,_this.pendingApprovalId);
}

@override
String toString() {
  final _this = this as AgentStatusResponse;
  return 'AgentStatusResponse(executionId: ${_this.executionId}, agentId: ${_this.agentId}, objective: ${_this.objective}, status: ${_this.status}, error: ${_this.error}, startedAt: ${_this.startedAt}, finishedAt: ${_this.finishedAt}, pendingApprovalId: ${_this.pendingApprovalId})';
}


}

/// @nodoc
abstract mixin class $AgentStatusResponseCopyWith<$Res>  {
  factory $AgentStatusResponseCopyWith(AgentStatusResponse value, $Res Function(AgentStatusResponse) _then) = _$AgentStatusResponseCopyWithImpl;
@useResult
$Res call({
 String executionId, String agentId, String objective, String status, String? error, PlatformInt64 startedAt, PlatformInt64? finishedAt, String? pendingApprovalId
});




}
/// @nodoc
class _$AgentStatusResponseCopyWithImpl<$Res>
    implements $AgentStatusResponseCopyWith<$Res> {
  _$AgentStatusResponseCopyWithImpl(this._self, this._then);

  final AgentStatusResponse _self;
  final $Res Function(AgentStatusResponse) _then;

/// Create a copy of AgentStatusResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? executionId = null,Object? agentId = null,Object? objective = null,Object? status = null,Object? error = freezed,Object? startedAt = null,Object? finishedAt = freezed,Object? pendingApprovalId = freezed,}) {
  return _then(AgentStatusResponse(
executionId: null == executionId ? _self.executionId : executionId // ignore: cast_nullable_to_non_nullable
as String,agentId: null == agentId ? _self.agentId : agentId // ignore: cast_nullable_to_non_nullable
as String,objective: null == objective ? _self.objective : objective // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,startedAt: null == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as PlatformInt64,finishedAt: freezed == finishedAt ? _self.finishedAt : finishedAt // ignore: cast_nullable_to_non_nullable
as PlatformInt64?,pendingApprovalId: freezed == pendingApprovalId ? _self.pendingApprovalId : pendingApprovalId // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [AgentStatusResponse].
extension AgentStatusResponsePatterns on AgentStatusResponse {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AgentStatusResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AgentStatusResponse() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AgentStatusResponse value)  $default,){
final _that = this;
switch (_that) {
case _AgentStatusResponse():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AgentStatusResponse value)?  $default,){
final _that = this;
switch (_that) {
case _AgentStatusResponse() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String executionId,  String agentId,  String objective,  String status,  String? error,  PlatformInt64 startedAt,  PlatformInt64? finishedAt,  String? pendingApprovalId)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AgentStatusResponse() when $default != null:
return $default(_that.executionId,_that.agentId,_that.objective,_that.status,_that.error,_that.startedAt,_that.finishedAt,_that.pendingApprovalId);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String executionId,  String agentId,  String objective,  String status,  String? error,  PlatformInt64 startedAt,  PlatformInt64? finishedAt,  String? pendingApprovalId)  $default,) {final _that = this;
switch (_that) {
case _AgentStatusResponse():
return $default(_that.executionId,_that.agentId,_that.objective,_that.status,_that.error,_that.startedAt,_that.finishedAt,_that.pendingApprovalId);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String executionId,  String agentId,  String objective,  String status,  String? error,  PlatformInt64 startedAt,  PlatformInt64? finishedAt,  String? pendingApprovalId)?  $default,) {final _that = this;
switch (_that) {
case _AgentStatusResponse() when $default != null:
return $default(_that.executionId,_that.agentId,_that.objective,_that.status,_that.error,_that.startedAt,_that.finishedAt,_that.pendingApprovalId);case _:
  return null;

}
}

}

/// @nodoc


class _AgentStatusResponse implements AgentStatusResponse {
  const _AgentStatusResponse({required this.executionId, required this.agentId, required this.objective, required this.status, this.error, required this.startedAt, this.finishedAt, this.pendingApprovalId});
  

@override final  String executionId;
@override final  String agentId;
@override final  String objective;
@override final  String status;
@override final  String? error;
@override final  PlatformInt64 startedAt;
@override final  PlatformInt64? finishedAt;
@override final  String? pendingApprovalId;

/// Create a copy of AgentStatusResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AgentStatusResponseCopyWith<_AgentStatusResponse> get copyWith => __$AgentStatusResponseCopyWithImpl<_AgentStatusResponse>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AgentStatusResponse&&(identical(other.executionId, executionId) || other.executionId == executionId)&&(identical(other.agentId, agentId) || other.agentId == agentId)&&(identical(other.objective, objective) || other.objective == objective)&&(identical(other.status, status) || other.status == status)&&(identical(other.error, error) || other.error == error)&&(identical(other.startedAt, startedAt) || other.startedAt == startedAt)&&(identical(other.finishedAt, finishedAt) || other.finishedAt == finishedAt)&&(identical(other.pendingApprovalId, pendingApprovalId) || other.pendingApprovalId == pendingApprovalId));
}


@override
int get hashCode {
    return Object.hash(runtimeType,executionId,agentId,objective,status,error,startedAt,finishedAt,pendingApprovalId);
}

@override
String toString() {
    return 'AgentStatusResponse(executionId: $executionId, agentId: $agentId, objective: $objective, status: $status, error: $error, startedAt: $startedAt, finishedAt: $finishedAt, pendingApprovalId: $pendingApprovalId)';
}


}

/// @nodoc
abstract mixin class _$AgentStatusResponseCopyWith<$Res> implements $AgentStatusResponseCopyWith<$Res> {
  factory _$AgentStatusResponseCopyWith(_AgentStatusResponse value, $Res Function(_AgentStatusResponse) _then) = __$AgentStatusResponseCopyWithImpl;
@override @useResult
$Res call({
 String executionId, String agentId, String objective, String status, String? error, PlatformInt64 startedAt, PlatformInt64? finishedAt, String? pendingApprovalId
});




}
/// @nodoc
class __$AgentStatusResponseCopyWithImpl<$Res>
    implements _$AgentStatusResponseCopyWith<$Res> {
  __$AgentStatusResponseCopyWithImpl(this._self, this._then);

  final _AgentStatusResponse _self;
  final $Res Function(_AgentStatusResponse) _then;

/// Create a copy of AgentStatusResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? executionId = null,Object? agentId = null,Object? objective = null,Object? status = null,Object? error = freezed,Object? startedAt = null,Object? finishedAt = freezed,Object? pendingApprovalId = freezed,}) {
  return _then(_AgentStatusResponse(
executionId: null == executionId ? _self.executionId : executionId // ignore: cast_nullable_to_non_nullable
as String,agentId: null == agentId ? _self.agentId : agentId // ignore: cast_nullable_to_non_nullable
as String,objective: null == objective ? _self.objective : objective // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,startedAt: null == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as PlatformInt64,finishedAt: freezed == finishedAt ? _self.finishedAt : finishedAt // ignore: cast_nullable_to_non_nullable
as PlatformInt64?,pendingApprovalId: freezed == pendingApprovalId ? _self.pendingApprovalId : pendingApprovalId // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc
mixin _$ClusterNodeResponse {

 String get nodeId; String get address; bool get healthy; List<String> get capabilities; double get cpuPercent; BigInt get memoryMb; BigInt get activeExecutions;
/// Create a copy of ClusterNodeResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ClusterNodeResponseCopyWith<ClusterNodeResponse> get copyWith => _$ClusterNodeResponseCopyWithImpl<ClusterNodeResponse>(this as ClusterNodeResponse, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ClusterNodeResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ClusterNodeResponse&&(identical(other.nodeId, _this.nodeId) || other.nodeId == _this.nodeId)&&(identical(other.address, _this.address) || other.address == _this.address)&&(identical(other.healthy, _this.healthy) || other.healthy == _this.healthy)&&const DeepCollectionEquality().equals(other.capabilities, _this.capabilities)&&(identical(other.cpuPercent, _this.cpuPercent) || other.cpuPercent == _this.cpuPercent)&&(identical(other.memoryMb, _this.memoryMb) || other.memoryMb == _this.memoryMb)&&(identical(other.activeExecutions, _this.activeExecutions) || other.activeExecutions == _this.activeExecutions));
}


@override
int get hashCode {
  final _this = this as ClusterNodeResponse;
  return Object.hash(runtimeType,_this.nodeId,_this.address,_this.healthy,const DeepCollectionEquality().hash(_this.capabilities),_this.cpuPercent,_this.memoryMb,_this.activeExecutions);
}

@override
String toString() {
  final _this = this as ClusterNodeResponse;
  return 'ClusterNodeResponse(nodeId: ${_this.nodeId}, address: ${_this.address}, healthy: ${_this.healthy}, capabilities: ${_this.capabilities}, cpuPercent: ${_this.cpuPercent}, memoryMb: ${_this.memoryMb}, activeExecutions: ${_this.activeExecutions})';
}


}

/// @nodoc
abstract mixin class $ClusterNodeResponseCopyWith<$Res>  {
  factory $ClusterNodeResponseCopyWith(ClusterNodeResponse value, $Res Function(ClusterNodeResponse) _then) = _$ClusterNodeResponseCopyWithImpl;
@useResult
$Res call({
 String nodeId, String address, bool healthy, List<String> capabilities, double cpuPercent, BigInt memoryMb, BigInt activeExecutions
});




}
/// @nodoc
class _$ClusterNodeResponseCopyWithImpl<$Res>
    implements $ClusterNodeResponseCopyWith<$Res> {
  _$ClusterNodeResponseCopyWithImpl(this._self, this._then);

  final ClusterNodeResponse _self;
  final $Res Function(ClusterNodeResponse) _then;

/// Create a copy of ClusterNodeResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? nodeId = null,Object? address = null,Object? healthy = null,Object? capabilities = null,Object? cpuPercent = null,Object? memoryMb = null,Object? activeExecutions = null,}) {
  return _then(ClusterNodeResponse(
nodeId: null == nodeId ? _self.nodeId : nodeId // ignore: cast_nullable_to_non_nullable
as String,address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as String,healthy: null == healthy ? _self.healthy : healthy // ignore: cast_nullable_to_non_nullable
as bool,capabilities: null == capabilities ? _self.capabilities : capabilities // ignore: cast_nullable_to_non_nullable
as List<String>,cpuPercent: null == cpuPercent ? _self.cpuPercent : cpuPercent // ignore: cast_nullable_to_non_nullable
as double,memoryMb: null == memoryMb ? _self.memoryMb : memoryMb // ignore: cast_nullable_to_non_nullable
as BigInt,activeExecutions: null == activeExecutions ? _self.activeExecutions : activeExecutions // ignore: cast_nullable_to_non_nullable
as BigInt,
  ));
}

}


/// Adds pattern-matching-related methods to [ClusterNodeResponse].
extension ClusterNodeResponsePatterns on ClusterNodeResponse {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ClusterNodeResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ClusterNodeResponse() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ClusterNodeResponse value)  $default,){
final _that = this;
switch (_that) {
case _ClusterNodeResponse():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ClusterNodeResponse value)?  $default,){
final _that = this;
switch (_that) {
case _ClusterNodeResponse() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String nodeId,  String address,  bool healthy,  List<String> capabilities,  double cpuPercent,  BigInt memoryMb,  BigInt activeExecutions)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ClusterNodeResponse() when $default != null:
return $default(_that.nodeId,_that.address,_that.healthy,_that.capabilities,_that.cpuPercent,_that.memoryMb,_that.activeExecutions);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String nodeId,  String address,  bool healthy,  List<String> capabilities,  double cpuPercent,  BigInt memoryMb,  BigInt activeExecutions)  $default,) {final _that = this;
switch (_that) {
case _ClusterNodeResponse():
return $default(_that.nodeId,_that.address,_that.healthy,_that.capabilities,_that.cpuPercent,_that.memoryMb,_that.activeExecutions);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String nodeId,  String address,  bool healthy,  List<String> capabilities,  double cpuPercent,  BigInt memoryMb,  BigInt activeExecutions)?  $default,) {final _that = this;
switch (_that) {
case _ClusterNodeResponse() when $default != null:
return $default(_that.nodeId,_that.address,_that.healthy,_that.capabilities,_that.cpuPercent,_that.memoryMb,_that.activeExecutions);case _:
  return null;

}
}

}

/// @nodoc


class _ClusterNodeResponse implements ClusterNodeResponse {
  const _ClusterNodeResponse({required this.nodeId, required this.address, required this.healthy, required  List<String> capabilities, required this.cpuPercent, required this.memoryMb, required this.activeExecutions}): _capabilities = capabilities;
  

@override final  String nodeId;
@override final  String address;
@override final  bool healthy;
 final  List<String> _capabilities;
@override List<String> get capabilities {
  if (_capabilities is EqualUnmodifiableListView) return _capabilities;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_capabilities);
}

@override final  double cpuPercent;
@override final  BigInt memoryMb;
@override final  BigInt activeExecutions;

/// Create a copy of ClusterNodeResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ClusterNodeResponseCopyWith<_ClusterNodeResponse> get copyWith => __$ClusterNodeResponseCopyWithImpl<_ClusterNodeResponse>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ClusterNodeResponse&&(identical(other.nodeId, nodeId) || other.nodeId == nodeId)&&(identical(other.address, address) || other.address == address)&&(identical(other.healthy, healthy) || other.healthy == healthy)&&const DeepCollectionEquality().equals(other.capabilities, _capabilities)&&(identical(other.cpuPercent, cpuPercent) || other.cpuPercent == cpuPercent)&&(identical(other.memoryMb, memoryMb) || other.memoryMb == memoryMb)&&(identical(other.activeExecutions, activeExecutions) || other.activeExecutions == activeExecutions));
}


@override
int get hashCode {
    return Object.hash(runtimeType,nodeId,address,healthy,const DeepCollectionEquality().hash(_capabilities),cpuPercent,memoryMb,activeExecutions);
}

@override
String toString() {
    return 'ClusterNodeResponse(nodeId: $nodeId, address: $address, healthy: $healthy, capabilities: $capabilities, cpuPercent: $cpuPercent, memoryMb: $memoryMb, activeExecutions: $activeExecutions)';
}


}

/// @nodoc
abstract mixin class _$ClusterNodeResponseCopyWith<$Res> implements $ClusterNodeResponseCopyWith<$Res> {
  factory _$ClusterNodeResponseCopyWith(_ClusterNodeResponse value, $Res Function(_ClusterNodeResponse) _then) = __$ClusterNodeResponseCopyWithImpl;
@override @useResult
$Res call({
 String nodeId, String address, bool healthy, List<String> capabilities, double cpuPercent, BigInt memoryMb, BigInt activeExecutions
});




}
/// @nodoc
class __$ClusterNodeResponseCopyWithImpl<$Res>
    implements _$ClusterNodeResponseCopyWith<$Res> {
  __$ClusterNodeResponseCopyWithImpl(this._self, this._then);

  final _ClusterNodeResponse _self;
  final $Res Function(_ClusterNodeResponse) _then;

/// Create a copy of ClusterNodeResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? nodeId = null,Object? address = null,Object? healthy = null,Object? capabilities = null,Object? cpuPercent = null,Object? memoryMb = null,Object? activeExecutions = null,}) {
  return _then(_ClusterNodeResponse(
nodeId: null == nodeId ? _self.nodeId : nodeId // ignore: cast_nullable_to_non_nullable
as String,address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as String,healthy: null == healthy ? _self.healthy : healthy // ignore: cast_nullable_to_non_nullable
as bool,capabilities: null == capabilities ? _self._capabilities : capabilities // ignore: cast_nullable_to_non_nullable
as List<String>,cpuPercent: null == cpuPercent ? _self.cpuPercent : cpuPercent // ignore: cast_nullable_to_non_nullable
as double,memoryMb: null == memoryMb ? _self.memoryMb : memoryMb // ignore: cast_nullable_to_non_nullable
as BigInt,activeExecutions: null == activeExecutions ? _self.activeExecutions : activeExecutions // ignore: cast_nullable_to_non_nullable
as BigInt,
  ));
}


}

/// @nodoc
mixin _$ClusterStatusResponse {

 String get health; BigInt get total; BigInt get healthy; bool get hasQuorum; String? get leader; List<ClusterNodeResponse> get nodes;
/// Create a copy of ClusterStatusResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ClusterStatusResponseCopyWith<ClusterStatusResponse> get copyWith => _$ClusterStatusResponseCopyWithImpl<ClusterStatusResponse>(this as ClusterStatusResponse, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ClusterStatusResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ClusterStatusResponse&&(identical(other.health, _this.health) || other.health == _this.health)&&(identical(other.total, _this.total) || other.total == _this.total)&&(identical(other.healthy, _this.healthy) || other.healthy == _this.healthy)&&(identical(other.hasQuorum, _this.hasQuorum) || other.hasQuorum == _this.hasQuorum)&&(identical(other.leader, _this.leader) || other.leader == _this.leader)&&const DeepCollectionEquality().equals(other.nodes, _this.nodes));
}


@override
int get hashCode {
  final _this = this as ClusterStatusResponse;
  return Object.hash(runtimeType,_this.health,_this.total,_this.healthy,_this.hasQuorum,_this.leader,const DeepCollectionEquality().hash(_this.nodes));
}

@override
String toString() {
  final _this = this as ClusterStatusResponse;
  return 'ClusterStatusResponse(health: ${_this.health}, total: ${_this.total}, healthy: ${_this.healthy}, hasQuorum: ${_this.hasQuorum}, leader: ${_this.leader}, nodes: ${_this.nodes})';
}


}

/// @nodoc
abstract mixin class $ClusterStatusResponseCopyWith<$Res>  {
  factory $ClusterStatusResponseCopyWith(ClusterStatusResponse value, $Res Function(ClusterStatusResponse) _then) = _$ClusterStatusResponseCopyWithImpl;
@useResult
$Res call({
 String health, BigInt total, BigInt healthy, bool hasQuorum, String? leader, List<ClusterNodeResponse> nodes
});




}
/// @nodoc
class _$ClusterStatusResponseCopyWithImpl<$Res>
    implements $ClusterStatusResponseCopyWith<$Res> {
  _$ClusterStatusResponseCopyWithImpl(this._self, this._then);

  final ClusterStatusResponse _self;
  final $Res Function(ClusterStatusResponse) _then;

/// Create a copy of ClusterStatusResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? health = null,Object? total = null,Object? healthy = null,Object? hasQuorum = null,Object? leader = freezed,Object? nodes = null,}) {
  return _then(ClusterStatusResponse(
health: null == health ? _self.health : health // ignore: cast_nullable_to_non_nullable
as String,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as BigInt,healthy: null == healthy ? _self.healthy : healthy // ignore: cast_nullable_to_non_nullable
as BigInt,hasQuorum: null == hasQuorum ? _self.hasQuorum : hasQuorum // ignore: cast_nullable_to_non_nullable
as bool,leader: freezed == leader ? _self.leader : leader // ignore: cast_nullable_to_non_nullable
as String?,nodes: null == nodes ? _self.nodes : nodes // ignore: cast_nullable_to_non_nullable
as List<ClusterNodeResponse>,
  ));
}

}


/// Adds pattern-matching-related methods to [ClusterStatusResponse].
extension ClusterStatusResponsePatterns on ClusterStatusResponse {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ClusterStatusResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ClusterStatusResponse() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ClusterStatusResponse value)  $default,){
final _that = this;
switch (_that) {
case _ClusterStatusResponse():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ClusterStatusResponse value)?  $default,){
final _that = this;
switch (_that) {
case _ClusterStatusResponse() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String health,  BigInt total,  BigInt healthy,  bool hasQuorum,  String? leader,  List<ClusterNodeResponse> nodes)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ClusterStatusResponse() when $default != null:
return $default(_that.health,_that.total,_that.healthy,_that.hasQuorum,_that.leader,_that.nodes);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String health,  BigInt total,  BigInt healthy,  bool hasQuorum,  String? leader,  List<ClusterNodeResponse> nodes)  $default,) {final _that = this;
switch (_that) {
case _ClusterStatusResponse():
return $default(_that.health,_that.total,_that.healthy,_that.hasQuorum,_that.leader,_that.nodes);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String health,  BigInt total,  BigInt healthy,  bool hasQuorum,  String? leader,  List<ClusterNodeResponse> nodes)?  $default,) {final _that = this;
switch (_that) {
case _ClusterStatusResponse() when $default != null:
return $default(_that.health,_that.total,_that.healthy,_that.hasQuorum,_that.leader,_that.nodes);case _:
  return null;

}
}

}

/// @nodoc


class _ClusterStatusResponse implements ClusterStatusResponse {
  const _ClusterStatusResponse({required this.health, required this.total, required this.healthy, required this.hasQuorum, this.leader, required  List<ClusterNodeResponse> nodes}): _nodes = nodes;
  

@override final  String health;
@override final  BigInt total;
@override final  BigInt healthy;
@override final  bool hasQuorum;
@override final  String? leader;
 final  List<ClusterNodeResponse> _nodes;
@override List<ClusterNodeResponse> get nodes {
  if (_nodes is EqualUnmodifiableListView) return _nodes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_nodes);
}


/// Create a copy of ClusterStatusResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ClusterStatusResponseCopyWith<_ClusterStatusResponse> get copyWith => __$ClusterStatusResponseCopyWithImpl<_ClusterStatusResponse>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ClusterStatusResponse&&(identical(other.health, health) || other.health == health)&&(identical(other.total, total) || other.total == total)&&(identical(other.healthy, healthy) || other.healthy == healthy)&&(identical(other.hasQuorum, hasQuorum) || other.hasQuorum == hasQuorum)&&(identical(other.leader, leader) || other.leader == leader)&&const DeepCollectionEquality().equals(other.nodes, _nodes));
}


@override
int get hashCode {
    return Object.hash(runtimeType,health,total,healthy,hasQuorum,leader,const DeepCollectionEquality().hash(_nodes));
}

@override
String toString() {
    return 'ClusterStatusResponse(health: $health, total: $total, healthy: $healthy, hasQuorum: $hasQuorum, leader: $leader, nodes: $nodes)';
}


}

/// @nodoc
abstract mixin class _$ClusterStatusResponseCopyWith<$Res> implements $ClusterStatusResponseCopyWith<$Res> {
  factory _$ClusterStatusResponseCopyWith(_ClusterStatusResponse value, $Res Function(_ClusterStatusResponse) _then) = __$ClusterStatusResponseCopyWithImpl;
@override @useResult
$Res call({
 String health, BigInt total, BigInt healthy, bool hasQuorum, String? leader, List<ClusterNodeResponse> nodes
});




}
/// @nodoc
class __$ClusterStatusResponseCopyWithImpl<$Res>
    implements _$ClusterStatusResponseCopyWith<$Res> {
  __$ClusterStatusResponseCopyWithImpl(this._self, this._then);

  final _ClusterStatusResponse _self;
  final $Res Function(_ClusterStatusResponse) _then;

/// Create a copy of ClusterStatusResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? health = null,Object? total = null,Object? healthy = null,Object? hasQuorum = null,Object? leader = freezed,Object? nodes = null,}) {
  return _then(_ClusterStatusResponse(
health: null == health ? _self.health : health // ignore: cast_nullable_to_non_nullable
as String,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as BigInt,healthy: null == healthy ? _self.healthy : healthy // ignore: cast_nullable_to_non_nullable
as BigInt,hasQuorum: null == hasQuorum ? _self.hasQuorum : hasQuorum // ignore: cast_nullable_to_non_nullable
as bool,leader: freezed == leader ? _self.leader : leader // ignore: cast_nullable_to_non_nullable
as String?,nodes: null == nodes ? _self._nodes : nodes // ignore: cast_nullable_to_non_nullable
as List<ClusterNodeResponse>,
  ));
}


}

/// @nodoc
mixin _$LogRecord {

 PlatformInt64 get timestampMs; String get level; String? get taskId; String get message; String get eventType;
/// Create a copy of LogRecord
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LogRecordCopyWith<LogRecord> get copyWith => _$LogRecordCopyWithImpl<LogRecord>(this as LogRecord, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as LogRecord;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LogRecord&&(identical(other.timestampMs, _this.timestampMs) || other.timestampMs == _this.timestampMs)&&(identical(other.level, _this.level) || other.level == _this.level)&&(identical(other.taskId, _this.taskId) || other.taskId == _this.taskId)&&(identical(other.message, _this.message) || other.message == _this.message)&&(identical(other.eventType, _this.eventType) || other.eventType == _this.eventType));
}


@override
int get hashCode {
  final _this = this as LogRecord;
  return Object.hash(runtimeType,_this.timestampMs,_this.level,_this.taskId,_this.message,_this.eventType);
}

@override
String toString() {
  final _this = this as LogRecord;
  return 'LogRecord(timestampMs: ${_this.timestampMs}, level: ${_this.level}, taskId: ${_this.taskId}, message: ${_this.message}, eventType: ${_this.eventType})';
}


}

/// @nodoc
abstract mixin class $LogRecordCopyWith<$Res>  {
  factory $LogRecordCopyWith(LogRecord value, $Res Function(LogRecord) _then) = _$LogRecordCopyWithImpl;
@useResult
$Res call({
 PlatformInt64 timestampMs, String level, String? taskId, String message, String eventType
});




}
/// @nodoc
class _$LogRecordCopyWithImpl<$Res>
    implements $LogRecordCopyWith<$Res> {
  _$LogRecordCopyWithImpl(this._self, this._then);

  final LogRecord _self;
  final $Res Function(LogRecord) _then;

/// Create a copy of LogRecord
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? timestampMs = null,Object? level = null,Object? taskId = freezed,Object? message = null,Object? eventType = null,}) {
  return _then(LogRecord(
timestampMs: null == timestampMs ? _self.timestampMs : timestampMs // ignore: cast_nullable_to_non_nullable
as PlatformInt64,level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as String,taskId: freezed == taskId ? _self.taskId : taskId // ignore: cast_nullable_to_non_nullable
as String?,message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,eventType: null == eventType ? _self.eventType : eventType // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [LogRecord].
extension LogRecordPatterns on LogRecord {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _LogRecord value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _LogRecord() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _LogRecord value)  $default,){
final _that = this;
switch (_that) {
case _LogRecord():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _LogRecord value)?  $default,){
final _that = this;
switch (_that) {
case _LogRecord() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( PlatformInt64 timestampMs,  String level,  String? taskId,  String message,  String eventType)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _LogRecord() when $default != null:
return $default(_that.timestampMs,_that.level,_that.taskId,_that.message,_that.eventType);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( PlatformInt64 timestampMs,  String level,  String? taskId,  String message,  String eventType)  $default,) {final _that = this;
switch (_that) {
case _LogRecord():
return $default(_that.timestampMs,_that.level,_that.taskId,_that.message,_that.eventType);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( PlatformInt64 timestampMs,  String level,  String? taskId,  String message,  String eventType)?  $default,) {final _that = this;
switch (_that) {
case _LogRecord() when $default != null:
return $default(_that.timestampMs,_that.level,_that.taskId,_that.message,_that.eventType);case _:
  return null;

}
}

}

/// @nodoc


class _LogRecord implements LogRecord {
  const _LogRecord({required this.timestampMs, required this.level, this.taskId, required this.message, required this.eventType});
  

@override final  PlatformInt64 timestampMs;
@override final  String level;
@override final  String? taskId;
@override final  String message;
@override final  String eventType;

/// Create a copy of LogRecord
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$LogRecordCopyWith<_LogRecord> get copyWith => __$LogRecordCopyWithImpl<_LogRecord>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _LogRecord&&(identical(other.timestampMs, timestampMs) || other.timestampMs == timestampMs)&&(identical(other.level, level) || other.level == level)&&(identical(other.taskId, taskId) || other.taskId == taskId)&&(identical(other.message, message) || other.message == message)&&(identical(other.eventType, eventType) || other.eventType == eventType));
}


@override
int get hashCode {
    return Object.hash(runtimeType,timestampMs,level,taskId,message,eventType);
}

@override
String toString() {
    return 'LogRecord(timestampMs: $timestampMs, level: $level, taskId: $taskId, message: $message, eventType: $eventType)';
}


}

/// @nodoc
abstract mixin class _$LogRecordCopyWith<$Res> implements $LogRecordCopyWith<$Res> {
  factory _$LogRecordCopyWith(_LogRecord value, $Res Function(_LogRecord) _then) = __$LogRecordCopyWithImpl;
@override @useResult
$Res call({
 PlatformInt64 timestampMs, String level, String? taskId, String message, String eventType
});




}
/// @nodoc
class __$LogRecordCopyWithImpl<$Res>
    implements _$LogRecordCopyWith<$Res> {
  __$LogRecordCopyWithImpl(this._self, this._then);

  final _LogRecord _self;
  final $Res Function(_LogRecord) _then;

/// Create a copy of LogRecord
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? timestampMs = null,Object? level = null,Object? taskId = freezed,Object? message = null,Object? eventType = null,}) {
  return _then(_LogRecord(
timestampMs: null == timestampMs ? _self.timestampMs : timestampMs // ignore: cast_nullable_to_non_nullable
as PlatformInt64,level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as String,taskId: freezed == taskId ? _self.taskId : taskId // ignore: cast_nullable_to_non_nullable
as String?,message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,eventType: null == eventType ? _self.eventType : eventType // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$ModuleUploadResponse {

 String get hash; BigInt get size;
/// Create a copy of ModuleUploadResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ModuleUploadResponseCopyWith<ModuleUploadResponse> get copyWith => _$ModuleUploadResponseCopyWithImpl<ModuleUploadResponse>(this as ModuleUploadResponse, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ModuleUploadResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ModuleUploadResponse&&(identical(other.hash, _this.hash) || other.hash == _this.hash)&&(identical(other.size, _this.size) || other.size == _this.size));
}


@override
int get hashCode {
  final _this = this as ModuleUploadResponse;
  return Object.hash(runtimeType,_this.hash,_this.size);
}

@override
String toString() {
  final _this = this as ModuleUploadResponse;
  return 'ModuleUploadResponse(hash: ${_this.hash}, size: ${_this.size})';
}


}

/// @nodoc
abstract mixin class $ModuleUploadResponseCopyWith<$Res>  {
  factory $ModuleUploadResponseCopyWith(ModuleUploadResponse value, $Res Function(ModuleUploadResponse) _then) = _$ModuleUploadResponseCopyWithImpl;
@useResult
$Res call({
 String hash, BigInt size
});




}
/// @nodoc
class _$ModuleUploadResponseCopyWithImpl<$Res>
    implements $ModuleUploadResponseCopyWith<$Res> {
  _$ModuleUploadResponseCopyWithImpl(this._self, this._then);

  final ModuleUploadResponse _self;
  final $Res Function(ModuleUploadResponse) _then;

/// Create a copy of ModuleUploadResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? hash = null,Object? size = null,}) {
  return _then(ModuleUploadResponse(
hash: null == hash ? _self.hash : hash // ignore: cast_nullable_to_non_nullable
as String,size: null == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as BigInt,
  ));
}

}


/// Adds pattern-matching-related methods to [ModuleUploadResponse].
extension ModuleUploadResponsePatterns on ModuleUploadResponse {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ModuleUploadResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ModuleUploadResponse() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ModuleUploadResponse value)  $default,){
final _that = this;
switch (_that) {
case _ModuleUploadResponse():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ModuleUploadResponse value)?  $default,){
final _that = this;
switch (_that) {
case _ModuleUploadResponse() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String hash,  BigInt size)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ModuleUploadResponse() when $default != null:
return $default(_that.hash,_that.size);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String hash,  BigInt size)  $default,) {final _that = this;
switch (_that) {
case _ModuleUploadResponse():
return $default(_that.hash,_that.size);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String hash,  BigInt size)?  $default,) {final _that = this;
switch (_that) {
case _ModuleUploadResponse() when $default != null:
return $default(_that.hash,_that.size);case _:
  return null;

}
}

}

/// @nodoc


class _ModuleUploadResponse implements ModuleUploadResponse {
  const _ModuleUploadResponse({required this.hash, required this.size});
  

@override final  String hash;
@override final  BigInt size;

/// Create a copy of ModuleUploadResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ModuleUploadResponseCopyWith<_ModuleUploadResponse> get copyWith => __$ModuleUploadResponseCopyWithImpl<_ModuleUploadResponse>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ModuleUploadResponse&&(identical(other.hash, hash) || other.hash == hash)&&(identical(other.size, size) || other.size == size));
}


@override
int get hashCode {
    return Object.hash(runtimeType,hash,size);
}

@override
String toString() {
    return 'ModuleUploadResponse(hash: $hash, size: $size)';
}


}

/// @nodoc
abstract mixin class _$ModuleUploadResponseCopyWith<$Res> implements $ModuleUploadResponseCopyWith<$Res> {
  factory _$ModuleUploadResponseCopyWith(_ModuleUploadResponse value, $Res Function(_ModuleUploadResponse) _then) = __$ModuleUploadResponseCopyWithImpl;
@override @useResult
$Res call({
 String hash, BigInt size
});




}
/// @nodoc
class __$ModuleUploadResponseCopyWithImpl<$Res>
    implements _$ModuleUploadResponseCopyWith<$Res> {
  __$ModuleUploadResponseCopyWithImpl(this._self, this._then);

  final _ModuleUploadResponse _self;
  final $Res Function(_ModuleUploadResponse) _then;

/// Create a copy of ModuleUploadResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? hash = null,Object? size = null,}) {
  return _then(_ModuleUploadResponse(
hash: null == hash ? _self.hash : hash // ignore: cast_nullable_to_non_nullable
as String,size: null == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as BigInt,
  ));
}


}

/// @nodoc
mixin _$NodeRegistrationResponse {

 String get nodeId; String get address; String get status;
/// Create a copy of NodeRegistrationResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NodeRegistrationResponseCopyWith<NodeRegistrationResponse> get copyWith => _$NodeRegistrationResponseCopyWithImpl<NodeRegistrationResponse>(this as NodeRegistrationResponse, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as NodeRegistrationResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is NodeRegistrationResponse&&(identical(other.nodeId, _this.nodeId) || other.nodeId == _this.nodeId)&&(identical(other.address, _this.address) || other.address == _this.address)&&(identical(other.status, _this.status) || other.status == _this.status));
}


@override
int get hashCode {
  final _this = this as NodeRegistrationResponse;
  return Object.hash(runtimeType,_this.nodeId,_this.address,_this.status);
}

@override
String toString() {
  final _this = this as NodeRegistrationResponse;
  return 'NodeRegistrationResponse(nodeId: ${_this.nodeId}, address: ${_this.address}, status: ${_this.status})';
}


}

/// @nodoc
abstract mixin class $NodeRegistrationResponseCopyWith<$Res>  {
  factory $NodeRegistrationResponseCopyWith(NodeRegistrationResponse value, $Res Function(NodeRegistrationResponse) _then) = _$NodeRegistrationResponseCopyWithImpl;
@useResult
$Res call({
 String nodeId, String address, String status
});




}
/// @nodoc
class _$NodeRegistrationResponseCopyWithImpl<$Res>
    implements $NodeRegistrationResponseCopyWith<$Res> {
  _$NodeRegistrationResponseCopyWithImpl(this._self, this._then);

  final NodeRegistrationResponse _self;
  final $Res Function(NodeRegistrationResponse) _then;

/// Create a copy of NodeRegistrationResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? nodeId = null,Object? address = null,Object? status = null,}) {
  return _then(NodeRegistrationResponse(
nodeId: null == nodeId ? _self.nodeId : nodeId // ignore: cast_nullable_to_non_nullable
as String,address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [NodeRegistrationResponse].
extension NodeRegistrationResponsePatterns on NodeRegistrationResponse {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _NodeRegistrationResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _NodeRegistrationResponse() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _NodeRegistrationResponse value)  $default,){
final _that = this;
switch (_that) {
case _NodeRegistrationResponse():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _NodeRegistrationResponse value)?  $default,){
final _that = this;
switch (_that) {
case _NodeRegistrationResponse() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String nodeId,  String address,  String status)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _NodeRegistrationResponse() when $default != null:
return $default(_that.nodeId,_that.address,_that.status);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String nodeId,  String address,  String status)  $default,) {final _that = this;
switch (_that) {
case _NodeRegistrationResponse():
return $default(_that.nodeId,_that.address,_that.status);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String nodeId,  String address,  String status)?  $default,) {final _that = this;
switch (_that) {
case _NodeRegistrationResponse() when $default != null:
return $default(_that.nodeId,_that.address,_that.status);case _:
  return null;

}
}

}

/// @nodoc


class _NodeRegistrationResponse implements NodeRegistrationResponse {
  const _NodeRegistrationResponse({required this.nodeId, required this.address, required this.status});
  

@override final  String nodeId;
@override final  String address;
@override final  String status;

/// Create a copy of NodeRegistrationResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$NodeRegistrationResponseCopyWith<_NodeRegistrationResponse> get copyWith => __$NodeRegistrationResponseCopyWithImpl<_NodeRegistrationResponse>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _NodeRegistrationResponse&&(identical(other.nodeId, nodeId) || other.nodeId == nodeId)&&(identical(other.address, address) || other.address == address)&&(identical(other.status, status) || other.status == status));
}


@override
int get hashCode {
    return Object.hash(runtimeType,nodeId,address,status);
}

@override
String toString() {
    return 'NodeRegistrationResponse(nodeId: $nodeId, address: $address, status: $status)';
}


}

/// @nodoc
abstract mixin class _$NodeRegistrationResponseCopyWith<$Res> implements $NodeRegistrationResponseCopyWith<$Res> {
  factory _$NodeRegistrationResponseCopyWith(_NodeRegistrationResponse value, $Res Function(_NodeRegistrationResponse) _then) = __$NodeRegistrationResponseCopyWithImpl;
@override @useResult
$Res call({
 String nodeId, String address, String status
});




}
/// @nodoc
class __$NodeRegistrationResponseCopyWithImpl<$Res>
    implements _$NodeRegistrationResponseCopyWith<$Res> {
  __$NodeRegistrationResponseCopyWithImpl(this._self, this._then);

  final _NodeRegistrationResponse _self;
  final $Res Function(_NodeRegistrationResponse) _then;

/// Create a copy of NodeRegistrationResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? nodeId = null,Object? address = null,Object? status = null,}) {
  return _then(_NodeRegistrationResponse(
nodeId: null == nodeId ? _self.nodeId : nodeId // ignore: cast_nullable_to_non_nullable
as String,address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$RuntimeInfo {

 String get version; bool get isRunning; String get backend; int get workerCount;
/// Create a copy of RuntimeInfo
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RuntimeInfoCopyWith<RuntimeInfo> get copyWith => _$RuntimeInfoCopyWithImpl<RuntimeInfo>(this as RuntimeInfo, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as RuntimeInfo;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RuntimeInfo&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.isRunning, _this.isRunning) || other.isRunning == _this.isRunning)&&(identical(other.backend, _this.backend) || other.backend == _this.backend)&&(identical(other.workerCount, _this.workerCount) || other.workerCount == _this.workerCount));
}


@override
int get hashCode {
  final _this = this as RuntimeInfo;
  return Object.hash(runtimeType,_this.version,_this.isRunning,_this.backend,_this.workerCount);
}

@override
String toString() {
  final _this = this as RuntimeInfo;
  return 'RuntimeInfo(version: ${_this.version}, isRunning: ${_this.isRunning}, backend: ${_this.backend}, workerCount: ${_this.workerCount})';
}


}

/// @nodoc
abstract mixin class $RuntimeInfoCopyWith<$Res>  {
  factory $RuntimeInfoCopyWith(RuntimeInfo value, $Res Function(RuntimeInfo) _then) = _$RuntimeInfoCopyWithImpl;
@useResult
$Res call({
 String version, bool isRunning, String backend, int workerCount
});




}
/// @nodoc
class _$RuntimeInfoCopyWithImpl<$Res>
    implements $RuntimeInfoCopyWith<$Res> {
  _$RuntimeInfoCopyWithImpl(this._self, this._then);

  final RuntimeInfo _self;
  final $Res Function(RuntimeInfo) _then;

/// Create a copy of RuntimeInfo
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? version = null,Object? isRunning = null,Object? backend = null,Object? workerCount = null,}) {
  return _then(RuntimeInfo(
version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,isRunning: null == isRunning ? _self.isRunning : isRunning // ignore: cast_nullable_to_non_nullable
as bool,backend: null == backend ? _self.backend : backend // ignore: cast_nullable_to_non_nullable
as String,workerCount: null == workerCount ? _self.workerCount : workerCount // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [RuntimeInfo].
extension RuntimeInfoPatterns on RuntimeInfo {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _RuntimeInfo value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _RuntimeInfo() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _RuntimeInfo value)  $default,){
final _that = this;
switch (_that) {
case _RuntimeInfo():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _RuntimeInfo value)?  $default,){
final _that = this;
switch (_that) {
case _RuntimeInfo() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String version,  bool isRunning,  String backend,  int workerCount)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _RuntimeInfo() when $default != null:
return $default(_that.version,_that.isRunning,_that.backend,_that.workerCount);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String version,  bool isRunning,  String backend,  int workerCount)  $default,) {final _that = this;
switch (_that) {
case _RuntimeInfo():
return $default(_that.version,_that.isRunning,_that.backend,_that.workerCount);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String version,  bool isRunning,  String backend,  int workerCount)?  $default,) {final _that = this;
switch (_that) {
case _RuntimeInfo() when $default != null:
return $default(_that.version,_that.isRunning,_that.backend,_that.workerCount);case _:
  return null;

}
}

}

/// @nodoc


class _RuntimeInfo implements RuntimeInfo {
  const _RuntimeInfo({required this.version, required this.isRunning, required this.backend, required this.workerCount});
  

@override final  String version;
@override final  bool isRunning;
@override final  String backend;
@override final  int workerCount;

/// Create a copy of RuntimeInfo
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$RuntimeInfoCopyWith<_RuntimeInfo> get copyWith => __$RuntimeInfoCopyWithImpl<_RuntimeInfo>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _RuntimeInfo&&(identical(other.version, version) || other.version == version)&&(identical(other.isRunning, isRunning) || other.isRunning == isRunning)&&(identical(other.backend, backend) || other.backend == backend)&&(identical(other.workerCount, workerCount) || other.workerCount == workerCount));
}


@override
int get hashCode {
    return Object.hash(runtimeType,version,isRunning,backend,workerCount);
}

@override
String toString() {
    return 'RuntimeInfo(version: $version, isRunning: $isRunning, backend: $backend, workerCount: $workerCount)';
}


}

/// @nodoc
abstract mixin class _$RuntimeInfoCopyWith<$Res> implements $RuntimeInfoCopyWith<$Res> {
  factory _$RuntimeInfoCopyWith(_RuntimeInfo value, $Res Function(_RuntimeInfo) _then) = __$RuntimeInfoCopyWithImpl;
@override @useResult
$Res call({
 String version, bool isRunning, String backend, int workerCount
});




}
/// @nodoc
class __$RuntimeInfoCopyWithImpl<$Res>
    implements _$RuntimeInfoCopyWith<$Res> {
  __$RuntimeInfoCopyWithImpl(this._self, this._then);

  final _RuntimeInfo _self;
  final $Res Function(_RuntimeInfo) _then;

/// Create a copy of RuntimeInfo
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? version = null,Object? isRunning = null,Object? backend = null,Object? workerCount = null,}) {
  return _then(_RuntimeInfo(
version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,isRunning: null == isRunning ? _self.isRunning : isRunning // ignore: cast_nullable_to_non_nullable
as bool,backend: null == backend ? _self.backend : backend // ignore: cast_nullable_to_non_nullable
as String,workerCount: null == workerCount ? _self.workerCount : workerCount // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc
mixin _$TaskRequest {

 String get wasmModuleHash; String get entrypoint; String get priority; BigInt get timeoutMs; int get maxRetries;
/// Create a copy of TaskRequest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TaskRequestCopyWith<TaskRequest> get copyWith => _$TaskRequestCopyWithImpl<TaskRequest>(this as TaskRequest, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as TaskRequest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TaskRequest&&(identical(other.wasmModuleHash, _this.wasmModuleHash) || other.wasmModuleHash == _this.wasmModuleHash)&&(identical(other.entrypoint, _this.entrypoint) || other.entrypoint == _this.entrypoint)&&(identical(other.priority, _this.priority) || other.priority == _this.priority)&&(identical(other.timeoutMs, _this.timeoutMs) || other.timeoutMs == _this.timeoutMs)&&(identical(other.maxRetries, _this.maxRetries) || other.maxRetries == _this.maxRetries));
}


@override
int get hashCode {
  final _this = this as TaskRequest;
  return Object.hash(runtimeType,_this.wasmModuleHash,_this.entrypoint,_this.priority,_this.timeoutMs,_this.maxRetries);
}

@override
String toString() {
  final _this = this as TaskRequest;
  return 'TaskRequest(wasmModuleHash: ${_this.wasmModuleHash}, entrypoint: ${_this.entrypoint}, priority: ${_this.priority}, timeoutMs: ${_this.timeoutMs}, maxRetries: ${_this.maxRetries})';
}


}

/// @nodoc
abstract mixin class $TaskRequestCopyWith<$Res>  {
  factory $TaskRequestCopyWith(TaskRequest value, $Res Function(TaskRequest) _then) = _$TaskRequestCopyWithImpl;
@useResult
$Res call({
 String wasmModuleHash, String entrypoint, String priority, BigInt timeoutMs, int maxRetries
});




}
/// @nodoc
class _$TaskRequestCopyWithImpl<$Res>
    implements $TaskRequestCopyWith<$Res> {
  _$TaskRequestCopyWithImpl(this._self, this._then);

  final TaskRequest _self;
  final $Res Function(TaskRequest) _then;

/// Create a copy of TaskRequest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? wasmModuleHash = null,Object? entrypoint = null,Object? priority = null,Object? timeoutMs = null,Object? maxRetries = null,}) {
  return _then(TaskRequest(
wasmModuleHash: null == wasmModuleHash ? _self.wasmModuleHash : wasmModuleHash // ignore: cast_nullable_to_non_nullable
as String,entrypoint: null == entrypoint ? _self.entrypoint : entrypoint // ignore: cast_nullable_to_non_nullable
as String,priority: null == priority ? _self.priority : priority // ignore: cast_nullable_to_non_nullable
as String,timeoutMs: null == timeoutMs ? _self.timeoutMs : timeoutMs // ignore: cast_nullable_to_non_nullable
as BigInt,maxRetries: null == maxRetries ? _self.maxRetries : maxRetries // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [TaskRequest].
extension TaskRequestPatterns on TaskRequest {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TaskRequest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TaskRequest() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TaskRequest value)  $default,){
final _that = this;
switch (_that) {
case _TaskRequest():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TaskRequest value)?  $default,){
final _that = this;
switch (_that) {
case _TaskRequest() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String wasmModuleHash,  String entrypoint,  String priority,  BigInt timeoutMs,  int maxRetries)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TaskRequest() when $default != null:
return $default(_that.wasmModuleHash,_that.entrypoint,_that.priority,_that.timeoutMs,_that.maxRetries);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String wasmModuleHash,  String entrypoint,  String priority,  BigInt timeoutMs,  int maxRetries)  $default,) {final _that = this;
switch (_that) {
case _TaskRequest():
return $default(_that.wasmModuleHash,_that.entrypoint,_that.priority,_that.timeoutMs,_that.maxRetries);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String wasmModuleHash,  String entrypoint,  String priority,  BigInt timeoutMs,  int maxRetries)?  $default,) {final _that = this;
switch (_that) {
case _TaskRequest() when $default != null:
return $default(_that.wasmModuleHash,_that.entrypoint,_that.priority,_that.timeoutMs,_that.maxRetries);case _:
  return null;

}
}

}

/// @nodoc


class _TaskRequest implements TaskRequest {
  const _TaskRequest({required this.wasmModuleHash, required this.entrypoint, required this.priority, required this.timeoutMs, required this.maxRetries});
  

@override final  String wasmModuleHash;
@override final  String entrypoint;
@override final  String priority;
@override final  BigInt timeoutMs;
@override final  int maxRetries;

/// Create a copy of TaskRequest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TaskRequestCopyWith<_TaskRequest> get copyWith => __$TaskRequestCopyWithImpl<_TaskRequest>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TaskRequest&&(identical(other.wasmModuleHash, wasmModuleHash) || other.wasmModuleHash == wasmModuleHash)&&(identical(other.entrypoint, entrypoint) || other.entrypoint == entrypoint)&&(identical(other.priority, priority) || other.priority == priority)&&(identical(other.timeoutMs, timeoutMs) || other.timeoutMs == timeoutMs)&&(identical(other.maxRetries, maxRetries) || other.maxRetries == maxRetries));
}


@override
int get hashCode {
    return Object.hash(runtimeType,wasmModuleHash,entrypoint,priority,timeoutMs,maxRetries);
}

@override
String toString() {
    return 'TaskRequest(wasmModuleHash: $wasmModuleHash, entrypoint: $entrypoint, priority: $priority, timeoutMs: $timeoutMs, maxRetries: $maxRetries)';
}


}

/// @nodoc
abstract mixin class _$TaskRequestCopyWith<$Res> implements $TaskRequestCopyWith<$Res> {
  factory _$TaskRequestCopyWith(_TaskRequest value, $Res Function(_TaskRequest) _then) = __$TaskRequestCopyWithImpl;
@override @useResult
$Res call({
 String wasmModuleHash, String entrypoint, String priority, BigInt timeoutMs, int maxRetries
});




}
/// @nodoc
class __$TaskRequestCopyWithImpl<$Res>
    implements _$TaskRequestCopyWith<$Res> {
  __$TaskRequestCopyWithImpl(this._self, this._then);

  final _TaskRequest _self;
  final $Res Function(_TaskRequest) _then;

/// Create a copy of TaskRequest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? wasmModuleHash = null,Object? entrypoint = null,Object? priority = null,Object? timeoutMs = null,Object? maxRetries = null,}) {
  return _then(_TaskRequest(
wasmModuleHash: null == wasmModuleHash ? _self.wasmModuleHash : wasmModuleHash // ignore: cast_nullable_to_non_nullable
as String,entrypoint: null == entrypoint ? _self.entrypoint : entrypoint // ignore: cast_nullable_to_non_nullable
as String,priority: null == priority ? _self.priority : priority // ignore: cast_nullable_to_non_nullable
as String,timeoutMs: null == timeoutMs ? _self.timeoutMs : timeoutMs // ignore: cast_nullable_to_non_nullable
as BigInt,maxRetries: null == maxRetries ? _self.maxRetries : maxRetries // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc
mixin _$TaskStatusResponse {

 String get taskId; String get state; PlatformInt64 get createdAt; PlatformInt64 get updatedAt; int get attempts; String? get errorMessage;
/// Create a copy of TaskStatusResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TaskStatusResponseCopyWith<TaskStatusResponse> get copyWith => _$TaskStatusResponseCopyWithImpl<TaskStatusResponse>(this as TaskStatusResponse, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as TaskStatusResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TaskStatusResponse&&(identical(other.taskId, _this.taskId) || other.taskId == _this.taskId)&&(identical(other.state, _this.state) || other.state == _this.state)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt)&&(identical(other.attempts, _this.attempts) || other.attempts == _this.attempts)&&(identical(other.errorMessage, _this.errorMessage) || other.errorMessage == _this.errorMessage));
}


@override
int get hashCode {
  final _this = this as TaskStatusResponse;
  return Object.hash(runtimeType,_this.taskId,_this.state,_this.createdAt,_this.updatedAt,_this.attempts,_this.errorMessage);
}

@override
String toString() {
  final _this = this as TaskStatusResponse;
  return 'TaskStatusResponse(taskId: ${_this.taskId}, state: ${_this.state}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt}, attempts: ${_this.attempts}, errorMessage: ${_this.errorMessage})';
}


}

/// @nodoc
abstract mixin class $TaskStatusResponseCopyWith<$Res>  {
  factory $TaskStatusResponseCopyWith(TaskStatusResponse value, $Res Function(TaskStatusResponse) _then) = _$TaskStatusResponseCopyWithImpl;
@useResult
$Res call({
 String taskId, String state, PlatformInt64 createdAt, PlatformInt64 updatedAt, int attempts, String? errorMessage
});




}
/// @nodoc
class _$TaskStatusResponseCopyWithImpl<$Res>
    implements $TaskStatusResponseCopyWith<$Res> {
  _$TaskStatusResponseCopyWithImpl(this._self, this._then);

  final TaskStatusResponse _self;
  final $Res Function(TaskStatusResponse) _then;

/// Create a copy of TaskStatusResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? taskId = null,Object? state = null,Object? createdAt = null,Object? updatedAt = null,Object? attempts = null,Object? errorMessage = freezed,}) {
  return _then(TaskStatusResponse(
taskId: null == taskId ? _self.taskId : taskId // ignore: cast_nullable_to_non_nullable
as String,state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as String,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as PlatformInt64,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as PlatformInt64,attempts: null == attempts ? _self.attempts : attempts // ignore: cast_nullable_to_non_nullable
as int,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [TaskStatusResponse].
extension TaskStatusResponsePatterns on TaskStatusResponse {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TaskStatusResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TaskStatusResponse() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TaskStatusResponse value)  $default,){
final _that = this;
switch (_that) {
case _TaskStatusResponse():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TaskStatusResponse value)?  $default,){
final _that = this;
switch (_that) {
case _TaskStatusResponse() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String taskId,  String state,  PlatformInt64 createdAt,  PlatformInt64 updatedAt,  int attempts,  String? errorMessage)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TaskStatusResponse() when $default != null:
return $default(_that.taskId,_that.state,_that.createdAt,_that.updatedAt,_that.attempts,_that.errorMessage);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String taskId,  String state,  PlatformInt64 createdAt,  PlatformInt64 updatedAt,  int attempts,  String? errorMessage)  $default,) {final _that = this;
switch (_that) {
case _TaskStatusResponse():
return $default(_that.taskId,_that.state,_that.createdAt,_that.updatedAt,_that.attempts,_that.errorMessage);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String taskId,  String state,  PlatformInt64 createdAt,  PlatformInt64 updatedAt,  int attempts,  String? errorMessage)?  $default,) {final _that = this;
switch (_that) {
case _TaskStatusResponse() when $default != null:
return $default(_that.taskId,_that.state,_that.createdAt,_that.updatedAt,_that.attempts,_that.errorMessage);case _:
  return null;

}
}

}

/// @nodoc


class _TaskStatusResponse implements TaskStatusResponse {
  const _TaskStatusResponse({required this.taskId, required this.state, required this.createdAt, required this.updatedAt, required this.attempts, this.errorMessage});
  

@override final  String taskId;
@override final  String state;
@override final  PlatformInt64 createdAt;
@override final  PlatformInt64 updatedAt;
@override final  int attempts;
@override final  String? errorMessage;

/// Create a copy of TaskStatusResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TaskStatusResponseCopyWith<_TaskStatusResponse> get copyWith => __$TaskStatusResponseCopyWithImpl<_TaskStatusResponse>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TaskStatusResponse&&(identical(other.taskId, taskId) || other.taskId == taskId)&&(identical(other.state, state) || other.state == state)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.attempts, attempts) || other.attempts == attempts)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage));
}


@override
int get hashCode {
    return Object.hash(runtimeType,taskId,state,createdAt,updatedAt,attempts,errorMessage);
}

@override
String toString() {
    return 'TaskStatusResponse(taskId: $taskId, state: $state, createdAt: $createdAt, updatedAt: $updatedAt, attempts: $attempts, errorMessage: $errorMessage)';
}


}

/// @nodoc
abstract mixin class _$TaskStatusResponseCopyWith<$Res> implements $TaskStatusResponseCopyWith<$Res> {
  factory _$TaskStatusResponseCopyWith(_TaskStatusResponse value, $Res Function(_TaskStatusResponse) _then) = __$TaskStatusResponseCopyWithImpl;
@override @useResult
$Res call({
 String taskId, String state, PlatformInt64 createdAt, PlatformInt64 updatedAt, int attempts, String? errorMessage
});




}
/// @nodoc
class __$TaskStatusResponseCopyWithImpl<$Res>
    implements _$TaskStatusResponseCopyWith<$Res> {
  __$TaskStatusResponseCopyWithImpl(this._self, this._then);

  final _TaskStatusResponse _self;
  final $Res Function(_TaskStatusResponse) _then;

/// Create a copy of TaskStatusResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? taskId = null,Object? state = null,Object? createdAt = null,Object? updatedAt = null,Object? attempts = null,Object? errorMessage = freezed,}) {
  return _then(_TaskStatusResponse(
taskId: null == taskId ? _self.taskId : taskId // ignore: cast_nullable_to_non_nullable
as String,state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as String,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as PlatformInt64,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as PlatformInt64,attempts: null == attempts ? _self.attempts : attempts // ignore: cast_nullable_to_non_nullable
as int,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc
mixin _$WorkflowStartResponse {

 String get workflowId; String get name; String get status;
/// Create a copy of WorkflowStartResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WorkflowStartResponseCopyWith<WorkflowStartResponse> get copyWith => _$WorkflowStartResponseCopyWithImpl<WorkflowStartResponse>(this as WorkflowStartResponse, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as WorkflowStartResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is WorkflowStartResponse&&(identical(other.workflowId, _this.workflowId) || other.workflowId == _this.workflowId)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.status, _this.status) || other.status == _this.status));
}


@override
int get hashCode {
  final _this = this as WorkflowStartResponse;
  return Object.hash(runtimeType,_this.workflowId,_this.name,_this.status);
}

@override
String toString() {
  final _this = this as WorkflowStartResponse;
  return 'WorkflowStartResponse(workflowId: ${_this.workflowId}, name: ${_this.name}, status: ${_this.status})';
}


}

/// @nodoc
abstract mixin class $WorkflowStartResponseCopyWith<$Res>  {
  factory $WorkflowStartResponseCopyWith(WorkflowStartResponse value, $Res Function(WorkflowStartResponse) _then) = _$WorkflowStartResponseCopyWithImpl;
@useResult
$Res call({
 String workflowId, String name, String status
});




}
/// @nodoc
class _$WorkflowStartResponseCopyWithImpl<$Res>
    implements $WorkflowStartResponseCopyWith<$Res> {
  _$WorkflowStartResponseCopyWithImpl(this._self, this._then);

  final WorkflowStartResponse _self;
  final $Res Function(WorkflowStartResponse) _then;

/// Create a copy of WorkflowStartResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? workflowId = null,Object? name = null,Object? status = null,}) {
  return _then(WorkflowStartResponse(
workflowId: null == workflowId ? _self.workflowId : workflowId // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [WorkflowStartResponse].
extension WorkflowStartResponsePatterns on WorkflowStartResponse {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _WorkflowStartResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _WorkflowStartResponse() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _WorkflowStartResponse value)  $default,){
final _that = this;
switch (_that) {
case _WorkflowStartResponse():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _WorkflowStartResponse value)?  $default,){
final _that = this;
switch (_that) {
case _WorkflowStartResponse() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String workflowId,  String name,  String status)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _WorkflowStartResponse() when $default != null:
return $default(_that.workflowId,_that.name,_that.status);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String workflowId,  String name,  String status)  $default,) {final _that = this;
switch (_that) {
case _WorkflowStartResponse():
return $default(_that.workflowId,_that.name,_that.status);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String workflowId,  String name,  String status)?  $default,) {final _that = this;
switch (_that) {
case _WorkflowStartResponse() when $default != null:
return $default(_that.workflowId,_that.name,_that.status);case _:
  return null;

}
}

}

/// @nodoc


class _WorkflowStartResponse implements WorkflowStartResponse {
  const _WorkflowStartResponse({required this.workflowId, required this.name, required this.status});
  

@override final  String workflowId;
@override final  String name;
@override final  String status;

/// Create a copy of WorkflowStartResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$WorkflowStartResponseCopyWith<_WorkflowStartResponse> get copyWith => __$WorkflowStartResponseCopyWithImpl<_WorkflowStartResponse>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _WorkflowStartResponse&&(identical(other.workflowId, workflowId) || other.workflowId == workflowId)&&(identical(other.name, name) || other.name == name)&&(identical(other.status, status) || other.status == status));
}


@override
int get hashCode {
    return Object.hash(runtimeType,workflowId,name,status);
}

@override
String toString() {
    return 'WorkflowStartResponse(workflowId: $workflowId, name: $name, status: $status)';
}


}

/// @nodoc
abstract mixin class _$WorkflowStartResponseCopyWith<$Res> implements $WorkflowStartResponseCopyWith<$Res> {
  factory _$WorkflowStartResponseCopyWith(_WorkflowStartResponse value, $Res Function(_WorkflowStartResponse) _then) = __$WorkflowStartResponseCopyWithImpl;
@override @useResult
$Res call({
 String workflowId, String name, String status
});




}
/// @nodoc
class __$WorkflowStartResponseCopyWithImpl<$Res>
    implements _$WorkflowStartResponseCopyWith<$Res> {
  __$WorkflowStartResponseCopyWithImpl(this._self, this._then);

  final _WorkflowStartResponse _self;
  final $Res Function(_WorkflowStartResponse) _then;

/// Create a copy of WorkflowStartResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? workflowId = null,Object? name = null,Object? status = null,}) {
  return _then(_WorkflowStartResponse(
workflowId: null == workflowId ? _self.workflowId : workflowId // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$WorkflowStatusResponse {

 String get workflowId; String get name; String get status; String? get error; PlatformInt64 get startedAt; PlatformInt64? get finishedAt;
/// Create a copy of WorkflowStatusResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WorkflowStatusResponseCopyWith<WorkflowStatusResponse> get copyWith => _$WorkflowStatusResponseCopyWithImpl<WorkflowStatusResponse>(this as WorkflowStatusResponse, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as WorkflowStatusResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is WorkflowStatusResponse&&(identical(other.workflowId, _this.workflowId) || other.workflowId == _this.workflowId)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.error, _this.error) || other.error == _this.error)&&(identical(other.startedAt, _this.startedAt) || other.startedAt == _this.startedAt)&&(identical(other.finishedAt, _this.finishedAt) || other.finishedAt == _this.finishedAt));
}


@override
int get hashCode {
  final _this = this as WorkflowStatusResponse;
  return Object.hash(runtimeType,_this.workflowId,_this.name,_this.status,_this.error,_this.startedAt,_this.finishedAt);
}

@override
String toString() {
  final _this = this as WorkflowStatusResponse;
  return 'WorkflowStatusResponse(workflowId: ${_this.workflowId}, name: ${_this.name}, status: ${_this.status}, error: ${_this.error}, startedAt: ${_this.startedAt}, finishedAt: ${_this.finishedAt})';
}


}

/// @nodoc
abstract mixin class $WorkflowStatusResponseCopyWith<$Res>  {
  factory $WorkflowStatusResponseCopyWith(WorkflowStatusResponse value, $Res Function(WorkflowStatusResponse) _then) = _$WorkflowStatusResponseCopyWithImpl;
@useResult
$Res call({
 String workflowId, String name, String status, String? error, PlatformInt64 startedAt, PlatformInt64? finishedAt
});




}
/// @nodoc
class _$WorkflowStatusResponseCopyWithImpl<$Res>
    implements $WorkflowStatusResponseCopyWith<$Res> {
  _$WorkflowStatusResponseCopyWithImpl(this._self, this._then);

  final WorkflowStatusResponse _self;
  final $Res Function(WorkflowStatusResponse) _then;

/// Create a copy of WorkflowStatusResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? workflowId = null,Object? name = null,Object? status = null,Object? error = freezed,Object? startedAt = null,Object? finishedAt = freezed,}) {
  return _then(WorkflowStatusResponse(
workflowId: null == workflowId ? _self.workflowId : workflowId // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,startedAt: null == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as PlatformInt64,finishedAt: freezed == finishedAt ? _self.finishedAt : finishedAt // ignore: cast_nullable_to_non_nullable
as PlatformInt64?,
  ));
}

}


/// Adds pattern-matching-related methods to [WorkflowStatusResponse].
extension WorkflowStatusResponsePatterns on WorkflowStatusResponse {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _WorkflowStatusResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _WorkflowStatusResponse() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _WorkflowStatusResponse value)  $default,){
final _that = this;
switch (_that) {
case _WorkflowStatusResponse():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _WorkflowStatusResponse value)?  $default,){
final _that = this;
switch (_that) {
case _WorkflowStatusResponse() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String workflowId,  String name,  String status,  String? error,  PlatformInt64 startedAt,  PlatformInt64? finishedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _WorkflowStatusResponse() when $default != null:
return $default(_that.workflowId,_that.name,_that.status,_that.error,_that.startedAt,_that.finishedAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String workflowId,  String name,  String status,  String? error,  PlatformInt64 startedAt,  PlatformInt64? finishedAt)  $default,) {final _that = this;
switch (_that) {
case _WorkflowStatusResponse():
return $default(_that.workflowId,_that.name,_that.status,_that.error,_that.startedAt,_that.finishedAt);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String workflowId,  String name,  String status,  String? error,  PlatformInt64 startedAt,  PlatformInt64? finishedAt)?  $default,) {final _that = this;
switch (_that) {
case _WorkflowStatusResponse() when $default != null:
return $default(_that.workflowId,_that.name,_that.status,_that.error,_that.startedAt,_that.finishedAt);case _:
  return null;

}
}

}

/// @nodoc


class _WorkflowStatusResponse implements WorkflowStatusResponse {
  const _WorkflowStatusResponse({required this.workflowId, required this.name, required this.status, this.error, required this.startedAt, this.finishedAt});
  

@override final  String workflowId;
@override final  String name;
@override final  String status;
@override final  String? error;
@override final  PlatformInt64 startedAt;
@override final  PlatformInt64? finishedAt;

/// Create a copy of WorkflowStatusResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$WorkflowStatusResponseCopyWith<_WorkflowStatusResponse> get copyWith => __$WorkflowStatusResponseCopyWithImpl<_WorkflowStatusResponse>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _WorkflowStatusResponse&&(identical(other.workflowId, workflowId) || other.workflowId == workflowId)&&(identical(other.name, name) || other.name == name)&&(identical(other.status, status) || other.status == status)&&(identical(other.error, error) || other.error == error)&&(identical(other.startedAt, startedAt) || other.startedAt == startedAt)&&(identical(other.finishedAt, finishedAt) || other.finishedAt == finishedAt));
}


@override
int get hashCode {
    return Object.hash(runtimeType,workflowId,name,status,error,startedAt,finishedAt);
}

@override
String toString() {
    return 'WorkflowStatusResponse(workflowId: $workflowId, name: $name, status: $status, error: $error, startedAt: $startedAt, finishedAt: $finishedAt)';
}


}

/// @nodoc
abstract mixin class _$WorkflowStatusResponseCopyWith<$Res> implements $WorkflowStatusResponseCopyWith<$Res> {
  factory _$WorkflowStatusResponseCopyWith(_WorkflowStatusResponse value, $Res Function(_WorkflowStatusResponse) _then) = __$WorkflowStatusResponseCopyWithImpl;
@override @useResult
$Res call({
 String workflowId, String name, String status, String? error, PlatformInt64 startedAt, PlatformInt64? finishedAt
});




}
/// @nodoc
class __$WorkflowStatusResponseCopyWithImpl<$Res>
    implements _$WorkflowStatusResponseCopyWith<$Res> {
  __$WorkflowStatusResponseCopyWithImpl(this._self, this._then);

  final _WorkflowStatusResponse _self;
  final $Res Function(_WorkflowStatusResponse) _then;

/// Create a copy of WorkflowStatusResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? workflowId = null,Object? name = null,Object? status = null,Object? error = freezed,Object? startedAt = null,Object? finishedAt = freezed,}) {
  return _then(_WorkflowStatusResponse(
workflowId: null == workflowId ? _self.workflowId : workflowId // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,startedAt: null == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as PlatformInt64,finishedAt: freezed == finishedAt ? _self.finishedAt : finishedAt // ignore: cast_nullable_to_non_nullable
as PlatformInt64?,
  ));
}


}

// dart format on
