import 'dart:convert' show Converter, StringConversionSinkBase;

import './event_record/player_journal_event_record.dart'
    show PlayerJournalEventRecord;

class PlayerJournalEventRecordConversionSink extends StringConversionSinkBase {
  final Sink<PlayerJournalEventRecord> _output;
  PlayerJournalEventRecordConversionSink(this._output);
  @override
  void addSlice(
    final String chunk,
    final int start,
    final int end,
    final bool isLast,
  ) {
    // One bad line (e.g. cut short by a crash of the game) must not end the
    // conversion of a whole journal: it is skipped.
    final record = PlayerJournalEventRecord.tryParse(
      chunk.substring(start, end),
    );
    if (record != null) {
      _output.add(record);
    }
  }

  @override
  void close() {
    _output.close();
  }
}

class PlayerJournalEventRecordDecoder
    extends Converter<String, PlayerJournalEventRecord> {
  @override
  PlayerJournalEventRecord convert(input) =>
      PlayerJournalEventRecord.fromString(input);

  @override
  Sink<String> startChunkedConversion(Sink<PlayerJournalEventRecord> sink) =>
      PlayerJournalEventRecordConversionSink(sink);
}
