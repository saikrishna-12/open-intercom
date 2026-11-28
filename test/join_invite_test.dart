import 'package:flutter_test/flutter_test.dart';
import 'package:open_intercom/models/join_invite.dart';

void main() {
  test('parses JSON QR payload', () {
    const raw = '{"v":1,"app":"openintercom","ip":"192.168.43.1","port":7420,"room":"AB12CD34"}';
    final invite = JoinInvite.tryParse(raw);
    expect(invite, isNotNull);
    expect(invite!.hostIp, '192.168.43.1');
    expect(invite.port, 7420);
    expect(invite.roomId, 'AB12CD34');
  });

  test('parses plain ip:port', () {
    final invite = JoinInvite.tryParse('10.0.0.5:9000');
    expect(invite!.hostIp, '10.0.0.5');
    expect(invite.port, 9000);
  });

  test('round-trips QR payload', () {
    const invite = JoinInvite(
      hostIp: '192.168.1.10',
      port: 7420,
      roomId: 'ROOM1234',
    );
    final parsed = JoinInvite.tryParse(invite.toQrPayload());
    expect(parsed!.hostIp, invite.hostIp);
    expect(parsed.port, invite.port);
    expect(parsed.roomId, invite.roomId);
  });
}
