enum Zone { north, south }

enum Period {
  six('6h', 6, 15),
  twelve('12h', 12, 30),
  day('24h', 24, 60);

  const Period(this.wire, this.hours, this.minutes);
  final String wire;
  final int hours;
  final int minutes;
}

enum Metric { temperature, humidity }

enum PulseIssue { unavailable, unauthorized, invalid, storage }

sealed class Result<T> {
  const Result();
}

final class Success<T> extends Result<T> {
  const Success(this.value);
  final T value;
}

final class Failure<T> extends Result<T> {
  const Failure(this.issue);
  final PulseIssue issue;
}

Map<String, Object?> jsonObject(Object? value) {
  if (value is Map<String, Object?>) return value;
  throw const FormatException('Expected object');
}

T field<T>(Map<String, Object?> body, String key) {
  if (body[key] case final T value) return value;
  throw FormatException('Invalid field: $key');
}

double number(Map<String, Object?> body, String key) {
  final value = field<num>(body, key);
  if (!value.isFinite) throw const FormatException('Expected a finite value');
  return value.toDouble();
}

DateTime instant(Map<String, Object?> map, String key) =>
    DateTime.fromMillisecondsSinceEpoch(field<int>(map, key), isUtc: true);

bool validAccessKey(String key) => RegExp(r'^[a-f0-9]{64}$').hasMatch(key);

typedef Selection = ({Zone zone, Period period});
const defaultSelection = (zone: Zone.north, period: Period.six);

class Limit {
  const Limit(this.low, this.high);
  factory Limit.fromJson(Map<String, Object?> data) {
    final result = Limit(number(data, 'low'), number(data, 'high'));
    if (result.low >= result.high) {
      throw const FormatException('Invalid target');
    }
    return result;
  }
  final double low;
  final double high;
  bool contains(double value) => value >= low && value <= high;
  Map<String, double> toJson() => {'low': low, 'high': high};
}

class Aggregate {
  const Aggregate(this.mean, this.min, this.max);
  factory Aggregate.fromJson(Map<String, Object?> data) {
    final result = Aggregate(
      number(data, 'mean'),
      number(data, 'min'),
      number(data, 'max'),
    );
    if (result.min > result.max ||
        result.mean < result.min - 0.0000001 ||
        result.mean > result.max + 0.0000001) {
      throw const FormatException('Invalid aggregate');
    }
    return result;
  }
  final double mean;
  final double min;
  final double max;
  bool outside(Limit limit) => !limit.contains(min) || !limit.contains(max);
  Map<String, double> toJson() => {'mean': mean, 'min': min, 'max': max};
}

class Bucket {
  const Bucket(this.at, this.count, this.temperature, this.humidity);

  factory Bucket.fromJson(Map<String, Object?> data) {
    final count = field<int>(data, 'count');
    if (count < 0 ||
        count == 0 &&
            (data['temperature'] != null || data['humidity'] != null)) {
      throw const FormatException('Invalid sample count');
    }
    return Bucket(
      instant(data, 'at'),
      count,
      count == 0 ? null : Aggregate.fromJson(jsonObject(data['temperature'])),
      count == 0 ? null : Aggregate.fromJson(jsonObject(data['humidity'])),
    );
  }
  final DateTime at;
  final int count;
  final Aggregate? temperature;
  final Aggregate? humidity;

  Aggregate? metric(Metric choice) =>
      choice == Metric.temperature ? temperature : humidity;
  Map<String, Object?> toJson() => {
    'at': at.millisecondsSinceEpoch,
    'count': count,
    'temperature': temperature?.toJson(),
    'humidity': humidity?.toJson(),
  };
}

class Reading {
  const Reading(this.at, this.temperature, this.humidity);
  factory Reading.fromJson(Map<String, Object?> data) => Reading(
    instant(data, 'at'),
    number(data, 'temperature'),
    number(data, 'humidity'),
  );
  final DateTime at;
  final double temperature;
  final double humidity;
  Map<String, Object> toJson() => {
    'at': at.millisecondsSinceEpoch,
    'temperature': temperature,
    'humidity': humidity,
  };
}

class Snapshot {
  const Snapshot({
    required this.selection,
    required this.generatedAt,
    required this.buckets,
    required this.temperatureLimit,
    required this.humidityLimit,
    this.latest,
  });

  factory Snapshot.fromJson(Map<String, Object?> map) {
    final zone = Zone.values
        .where((item) => item.name == map['sensor'])
        .firstOrNull;
    final period = Period.values
        .where((item) => item.wire == map['range'])
        .firstOrNull;
    if (zone == null ||
        period == null ||
        field<int>(map, 'bucketMinutes') != period.minutes) {
      throw const FormatException('Invalid selection');
    }
    final generated = instant(map, 'generatedAt');
    final values = field<List<Object?>>(
      map,
      'buckets',
    ).map((item) => Bucket.fromJson(jsonObject(item))).toList();
    final width = Duration(minutes: period.minutes).inMilliseconds;
    final end = (generated.millisecondsSinceEpoch ~/ width + 1) * width;
    if (values.length != period.hours * 60 ~/ period.minutes ||
        values.indexed.any(
          (pair) =>
              pair.$2.at.millisecondsSinceEpoch !=
              end - (values.length - pair.$1) * width,
        )) {
      throw const FormatException('Invalid time windows');
    }
    final limit = jsonObject(map['limits']);
    return Snapshot(
      selection: (zone: zone, period: period),
      generatedAt: generated,
      buckets: values,
      temperatureLimit: Limit.fromJson(jsonObject(limit['temperature'])),
      humidityLimit: Limit.fromJson(jsonObject(limit['humidity'])),
      latest: map['latest'] == null
          ? null
          : Reading.fromJson(jsonObject(map['latest'])),
    );
  }

  final Selection selection;
  final DateTime generatedAt;
  final List<Bucket> buckets;
  final Limit temperatureLimit;
  final Limit humidityLimit;
  final Reading? latest;

  Limit limit(Metric metric) =>
      metric == Metric.temperature ? temperatureLimit : humidityLimit;
  int get gaps => buckets.where((item) => item.count == 0).length;
  int outsideCount(Metric metric) => buckets
      .where((item) => item.metric(metric)?.outside(limit(metric)) ?? false)
      .length;

  bool stale(DateTime now) =>
      latest == null ||
      now.difference(latest!.at) > const Duration(minutes: 20);

  Map<String, Object?> toJson() => {
    'sensor': selection.zone.name,
    'range': selection.period.wire,
    'generatedAt': generatedAt.millisecondsSinceEpoch,
    'bucketMinutes': selection.period.minutes,
    'latest': latest?.toJson(),
    'limits': {
      'temperature': temperatureLimit.toJson(),
      'humidity': humidityLimit.toJson(),
    },
    'buckets': buckets.map((item) => item.toJson()).toList(),
  };
}

typedef PlotPoint = ({int slot, Aggregate values});

List<List<PlotPoint>> plotSegments(List<Bucket> buckets, Metric metric) {
  final segments = <List<PlotPoint>>[];
  var run = <PlotPoint>[];
  for (final (index, bucket) in buckets.indexed) {
    final values = bucket.metric(metric);
    if (values != null) {
      run.add((slot: index, values: values));
    } else if (run.isNotEmpty) {
      segments.add(run);
      run = [];
    }
  }
  if (run.isNotEmpty) segments.add(run);
  return segments;
}

abstract interface class TelemetryRepository {
  bool get demo;
  Future<Result<Snapshot>> load(Selection selection, String? key);
}

typedef PulseSession = ({String? key, Snapshot? snapshot});

abstract interface class PulseStore {
  Future<PulseSession?> restore();
  Future<void> save(PulseSession? session);
}
