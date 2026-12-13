import 'package:flutter_test/flutter_test.dart';
import 'package:pishift_live/pishift_live.dart';

StatsEntry r(String id, String type, Map<String, dynamic> values) => (id: id, type: type, values: values);

List<StatsEntry> transport({
  String candidateType = 'host',
  String protocol = 'udp',
  double rtt = 0.042,
  int packetsLost = 0,
  int packetsReceived = 0,
  int bytesReceived = 0,
  int bytesSent = 0,
  double? jitter,
  bool useTransportReport = true,
}) => [
  if (useTransportReport) r('T1', 'transport', {'selectedCandidatePairId': 'CP1'}),
  r('CP0', 'candidate-pair', {'localCandidateId': 'L0', 'state': 'failed', 'currentRoundTripTime': 9.9}),
  r('CP1', 'candidate-pair', {
    'localCandidateId': 'L1',
    'state': 'succeeded',
    'nominated': true,
    'currentRoundTripTime': rtt,
    'bytesReceived': 100,
  }),
  r('L0', 'local-candidate', {'candidateType': 'relay', 'protocol': 'udp'}),
  r('L1', 'local-candidate', {'candidateType': candidateType, 'protocol': protocol}),
  r('IN', 'inbound-rtp', {
    'packetsLost': packetsLost,
    'packetsReceived': packetsReceived,
    'bytesReceived': bytesReceived,
    'jitter': ?jitter,
  }),
  r('OUT', 'outbound-rtp', {'bytesSent': bytesSent}),
];

void main() {
  final t0 = DateTime.utc(2026, 12, 13, 12);

  test('reads RTT and a direct UDP connection from the selected pair', () {
    final s = QualityStatsParser().parse({'down': transport(jitter: 0.012)}, now: t0);

    expect(s.connectionType, 'udp');
    expect(s.rttMs, 42);
    expect(s.jitterMs, 12);
    expect(s.packetLoss, isNull, reason: 'loss needs two samples');
    expect(s.bitrateDownKbps, isNull);
  });

  test('finds the pair without a transport report (nominated and succeeded)', () {
    final s = QualityStatsParser().parse({'down': transport(useTransportReport: false, protocol: 'tcp')}, now: t0);

    expect(s.connectionType, 'tcp');
    expect(s.rttMs, 42);
  });

  test('a relay candidate means the connection goes through TURN', () {
    final s = QualityStatsParser().parse({
      'up': transport(),
      'down': transport(candidateType: 'relay', protocol: 'tcp'),
    }, now: t0);

    expect(s.connectionType, 'relay');
  });

  test('loss and bitrates are over the time since the last sample', () {
    final parser = QualityStatsParser();
    parser.parse({
      'down': transport(packetsLost: 10, packetsReceived: 1000, bytesReceived: 100000, bytesSent: 50000),
    }, now: t0);

    final s = parser.parse({
      'down': transport(packetsLost: 30, packetsReceived: 1980, bytesReceived: 725000, bytesSent: 175000),
    }, now: t0.add(const Duration(seconds: 5)));

    expect(s.packetLoss, closeTo(20 / 1000 * 100, 0.001)); // 20 lost, 980 received
    expect(s.bitrateDownKbps, 1000); // 625 000 bytes in 5 s
    expect(s.bitrateUpKbps, 200); // 125 000 bytes in 5 s
  });

  test('takes the worst RTT across connections and adds bitrates up', () {
    final parser = QualityStatsParser();
    parser.parse({'a': transport(bytesReceived: 0), 'b': transport(bytesReceived: 0)}, now: t0);
    final s = parser.parse({
      'a': transport(rtt: 0.030, bytesReceived: 62500),
      'b': transport(rtt: 0.090, bytesReceived: 62500),
    }, now: t0.add(const Duration(seconds: 1)));

    expect(s.rttMs, 90);
    expect(s.bitrateDownKbps, 1000);
  });

  test('uses remote-inbound loss when there is no inbound stream', () {
    final s = QualityStatsParser().parse({
      'up': [
        r('RI', 'remote-inbound-rtp', {'fractionLost': 0.05, 'roundTripTime': 0.08, 'jitter': 0.004}),
      ],
    }, now: t0);

    expect(s.connectionType, 'unknown');
    expect(s.packetLoss, closeTo(5, 0.001));
    expect(s.rttMs, 80);
    expect(s.jitterMs, 4);
  });

  test('counters going backwards (a restarted track) never give negative values', () {
    final parser = QualityStatsParser();
    parser.parse({'down': transport(packetsLost: 50, packetsReceived: 5000, bytesReceived: 900000)}, now: t0);
    final s = parser.parse({
      'down': transport(packetsLost: 0, packetsReceived: 10, bytesReceived: 1000),
    }, now: t0.add(const Duration(seconds: 5)));

    expect(s.packetLoss, anyOf(isNull, 0));
    expect(s.bitrateDownKbps, 0);
  });

  test('serializes as the API expects', () {
    final s = QualitySample(
      at: DateTime.utc(2026, 12, 13, 12),
      connectionType: 'relay',
      rttMs: 40,
      packetLoss: 1.23456,
    );

    expect(s.toJson(), {
      'at': '2026-12-13T12:00:00.000Z',
      'connection_type': 'relay',
      'rtt_ms': 40,
      'packet_loss': 1.23,
    });
  });
}
