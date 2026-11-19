import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../services/auth_service.dart';
import '../services/max_api.dart';
import '../services/preferences_service.dart';
import 'workspace_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final MaxApi _api = MaxApi();

  final TextEditingController _displayName = TextEditingController();
  final TextEditingController _avatarUrl = TextEditingController();
  final TextEditingController _country = TextEditingController();
  final TextEditingController _language = TextEditingController();
  final TextEditingController _timezone = TextEditingController();
  final TextEditingController _interests = TextEditingController();
  final TextEditingController _languages = TextEditingController();
  final TextEditingController _connectedServices = TextEditingController();
  final TextEditingController _preferencesJson = TextEditingController();

  bool _responses = false;
  bool _input = true;
  bool _history = true;
  bool _beta = false;
  bool _reduceMotion = false;
  bool _loading = true;
  bool _productUpdates = false;
  bool _securityAlerts = true;

  String _voice = 'voice2';
  String _voiceLanguage = 'auto';
  String _density = 'comfortable';
  String? _profileError;
  String? _aiProfileError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final values = await Future.wait([
        MaxPreferences.getBool('voiceResponses', fallback: false),
        MaxPreferences.getBool('voiceInput', fallback: true),
        MaxPreferences.getBool('conversationHistory', fallback: true),
        MaxPreferences.getBool('betaFeatures', fallback: false),
        MaxPreferences.getBool('reduceMotion', fallback: false),
        MaxPreferences.getString('voiceName', fallback: 'voice2'),
        MaxPreferences.getString('voiceLanguage', fallback: 'auto'),
        MaxPreferences.getString('density', fallback: 'comfortable'),
        MaxPreferences.getBool('productUpdates', fallback: false),
        MaxPreferences.getBool('securityAlerts', fallback: true),
      ]);

      _responses = values[0] as bool;
      _input = values[1] as bool;
      _history = values[2] as bool;
      _beta = values[3] as bool;
      _reduceMotion = values[4] as bool;
      _voice = values[5] as String;
      _voiceLanguage = values[6] as String;
      _density = values[7] as String;
      _productUpdates = values[8] as bool;
      _securityAlerts = values[9] as bool;

      await MaxUiPreferences.load();
      await _loadAccountProfiles();
    } catch (error) {
      _profileError = error.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadAccountProfiles() async {
    final user = MaxAuthService.instance.user;
    _displayName.text = user?.name ?? '';
    _avatarUrl.text = user?.picture ?? '';

    try {
      final profile = await _api.profile();
      final raw = profile['user'] ?? profile['profile'] ?? profile;
      if (raw is Map) {
        _displayName.text =
            (raw['displayName'] ?? raw['name'] ?? _displayName.text).toString();
        _avatarUrl.text = (raw['avatarUrl'] ??
                raw['avatar_url'] ??
                raw['picture'] ??
                _avatarUrl.text)
            .toString();
        _country.text = (raw['country'] ?? '').toString();
        _language.text = (raw['language'] ?? '').toString();
        _timezone.text = (raw['timezone'] ?? '').toString();
      }
      _profileError = null;
    } catch (error) {
      _profileError = 'MAX Auth profile could not be loaded: $error';
    }

    try {
      final response = await _api.aiProfile();
      final raw = response['aiProfile'] ?? response['profile'] ?? response;
      if (raw is Map) {
        _interests.text = _joinValues(raw['interests']);
        _languages.text = _joinValues(raw['languages']);
        _connectedServices.text = _joinValues(raw['connectedServices']);
        final preferences = raw['preferences'];
        _preferencesJson.text = preferences is Map
            ? const JsonEncoder.withIndent('  ').convert(preferences)
            : '{}';
      }
      _aiProfileError = null;
    } catch (error) {
      _aiProfileError = 'MAX AI personalisation could not be loaded: $error';
    }
  }

  String _joinValues(dynamic value) {
    if (value is List) return value.map((item) => item.toString()).join(', ');
    if (value is String) return value;
    return '';
  }

  Future<void> _savePreference(String key, Object value) async {
    try {
      if (key == 'density' && value is String) {
        await MaxUiPreferences.setDensity(value);
      } else if (key == 'reduceMotion' && value is bool) {
        await MaxUiPreferences.setReduceMotion(value);
      } else {
        await MaxPreferences.set(key, value);
      }
    } catch (error) {
      _showMessage('Could not save this setting: $error');
    }
  }

  Future<void> _openMaxChat() async {
    final opened = await launchUrl(
      Uri.parse('https://chat.max-ai.name.ng'),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) _showMessage('Could not open MAX Chat.');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _section(String title, String subtitle, List<Widget> children) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF141418),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF29292F)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _readOnlyField(String label, TextEditingController controller) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        readOnly: true,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          suffixIcon: const Icon(Icons.lock_outline, size: 16),
        ),
      ),
    );
  }

  Widget _notice(String? message) {
    if (message == null || message.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        message,
        style: const TextStyle(color: Colors.white60, fontSize: 12),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = MaxAuthService.instance.user;
    final avatar = user?.picture;
    final avatarUri = avatar == null ? null : Uri.tryParse(avatar);
    final ImageProvider<Object>? avatarImage =
        avatarUri != null && ['http', 'https'].contains(avatarUri.scheme)
            ? NetworkImage(avatar!)
            : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _section(
                  'Account',
                  'Your MAX identity and profile are read from MAX Auth.',
                  [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: const Color(0xFF2563EB),
                        backgroundImage: avatarImage,
                        child: avatarImage == null
                            ? const Icon(Icons.person_outline)
                            : null,
                      ),
                      title: Text(user?.name ?? 'MAX Account'),
                      subtitle: Text(
                        user?.email ?? 'Signed in with MAX Auth',
                        style: const TextStyle(color: Colors.white54),
                      ),
                    ),
                    _readOnlyField('Display name', _displayName),
                    _readOnlyField('Avatar URL', _avatarUrl),
                    Row(
                      children: [
                        Expanded(child: _readOnlyField('Country', _country)),
                        const SizedBox(width: 10),
                        Expanded(child: _readOnlyField('Language', _language)),
                      ],
                    ),
                    _readOnlyField('Time zone', _timezone),
                    _notice(_profileError),
                    const Text(
                      'Profile editing is not enabled for this native OAuth client yet. MAX Auth currently reserves profile:write for its existing official webchat client.',
                      style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.4),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _openMaxChat,
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: const Text('Edit profile in MAX Chat'),
                      ),
                    ),
                  ],
                ),
                _section(
                  'Subscriptions',
                  'Your plan is managed by MAX subscription services.',
                  const [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.workspace_premium_outlined),
                      title: Text('Subscription status unavailable'),
                      subtitle: Text(
                        'MAX subscription and billing details are not yet exposed to this native client. No plan is assumed.',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                _section(
                  'Connected Apps',
                  'Manage services linked to your MAX Account.',
                  [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.link_outlined, color: Color(0xFF60A5FA)),
                      title: const Text('Connected Apps & integrations'),
                      subtitle: const Text(
                        'View linked services and their available connection controls.',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const WorkspaceScreen(section: 'tools'),
                        ),
                      ),
                    ),
                  ],
                ),
                _section(
                  'Personalisation',
                  'Your MAX AI profile is read from MAX Auth.',
                  [
                    _readOnlyField('Interests', _interests),
                    _readOnlyField('Preferred languages', _languages),
                    _readOnlyField('Connected MAX services', _connectedServices),
                    TextField(
                      controller: _preferencesJson,
                      readOnly: true,
                      minLines: 3,
                      maxLines: 7,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                      decoration: const InputDecoration(
                        labelText: 'Additional preferences (JSON)',
                        alignLabelWithHint: true,
                        suffixIcon: Icon(Icons.lock_outline, size: 16),
                      ),
                    ),
                    _notice(_aiProfileError),
                    const Text(
                      'Cloud personalisation editing requires the profile:write permission, which is not currently granted to this app client.',
                      style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.4),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _openMaxChat,
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: const Text('Manage personalisation in MAX Chat'),
                      ),
                    ),
                    const Divider(height: 24, color: Color(0xFF29292F)),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Conversation history'),
                      subtitle: const Text('Save chats to your MAX Account'),
                      value: _history,
                      onChanged: (value) {
                        setState(() => _history = value);
                        _savePreference('conversationHistory', value);
                      },
                    ),
                    if (user?.betaTesterApproved == true)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Show beta features'),
                        subtitle: const Text('Show experimental workspace tools'),
                        value: _beta,
                        onChanged: (value) {
                          setState(() => _beta = value);
                          _savePreference('betaFeatures', value);
                        },
                      ),
                  ],
                ),
                _section(
                  'Appearance',
                  'Personalise the interface on this device.',
                  [
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Theme'),
                      subtitle: Text(
                        'Dark · MAX default',
                        style: TextStyle(color: Colors.white54),
                      ),
                      trailing: Icon(Icons.dark_mode_outlined, color: Colors.white54),
                    ),
                    DropdownButtonFormField<String>(
                      value: _density,
                      decoration: const InputDecoration(labelText: 'Layout density'),
                      items: const [
                        DropdownMenuItem(
                          value: 'comfortable',
                          child: Text('Comfortable'),
                        ),
                        DropdownMenuItem(
                          value: 'compact',
                          child: Text('Compact'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _density = value);
                        _savePreference('density', value);
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Reduce motion'),
                      subtitle: const Text('Minimise interface animations'),
                      value: _reduceMotion,
                      onChanged: (value) {
                        setState(() => _reduceMotion = value);
                        _savePreference('reduceMotion', value);
                      },
                    ),
                  ],
                ),
                _section(
                  'Voice',
                  'Configure speech input and spoken MAX responses.',
                  [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Speak MAX responses'),
                      subtitle: const Text('Use the connected ElevenLabs service'),
                      value: _responses,
                      onChanged: (value) {
                        setState(() => _responses = value);
                        _savePreference('voiceResponses', value);
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Voice input'),
                      subtitle: const Text('Allow speech-to-text from your microphone'),
                      value: _input,
                      onChanged: (value) {
                        setState(() => _input = value);
                        _savePreference('voiceInput', value);
                      },
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'MAX voice',
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    RadioListTile<String>(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Voice 1'),
                      value: 'voice1',
                      groupValue: _voice,
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _voice = value);
                        _savePreference('voiceName', value);
                      },
                    ),
                    RadioListTile<String>(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Voice 2'),
                      value: 'voice2',
                      groupValue: _voice,
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _voice = value);
                        _savePreference('voiceName', value);
                      },
                    ),
                    DropdownButtonFormField<String>(
                      value: _voiceLanguage,
                      decoration: const InputDecoration(
                        labelText: 'Voice input language',
                      ),
                      items: const [
                        DropdownMenuItem(value: 'auto', child: Text('Automatic')),
                        DropdownMenuItem(value: 'en-US', child: Text('English (US)')),
                        DropdownMenuItem(value: 'en-GB', child: Text('English (UK)')),
                        DropdownMenuItem(value: 'yo-NG', child: Text('Yorùbá')),
                        DropdownMenuItem(value: 'ha-NG', child: Text('Hausa')),
                        DropdownMenuItem(value: 'ig-NG', child: Text('Igbo')),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _voiceLanguage = value);
                        _savePreference('voiceLanguage', value);
                      },
                    ),
                  ],
                ),
                _section(
                  'Notifications',
                  'Choose account alert preferences saved on this device.',
                  [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Product updates'),
                      subtitle: const Text('Remember this preference on this device'),
                      value: _productUpdates,
                      onChanged: (value) {
                        setState(() => _productUpdates = value);
                        _savePreference('productUpdates', value);
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Security alerts'),
                      subtitle: const Text('Remember this preference on this device'),
                      value: _securityAlerts,
                      onChanged: (value) {
                        setState(() => _securityAlerts = value);
                        _savePreference('securityAlerts', value);
                      },
                    ),
                    const Text(
                      'Push delivery is not connected in this Android build. These controls store preferences only.',
                      style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.4),
                    ),
                  ],
                ),
                _section(
                  'Memory & privacy',
                  'Review saved MAX memories and decide what should remain.',
                  [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.memory_outlined),
                      title: const Text('Manage MAX Memory'),
                      subtitle: const Text(
                        'Review saved details associated with your MAX Account.',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const WorkspaceScreen(section: 'memory'),
                        ),
                      ),
                    ),
                  ],
                ),
                _section(
                  'About & support',
                  'MAX AI is part of The MAX AI Ecosystem.',
                  [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.info_outline),
                      title: const Text('About MAX AI'),
                      onTap: () => launchUrl(
                        Uri.parse('https://max-ai.name.ng/news/introduction-to-the-max-ai-ecosystem.html'),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.support_agent_outlined),
                      title: const Text('Contact support'),
                      subtitle: const Text('info@max-ai.name.ng'),
                      onTap: () => launchUrl(
                        Uri.parse('mailto:info@max-ai.name.ng?subject=Max%20AI%20Support'),
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.developer_mode_outlined),
                      title: const Text('Developer portal'),
                      onTap: () => launchUrl(
                        Uri.parse('https://developers.max-ai.name.ng'),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                    Text(
                      'Application: ${AppConfig.appName}',
                      style: const TextStyle(color: Colors.white30, fontSize: 11),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  @override
  void dispose() {
    _api.dispose();
    _displayName.dispose();
    _avatarUrl.dispose();
    _country.dispose();
    _language.dispose();
    _timezone.dispose();
    _interests.dispose();
    _languages.dispose();
    _connectedServices.dispose();
    _preferencesJson.dispose();
    super.dispose();
  }
}
