import 'package:flutter/foundation.dart' show immutable;

/// The kinds of reports of a HID device.
enum HidReportKind { input, output, feature }

/// A field of a report: one value of [size] bits at [offset], counted from
/// the end of the report number (if the device numbers its reports).
@immutable
class HidField {
  const HidField({
    required this.kind,
    required this.reportId,
    required this.usage,
    required this.offset,
    required this.size,
    required this.application,
  });

  final HidReportKind kind;

  /// 0 where the device does not number its reports.
  final int reportId;

  /// Its usage page in the upper 16 bits, the usage in the lower.
  final int usage;
  final int offset, size;

  /// The usage of the application collection it belongs to, as [usage].
  final int application;
}

/// The fields of the reports a HID report [descriptor] describes, padding
/// (constant fields without usage) left out. Only what LampArray devices need: short
/// items, usages, usage ranges, report numbers, sizes and counts.
List<HidField> parseHidDescriptor(final List<int> descriptor) {
  final fields = <HidField>[];
  final offsets = <(HidReportKind, int), int>{};
  final stack = <(int, int, int, int)>[];
  var page = 0, size = 0, count = 0, reportId = 0;
  var application = 0;
  // The application collection each open collection was opened in.
  final collections = <int>[];
  var usages = <int>[];
  int? usageMin;

  int full(final int usage, final int length) =>
      length == 4 ? usage : page << 16 | usage;

  for (var i = 0; i < descriptor.length;) {
    final prefix = descriptor[i];
    if (prefix == 0xfe) {
      // A long item: its size, its tag, then its data.
      if (i + 1 >= descriptor.length) break;
      i += 3 + descriptor[i + 1];
      continue;
    }
    final length = const [0, 1, 2, 4][prefix & 3];
    if (i + 1 + length > descriptor.length) break;
    var data = 0;
    for (var b = 0; b < length; b++) {
      data |= descriptor[i + 1 + b] << (8 * b);
    }
    i += 1 + length;
    final type = prefix >> 2 & 3, tag = prefix >> 4;
    switch (type) {
      case 0: // Main
        switch (tag) {
          case 0x8 || 0x9 || 0xb:
            final kind = switch (tag) {
              0x8 => HidReportKind.input,
              0x9 => HidReportKind.output,
              _ => HidReportKind.feature,
            };
            final key = (kind, reportId);
            var offset = offsets[key] ?? 0;
            // Constant fields without usage are padding; those with one
            // are values the host can only read.
            if (data & 1 == 0 || usages.isNotEmpty) {
              for (var n = 0; n < count; n++) {
                final usage = usages.isEmpty
                    ? 0
                    : usages[n < usages.length ? n : usages.length - 1];
                fields.add(
                  HidField(
                    kind: kind,
                    reportId: reportId,
                    usage: usage,
                    offset: offset + n * size,
                    size: size,
                    application: application,
                  ),
                );
              }
            }
            offset += count * size;
            offsets[key] = offset;
          case 0xa: // Collection
            collections.add(application);
            if (data == 1 && usages.isNotEmpty) application = usages.first;
          case 0xc when collections.isNotEmpty: // End collection
            application = collections.removeLast();
        }
        usages = [];
        usageMin = null;
      case 1: // Global
        switch (tag) {
          case 0x0:
            page = data;
          case 0x7:
            size = data;
          case 0x8:
            reportId = data;
          case 0x9:
            count = data;
          case 0xa:
            stack.add((page, size, count, reportId));
          case 0xb when stack.isNotEmpty:
            (page, size, count, reportId) = stack.removeLast();
        }
      case 2: // Local
        switch (tag) {
          case 0x0:
            usages.add(full(data, length));
          case 0x1:
            usageMin = full(data, length);
          case 0x2 when usageMin != null:
            final max = full(data, length);
            for (var u = usageMin; u <= max && u - usageMin < 1024; u++) {
              usages.add(u);
            }
            usageMin = null;
        }
    }
  }
  return fields;
}

/// Reads [field] from [report], which starts with the report number if
/// [numbered].
int readHidField(
  final List<int> report,
  final HidField field, {
  required final bool numbered,
}) {
  final start = (numbered ? 8 : 0) + field.offset;
  var value = 0;
  for (var bit = 0; bit < field.size; bit++) {
    final at = start + bit;
    final byte = at >> 3;
    if (byte >= report.length) break;
    if (report[byte] >> (at & 7) & 1 == 1) value |= 1 << bit;
  }
  return value;
}

/// Writes [value] into [field] of [report], as [readHidField] reads it.
void writeHidField(
  final List<int> report,
  final HidField field,
  final int value, {
  required final bool numbered,
}) {
  final start = (numbered ? 8 : 0) + field.offset;
  for (var bit = 0; bit < field.size; bit++) {
    final at = start + bit;
    final byte = at >> 3;
    if (byte >= report.length) break;
    if (value >> bit & 1 == 1) {
      report[byte] |= 1 << (at & 7);
    } else {
      report[byte] &= ~(1 << (at & 7)) & 0xff;
    }
  }
}
