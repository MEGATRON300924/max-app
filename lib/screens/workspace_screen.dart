import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../services/auth_service.dart';
import '../services/max_api.dart';

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({
    super.key,
    required this.section,
    this.images = const [],
    this.imageUrls = const [],
  });

  final String section;
  final List<Uint8List> images;
  final List<String> imageUrls;

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  final MaxApi _api = MaxApi();

  bool _loading = true;
  String? _error;
  String? _connectorMessage;
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _homes = [];
  final Map<String, List<Map<String, dynamic>>> _members = {};

  static const List<_Provider> _providers = [
    _Provider(
      id: 'github',
      name: 'GitHub',
      description: 'Repositories and development workflows',
    ),
    _Provider(
      id: 'google',
      name: 'Google',
      description: 'Calendar, Drive, Gmail and other Google services',
    ),
    _Provider(
      id: 'youtube_music',
      name: 'YouTube Music',
      description: 'Music and playlists',
    ),
    _Provider(
      id: 'discord',
      name: 'Discord',
      description: 'Communities and messages',
    ),
    _Provider(
      id: 'microsoft',
      name: 'Microsoft',
      description: 'Microsoft 365 services',
    ),
    _Provider(
      id: 'spotify',
      name: 'Spotify',
      description: 'Music and listening activity',
    ),
    _Provider(
      id: 'x',
      name: 'X',
      description: 'Posts and account activity',
    ),
    _Provider(
      id: 'instagram',
      name: 'Instagram',
      description: 'Instagram account connection',
    ),
    _Provider(
      id: 'tiktok',
      name: 'TikTok',
      description: 'TikTok account connection',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _connectorMessage = null;
    });

    try {
      switch (widget.section) {
        case 'memory':
          _items = await _api.memories();
          break;
        case 'tools':
          await _loadConnectedAccounts();
          break;
        case 'home':
          await _loadHomes();
          break;
        default:
          break;
      }
    } catch (error) {
      _error = error.toString();
    }

    if (mounted) {
      setState(() => _loading = false);
    }
  }

  Future<void> _loadConnectedAccounts() async {
    if (!AppConfig.scopes.contains('connected-apps:read')) {
      _connectorMessage =
          'This Android OAuth client has not been granted connected-apps:read.';
      _items = [];
      return;
    }

    try {
      _items = await _api.connectedAccounts();
    } catch (error) {
      _connectorMessage = error.toString();
      _items = [];
    }
  }

  Future<void> _loadHomes() async {
    final response = await _api.homeRequest('/api/v1/homes');
    _homes = _extractMapList(response, 'homes');

    _members.clear();
    for (final home in _homes) {
      final id = (home['id'] ?? home['homeId'] ?? '').toString();
      if (id.isEmpty) continue;

      try {
        final response =
            await _api.homeRequest('/api/v1/homes/$id/members');
        _members[id] = _extractMapList(response, 'members');
      } catch (_) {
        _members[id] = [];
      }
    }
  }

  List<Map<String, dynamic>> _extractMapList(
    dynamic response,
    String key,
  ) {
    dynamic value = response;
    if (response is Map) {
      value = response[key];
      if (value == null && response['data'] is Map) {
        value = (response['data'] as Map)[key];
      }
    }

    if (value is! List) return [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  String _normaliseProviderId(Map<String, dynamic> account) {
    final raw = account['provider'] ??
        account['providerId'] ??
        account['service'] ??
        account['name'] ??
        '';
    return raw
        .toString()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  Future<void> _openConnectionManager() async {
    final opened = await launchUrl(
      Uri.parse('https://chat.max-ai.name.ng'),
      mode: LaunchMode.externalApplication,
    );

    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open MAX Chat.')),
      );
    }
  }

  Future<void> _openHome() async {
    final opened = await launchUrl(
      Uri.parse('https://home.max-ai.name.ng'),
      mode: LaunchMode.externalApplication,
    );

    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open MAX Home.')),
      );
    }
  }

  @override
  void dispose() {
    _api.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.section) {
      'tools' => 'Tools & Connectors',
      'home' => 'MAX Home',
      'memory' => 'Memory',
      'beta-tools' => 'Beta Tester Tools',
      _ => 'Images',
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            onPressed: _load,
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : switch (widget.section) {
                  'home' => _homeView(),
                  'tools' => _toolsView(),
                  'images' => _imageView(),
                  'beta-tools' => _betaView(),
                  _ => _memoryView(),
                },
    );
  }

  Widget _toolsView() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Connected services are shared with your MAX Account. A linked '
          'record confirms the account was authorised; it does not yet prove '
          'that the provider still accepts its refresh token.',
          style: TextStyle(color: Colors.white54, height: 1.45),
        ),
        if (_connectorMessage != null) ...[
          const SizedBox(height: 12),
          _notice(
            'This Android OAuth client cannot read connected-service status '
            'yet. MAX Auth must grant connected-apps:read.\n\n'
            '$_connectorMessage',
          ),
        ],
        const SizedBox(height: 14),
        ..._providers.map(_providerTile),
        const SizedBox(height: 8),
        const Text(
          'MAX Auth currently reports stored links, not a live provider '
          'health check. An expired access token should refresh automatically; '
          'reconnect should only be needed when the provider has revoked or '
          'invalidated the refresh grant. Native connect and disconnect '
          'actions are not yet exposed to this Android client.',
          style: TextStyle(
            color: Colors.white38,
            fontSize: 11,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _providerTile(_Provider provider) {
    final providerKey =
        provider.id.replaceAll(RegExp(r'[^a-z0-9]'), '');
    final matchingAccounts = _items
        .where((account) => _normaliseProviderId(account) == providerKey)
        .toList();
    final account = matchingAccounts.isEmpty ? null : matchingAccounts.first;

    final status = account?['status']?.toString().toLowerCase() ??
        (account?['connected'] == true ? 'connected' : 'unknown');
    final needsReauth = status == 'reauth_required';
    final isConnected = status == 'connected';

    final statusLabel = _connectorMessage != null
        ? 'Status unavailable'
        : needsReauth
            ? 'Reconnect required'
            : isConnected
                ? 'Linked'
                : 'Not connected';
    final statusColor = needsReauth
        ? const Color(0xFFFBBF24)
        : isConnected
            ? const Color(0xFF86EFAC)
            : Colors.white38;

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF151519),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF2B2B32)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  provider.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  provider.description,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                statusLabel,
                style: TextStyle(fontSize: 11, color: statusColor),
              ),
              if (needsReauth) ...[
                const SizedBox(height: 4),
                Text(
                  account?['statusReason'] == 'refresh_token_missing'
                      ? 'Refresh permission is missing.'
                      : 'Provider authorisation is no longer valid.',
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    color: Colors.white38,
                    fontSize: 10,
                  ),
                ),
              ],
              const SizedBox(height: 7),
              OutlinedButton(
                onPressed: _openConnectionManager,
                child: const Text('Manage in MAX Chat'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _notice(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF17171B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF34343C)),
      ),
      child: Text(
        message,
        style: const TextStyle(
          color: Colors.white60,
          fontSize: 12,
          height: 1.45,
        ),
      ),
    );
  }

  Widget _imageView() {
    final total = widget.images.length + widget.imageUrls.length;
    if (total == 0) {
      return const Center(
        child: Text(
          'No images in this conversation yet.',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(14),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: total,
      itemBuilder: (context, index) {
        final image = index < widget.images.length
            ? Image.memory(widget.images[index], fit: BoxFit.cover)
            : Image.network(
                widget.imageUrls[index - widget.images.length],
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: Colors.white10,
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white38,
                  ),
                ),
              );

        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: image,
        );
      },
    );
  }

  Widget _memoryView() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'These memories are read from your MAX Account. This Android client '
          'currently has memory:read access only; adding or forgetting cloud '
          'memories requires memory:write.',
          style: TextStyle(
            color: Colors.white54,
            fontSize: 12,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _openConnectionManager,
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('Manage memory in MAX Chat'),
          ),
        ),
        const SizedBox(height: 8),
        if (_items.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 20),
            child: Text(
              'No saved memories were returned by MAX.',
              style: TextStyle(color: Colors.white54),
            ),
          )
        else
          ..._items.map((item) {
            final value =
                item['content'] ?? item['value'] ?? item['name'] ?? 'MAX memory';
            final type = item['type'] ?? item['category'] ?? 'Memory';

            return Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.memory,
                    color: Color(0xFF60A5FA),
                  ),
                  title: Text(value.toString()),
                  subtitle: Text(
                    type.toString(),
                    style: const TextStyle(color: Colors.white38),
                  ),
                ),
                const Divider(color: Color(0xFF29292F)),
              ],
            );
          }),
      ],
    );
  }

  Widget _betaView() {
    if (MaxAuthService.instance.user?.betaTesterApproved != true) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Beta Tester Tools are available only after your MAX beta tester '
            'application has been approved.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54),
          ),
        ),
      );
    }

    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.science_outlined,
              size: 48,
              color: Color(0xFF60A5FA),
            ),
            SizedBox(height: 14),
            Text(
              'You have beta access',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 8),
            Text(
              'Experimental previews will appear here when they are assigned '
              'to your MAX Account.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white54, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _homeView() {
    if (_homes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.home_outlined,
                size: 52,
                color: Color(0xFF60A5FA),
              ),
              const SizedBox(height: 14),
              const Text(
                'No MAX Home found',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Create a home in MAX Home to see your household and family '
                'members here.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, height: 1.45),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _openHome,
                child: const Text('Open MAX Home'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: _homes.map(_homeCard).toList(),
    );
  }

  Widget _homeCard(Map<String, dynamic> home) {
    final id = (home['id'] ?? home['homeId'] ?? '').toString();
    final members = _members[id] ?? [];
    final name = home['name'] ?? home['homeName'] ?? 'MAX Home';
    final address = home['address'] ?? home['location'] ?? 'Your household';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF151519),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF2B2B32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.home_rounded,
                color: Color(0xFF60A5FA),
                size: 26,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.toString(),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      address.toString(),
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'FAMILY MEMBERS',
            style: TextStyle(
              fontSize: 10,
              letterSpacing: 1.1,
              color: Colors.white38,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          if (members.isEmpty)
            const Text(
              'No family members were returned.',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            )
          else
            ...members.map(_memberTile),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _openHome,
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('Open MAX Home'),
          ),
        ],
      ),
    );
  }

  Widget _memberTile(Map<String, dynamic> member) {
    final name = member['displayName'] ??
        member['name'] ??
        member['username'] ??
        'Family member';
    final role = member['role'] ?? member['relationship'] ?? 'Member';

    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: const CircleAvatar(
        radius: 15,
        child: Icon(Icons.person, size: 16),
      ),
      title: Text(name.toString()),
      subtitle: Text(
        role.toString(),
        style: const TextStyle(color: Colors.white38, fontSize: 11),
      ),
    );
  }
}

class _Provider {
  const _Provider({
    required this.id,
    required this.name,
    required this.description,
  });

  final String id;
  final String name;
  final String description;
}
