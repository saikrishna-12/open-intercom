import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/join_invite.dart';
import '../services/network_service.dart';
import '../services/signaling_client.dart';
import '../services/signaling_server.dart';
import 'help_screen.dart';
import 'mic_calibration_screen.dart';
import 'room_screen.dart';
import 'scan_qr_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _nameController = TextEditingController(text: 'User');
  final _hostIpController = TextEditingController();
  final _network = NetworkService();
  bool _busy = false;
  bool _joining = false;
  String? _localIp;
  SignalingClient? _pendingClient;

  @override
  void initState() {
    super.initState();
    _refreshIp();
  }

  Future<void> _refreshIp() async {
    final ip = await _network.localIpv4();
    if (!mounted) return;
    setState(() => _localIp = ip);
  }

  String get _displayName {
    final name = _nameController.text.trim();
    return name.isEmpty ? 'User' : name;
  }

  Future<bool> _ensureMicPermission() async {
    final status = await Permission.microphone.request();
    if (status.isGranted) return true;
    _showError('Microphone permission is required for intercom audio.');
    return false;
  }

  Future<void> _createRoom() async {
    if (!await _ensureMicPermission()) return;
    setState(() => _busy = true);
    try {
      await _refreshIp();
      final ip = _localIp;
      if (ip == null) {
        _showError(
          'No Wi-Fi IP found. Connect this phone to your hotspot, then try again.',
        );
        return;
      }

      final server = SignalingServer(hostName: _displayName, hostIp: ip);
      await server.start();
      if (!mounted) {
        await server.stop();
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => RoomScreen.host(server: server)),
      );
    } catch (e) {
      _showError('Could not start room: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _joinFromInvite(JoinInvite invite) async {
    if (_joining) return;
    if (!await _ensureMicPermission()) return;

    final client = SignalingClient(
      displayName: _displayName,
      hostIp: invite.hostIp,
      port: invite.port,
    );
    setState(() {
      _busy = true;
      _joining = true;
      _pendingClient = client;
    });

    try {
      await client.connect();
      if (!mounted) {
        await client.disconnect();
        return;
      }
      setState(() {
        _joining = false;
        _pendingClient = null;
      });
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => RoomScreen.guest(client: client)),
      );
    } catch (e) {
      final cancelled = e.toString().contains('Join cancelled');
      await client.disconnect();
      if (!cancelled) {
        _showError(
          'Could not join. Check both phones are on the same Wi-Fi/hotspot and the invite is correct.\n\n$e',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _joining = false;
          _pendingClient = null;
        });
      }
    }
  }

  Future<void> _cancelJoin() async {
    final client = _pendingClient;
    if (client == null) return;
    await client.cancelConnect();
    if (mounted) {
      setState(() {
        _busy = false;
        _joining = false;
        _pendingClient = null;
      });
    }
  }

  Future<void> _joinByIp() async {
    final raw = _hostIpController.text.trim();
    final invite = JoinInvite.tryParse(raw) ??
        (raw.isEmpty ? null : JoinInvite(hostIp: raw));
    if (invite == null) {
      _showError('Enter the host phone IP address.');
      return;
    }
    await _joinFromInvite(invite);
  }

  Future<void> _scanQr() async {
    final invite = await Navigator.of(context).push<JoinInvite>(
      MaterialPageRoute(builder: (_) => const ScanQrScreen()),
    );
    if (invite == null || !mounted) return;
    _hostIpController.text = invite.hostIp;
    await _joinFromInvite(invite);
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _hostIpController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('OpenIntercom'),
        actions: [
          IconButton(
            tooltip: 'Mic calibration',
            onPressed: _busy
                ? null
                : () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const MicCalibrationScreen(),
                      ),
                    );
                  },
            icon: const Icon(Icons.graphic_eq),
          ),
          IconButton(
            tooltip: 'Help',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const HelpScreen()),
              );
            },
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          children: [
            Text(
              'Create a room on one phone, then join from others on the same Wi-Fi for live voice.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.graphic_eq, size: 18),
                  label: const Text('Mic calibration'),
                  onPressed: _busy
                      ? null
                      : () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const MicCalibrationScreen(),
                            ),
                          );
                        },
                ),
                ActionChip(
                  avatar: const Icon(Icons.help_outline, size: 18),
                  label: const Text('Help & voice commands'),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const HelpScreen()),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Your name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.wifi),
                title: const Text('This phone Wi-Fi IP'),
                subtitle: Text(_localIp ?? 'Not detected'),
                trailing: IconButton(
                  tooltip: 'Refresh',
                  onPressed: _busy ? null : _refreshIp,
                  icon: const Icon(Icons.refresh),
                ),
              ),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: _busy ? null : _createRoom,
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('Create room (become host)'),
            ),
            const SizedBox(height: 32),
            Text('Join existing room', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : _scanQr,
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Scan QR to join'),
            ),
            const SizedBox(height: 16),
            Text(
              'Or enter host IP manually',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _hostIpController,
                    keyboardType: TextInputType.url,
                    enabled: !_joining,
                    decoration: const InputDecoration(
                      labelText: 'Host IP address',
                      hintText: 'e.g. 192.168.43.1',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                if (_joining) ...[
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: TextButton(
                      onPressed: _cancelJoin,
                      child: const Text('Cancel'),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : _joinByIp,
              icon: const Icon(Icons.login),
              label: Text(_joining ? 'Joining…' : 'Join with IP'),
            ),
            if (_busy) ...[
              const SizedBox(height: 24),
              const Center(child: CircularProgressIndicator()),
            ],
          ],
        ),
      ),
    );
  }
}
