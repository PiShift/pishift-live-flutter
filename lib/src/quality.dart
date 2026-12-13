import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

/// One WebRTC stats report: its `id`, `type` and values, as getStats() gives them.
typedef StatsEntry = ({String id, String type, Map<String, dynamic> values});

/// One measurement of the connection, as POST /api/v1/quality takes it.
@immutable
class QualitySample {
  const QualitySample({
    required this.at,
    required this.connectionType,
    this.rttMs,
    this.jitterMs,
    this.packetLoss,
    this.bitrateUpKbps,
    this.bitrateDownKbps,
  });

  final DateTime at;

  /// `udp`, `tcp`, `relay` (through TURN) or `unknown`.
  final String connectionType;
  final int? rttMs;
  final int? jitterMs;

  /// Percent, 0–100.
  final double? packetLoss;
  final int? bitrateUpKbps;
  final int? bitrateDownKbps;

  Map<String, dynamic> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'connection_type': connectionType,
    if (rttMs != null) 'rtt_ms': rttMs,
    if (jitterMs != null) 'jitter_ms': jitterMs,
    if (packetLoss != null) 'packet_loss': double.parse(packetLoss!.toStringAsFixed(2)),
    if (bitrateUpKbps != null) 'bitrate_up_kbps': bitrateUpKbps,
    if (bitrateDownKbps != null) 'bitrate_down_kbps': bitrateDownKbps,
  };

  @override
  String toString() => 'QualitySample(${toJson()})';
}

/// Turns getStats() reports into [QualitySample]s. Keeps the previous
/// counters, so loss and bitrates are over the time since the last sample.
class QualityStatsParser {
  final Map<String, _Counters> _previous = {};

  /// [transports] is one list of reports per peer connection
  /// (publisher, subscriber), keyed by a stable name.
  QualitySample parse(Map<String, List<StatsEntry>> transports, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final types = <String>[];
    int? rtt;
    int? jitter;
    double? loss;
    int? up;
    int? down;

    for (final MapEntry(key: name, value: reports) in transports.entries) {
      final byId = {for (final r in reports) r.id: r};
      final pair = _selectedPair(reports, byId);

      if (pair != null) {
        final local = byId[pair.values['localCandidateId']];
        types.add(_connectionType(local));
        final pairRtt = _num(pair.values['currentRoundTripTime']);
        if (pairRtt != null) rtt = _max(rtt, (pairRtt * 1000).round());
      }

      var lost = 0.0, received = 0.0, bytesIn = 0.0, bytesOut = 0.0;
      double? remoteLoss;
      for (final r in reports) {
        switch (r.type) {
          case 'inbound-rtp':
            lost += _num(r.values['packetsLost']) ?? 0;
            received += _num(r.values['packetsReceived']) ?? 0;
            bytesIn += _num(r.values['bytesReceived']) ?? 0;
            final j = _num(r.values['jitter']);
            if (j != null) jitter = _max(jitter, (j * 1000).round());
          case 'outbound-rtp':
            bytesOut += _num(r.values['bytesSent']) ?? 0;
          case 'remote-inbound-rtp':
            final f = _num(r.values['fractionLost']);
            if (f != null) remoteLoss = math.max(remoteLoss ?? 0, f * 100);
            final j = _num(r.values['jitter']);
            if (j != null) jitter = _max(jitter, (j * 1000).round());
            final rr = _num(r.values['roundTripTime']);
            if (rr != null && pair == null) rtt = _max(rtt, (rr * 1000).round());
        }
      }

      final now = _Counters(at, lost, received, bytesIn, bytesOut);
      final before = _previous[name];
      _previous[name] = now;

      if (before != null) {
        final seconds = now.at.difference(before.at).inMilliseconds / 1000;
        final dLost = math.max(0.0, now.lost - before.lost);
        final dReceived = math.max(0.0, now.received - before.received);
        if (dLost + dReceived > 0) loss = math.max(loss ?? 0, dLost / (dLost + dReceived) * 100);
        if (seconds > 0) {
          final inKbps = math.max(0.0, now.bytesIn - before.bytesIn) * 8 / 1000 / seconds;
          final outKbps = math.max(0.0, now.bytesOut - before.bytesOut) * 8 / 1000 / seconds;
          if (now.bytesIn > 0) down = (down ?? 0) + inKbps.round();
          if (now.bytesOut > 0) up = (up ?? 0) + outKbps.round();
        }
      }
      if (remoteLoss != null) loss = math.max(loss ?? 0, remoteLoss);
    }

    final connectionType = types.contains('relay')
        ? 'relay'
        : types.firstWhere((t) => t != 'unknown', orElse: () => 'unknown');

    return QualitySample(
      at: at,
      connectionType: connectionType,
      rttMs: rtt,
      jitterMs: jitter,
      packetLoss: loss == null ? null : math.min(100, loss),
      bitrateUpKbps: up,
      bitrateDownKbps: down,
    );
  }

  void reset() => _previous.clear();

  static StatsEntry? _selectedPair(List<StatsEntry> reports, Map<String, StatsEntry> byId) {
    for (final r in reports) {
      if (r.type == 'transport' && r.values['selectedCandidatePairId'] is String) {
        final pair = byId[r.values['selectedCandidatePairId']];
        if (pair != null) return pair;
      }
    }
    StatsEntry? best;
    for (final r in reports.where((r) => r.type == 'candidate-pair')) {
      final selected =
          r.values['selected'] == true || (r.values['nominated'] == true && r.values['state'] == 'succeeded');
      if (!selected) continue;
      if (best == null || (_num(r.values['bytesReceived']) ?? 0) > (_num(best.values['bytesReceived']) ?? 0)) {
        best = r;
      }
    }
    return best;
  }

  static String _connectionType(StatsEntry? local) {
    if (local == null) return 'unknown';
    if (local.values['candidateType'] == 'relay') return 'relay';
    final protocol = '${local.values['protocol'] ?? ''}'.toLowerCase();
    return protocol == 'udp' || protocol == 'tcp' ? protocol : 'unknown';
  }

  static double? _num(Object? v) => switch (v) {
    num n => n.toDouble(),
    String s => double.tryParse(s),
    _ => null,
  };

  static int _max(int? a, int b) => a == null ? b : math.max(a, b);
}

class _Counters {
  _Counters(this.at, this.lost, this.received, this.bytesIn, this.bytesOut);
  final DateTime at;
  final double lost, received, bytesIn, bytesOut;
}

/// Samples the connection every [sampleInterval] and sends the samples to
/// PiShift Live every [sendInterval], signed with the participant token.
/// Failed sends are kept (up to 30 samples) and retried with the next batch.
class QualityReporter {
  QualityReporter({
    required this.apiUrl,
    required this.token,
    required this.sample,
    required this.reconnects,
    http.Client? client,
    this.sampleInterval = const Duration(seconds: 5),
    this.sendInterval = const Duration(seconds: 10),
    this.onError,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null;

  /// The PiShift Live API, e.g. https://api.live.pishift.co.
  final Uri apiUrl;
  final String token;

  /// Takes one sample; null when there is nothing to measure yet.
  final Future<QualitySample?> Function() sample;

  /// Reconnects so far in this session.
  final int Function() reconnects;
  final Duration sampleInterval;
  final Duration sendInterval;
  final void Function(Object error)? onError;

  static const maxSamples = 30;

  final http.Client _client;
  final bool _ownsClient;
  final List<QualitySample> _buffer = [];
  Timer? _sampleTimer;
  Timer? _sendTimer;
  int _reportedReconnects = 0;
  bool _sending = false;

  @visibleForTesting
  List<QualitySample> get pending => List.unmodifiable(_buffer);

  bool get isRunning => _sampleTimer != null;

  void start() {
    if (isRunning) return;
    _sampleTimer = Timer.periodic(sampleInterval, (_) => _take());
    _sendTimer = Timer.periodic(sendInterval, (_) => flush());
  }

  /// Stops, sending what is left first.
  Future<void> stop() async {
    _sampleTimer?.cancel();
    _sendTimer?.cancel();
    _sampleTimer = null;
    _sendTimer = null;
    await flush();
    if (_ownsClient) _client.close();
  }

  Future<void> _take() async {
    try {
      final s = await sample();
      if (s == null) return;
      _buffer.add(s);
      if (_buffer.length > maxSamples) _buffer.removeRange(0, _buffer.length - maxSamples);
    } catch (e) {
      onError?.call(e);
    }
  }

  /// Sends the buffered samples now. Returns whether they were accepted.
  Future<bool> flush() async {
    final reconnectsNow = reconnects();
    if (_sending || (_buffer.isEmpty && reconnectsNow == _reportedReconnects)) return false;
    if (_buffer.isEmpty) return false; // the API needs at least one sample
    _sending = true;
    final batch = List<QualitySample>.of(_buffer);
    final reconnectDelta = reconnectsNow - _reportedReconnects;

    try {
      final response = await _client
          .post(
            apiUrl.resolve('/api/v1/quality'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'samples': batch.map((s) => s.toJson()).toList(),
              if (reconnectDelta > 0) 'reconnects': reconnectDelta,
            }),
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 202 || response.statusCode == 200) {
        _buffer.removeRange(0, math.min(batch.length, _buffer.length));
        _reportedReconnects = reconnectsNow;
        return true;
      }
      if (response.statusCode == 422 || response.statusCode == 401 || response.statusCode == 403) {
        // Will never be accepted (bad samples, expired token, inactive project): drop them.
        _buffer.removeRange(0, math.min(batch.length, _buffer.length));
      }
      onError?.call(QualityReportException(response.statusCode, response.body));
      return false;
    } catch (e) {
      onError?.call(e);
      return false;
    } finally {
      _sending = false;
    }
  }
}

class QualityReportException implements Exception {
  QualityReportException(this.status, this.body);
  final int status;
  final String body;

  @override
  String toString() => 'Quality report refused: HTTP $status $body';
}
