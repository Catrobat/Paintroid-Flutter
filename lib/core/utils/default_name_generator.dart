RegExp _buildNumberedNamePattern(String prefix) {
  final escapedPrefix = RegExp.escape(prefix);
  return RegExp('^$escapedPrefix([1-9]\\d*)\$', caseSensitive: false);
}

int? _parseSuffixWithPattern(RegExp pattern, String rawName) {
  final match = pattern.firstMatch(rawName.trim());
  if (match == null) return null;
  return int.tryParse(match.group(1)!);
}

String? normalizeNumberedName({
  required String prefix,
  required String rawName,
}) {
  final pattern = _buildNumberedNamePattern(prefix);
  final suffix = _parseSuffixWithPattern(pattern, rawName);
  if (suffix == null) return null;
  return '${prefix.toLowerCase()}$suffix';
}

Set<int> collectUsedNumbers({
  required String prefix,
  required Iterable<String> existingNames,
}) {
  final pattern = _buildNumberedNamePattern(prefix);
  final usedNumbers = <int>{};
  for (final raw in existingNames) {
    final number = _parseSuffixWithPattern(pattern, raw);
    if (number != null) {
      usedNumbers.add(number);
    }
  }
  return usedNumbers;
}

String generateNextAvailableName({
  required String prefix,
  required Iterable<String> existingNames,
}) {
  final usedNumbers = collectUsedNumbers(
    prefix: prefix,
    existingNames: existingNames,
  );

  var next = 1;
  while (usedNumbers.contains(next)) {
    next++;
  }
  return '$prefix$next';
}
