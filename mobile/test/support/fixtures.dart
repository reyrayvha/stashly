import 'dart:convert';
import 'dart:io';

import 'package:stashly/api/stashly_api.dart';

/// Data acuan dari backend/tests/fixtures/reference.sql (angka uang sama; tanggal tetap supaya deterministik).
List<Goal> referenceGoals() => [
  for (final j in jsonDecode(
    File('test/fixtures/reference/goals.json').readAsStringSync(),
  ) as List<dynamic>)
    Goal.fromJson(j as Map<String, Object?>),
];

Goal goalWith({
  String name = 'Mobil',
  int target = 1000000,
  int saved = 0,
  int percent = 0,
  int daysLeft = 30,
  String state = 'on_track',
  int daily = 0,
  int weekly = 0,
  String accent = 'yellow',
  String shape = 'triangle',
}) => Goal.fromJson({
  'id': 'g-$name',
  'name': name,
  'target_amount': target,
  'target_date': '2027-01-01',
  'accent': accent,
  'shape': shape,
  'saved': saved,
  'remaining': target - saved > 0 ? target - saved : 0,
  'percent': percent,
  'days_left': daysLeft,
  'simulation': {'state': state, 'daily': daily, 'weekly': weekly},
});
