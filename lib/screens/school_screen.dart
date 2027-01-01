import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/max_api.dart';

class SchoolScreen extends StatefulWidget {
  const SchoolScreen({super.key});

  @override
  State<SchoolScreen> createState() => _SchoolScreenState();
}

class _SchoolScreenState extends State<SchoolScreen> {
  final MaxApi _api = MaxApi();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _memberships = [];
  final Map<String, _SchoolFeed> _feeds = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<List<Map<String, dynamic>>> _safe(
    Future<List<Map<String, dynamic>>> Function() request,
  ) async {
    try {
      return await request();
    } catch (_) {
      return [];
    }
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final memberships = await _api.schoolMemberships();
      final feeds = <String, _SchoolFeed>{};
      await Future.wait(memberships.map((membership) async {
        final school = _map(membership['school']);
        final id = _value(school['id']);
        if (id.isEmpty) return;
        final role = _value(membership['role']).toUpperCase();
        final canSeeClassData = const ['OWNER', 'ADMIN', 'TEACHER', 'STUDENT'].contains(role);
        final values = await Future.wait([
          _safe(() => _api.schoolAnnouncements(id)),
          canSeeClassData ? _safe(() => _api.schoolAssignments(id)) : Future.value(<Map<String, dynamic>>[]),
          canSeeClassData ? _safe(() => _api.schoolTimetable(id)) : Future.value(<Map<String, dynamic>>[]),
        ]);
        feeds[id] = _SchoolFeed(announcements: values[0], assignments: values[1], timetable: values[2]);
      }));
      if (!mounted) return;
      setState(() {
        _memberships = memberships;
        _feeds
          ..clear()
          ..addAll(feeds);
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  String _value(dynamic value, [String fallback = '']) {
    final result = value?.toString().trim() ?? '';
    return result.isEmpty ? fallback : result;
  }

  String _day(dynamic value) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final number = int.tryParse(_value(value)) ?? 0;
    return number >= 1 && number <= 7 ? days[number - 1] : '';
  }

  Future<void> _openSchools() async {
    final uri = Uri.parse('https://schools.max-ai.name.ng');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) {
      setState(() => _error = 'Could not open MAX AI for Schools.');
    }
  }

  @override
  void dispose() {
    _api.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 14),
              child: Row(
                children: [
                  const Icon(Icons.school_outlined, size: 30, color: Color(0xFFB9C9FF)),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('MAX AI for Schools', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        SizedBox(height: 3),
                        Text('Your school updates and learning activity', style: TextStyle(color: Colors.white54, fontSize: 12)),
                      ],
                    ),
                  ),
                  IconButton(onPressed: _loading ? null : _load, tooltip: 'Refresh', icon: const Icon(Icons.refresh)),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0xFF25252B)),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? _emptyState(
                          icon: Icons.cloud_off_outlined,
                          title: 'Could not load school information',
                          message: _error!,
                          action: 'Try again',
                          onAction: _load,
                        )
                      : _memberships.isEmpty
                          ? _emptyState(
                              icon: Icons.school_outlined,
                              title: 'No school connected yet',
                              message: 'Your MAX Account does not currently have an active school membership. Join a school or accept an invitation to see its updates here.',
                              action: 'Open MAX AI for Schools',
                              onAction: _openSchools,
                            )
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView.builder(
                                padding: const EdgeInsets.fromLTRB(14, 16, 14, 30),
                                itemCount: _memberships.length,
                                itemBuilder: (context, index) => _schoolCard(_memberships[index]),
                              ),
                            ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String message,
    required String action,
    required VoidCallback onAction,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 54, color: Colors.white38),
            const SizedBox(height: 18),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 9),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60, height: 1.5, fontSize: 13)),
            const SizedBox(height: 18),
            FilledButton(onPressed: onAction, child: Text(action)),
          ],
        ),
      ),
    );
  }

  Widget _schoolCard(Map<String, dynamic> membership) {
    final school = _map(membership['school']);
    final id = _value(school['id']);
    final feed = _feeds[id] ?? _SchoolFeed.empty();
    final logo = _value(school['logoUrl']);
    final name = _value(school['name'], 'Your school');
    final role = _value(membership['role'], 'MEMBER').replaceAll('_', ' ');
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF101014),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFF29292F)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: logo.isNotEmpty
                    ? Image.network(logo, width: 42, height: 42, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _schoolLogo())
                    : _schoolLogo(),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text(role, style: const TextStyle(color: Colors.white54, fontSize: 10, letterSpacing: .6)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          _section('Announcements', feed.announcements.length),
          if (feed.announcements.isEmpty) _emptyLine('No new announcements.')
          else ...feed.announcements.take(5).map((item) => _feedItem(
            _value(item['title'], 'Announcement'),
            _value(item['content']),
            _value(item['publishedAt'] ?? item['createdAt']),
            Icons.campaign_outlined,
          )),
          const SizedBox(height: 12),
          _section('Assignments', feed.assignments.length),
          if (feed.assignments.isEmpty) _emptyLine('No assignments available.')
          else ...feed.assignments.take(5).map((item) => _feedItem(
            _value(item['title'], 'Assignment'),
            _value(item['description'] ?? item['instructions']),
            _value(item['dueAt'] ?? item['dueDate'], 'No due date'),
            Icons.assignment_outlined,
          )),
          const SizedBox(height: 12),
          _section('Timetable', feed.timetable.length),
          if (feed.timetable.isEmpty) _emptyLine('No timetable entries available.')
          else ...feed.timetable.take(7).map((item) {
            final subject = _map(item['subject']);
            final classroom = _map(item['classroom']);
            final teacher = _map(item['teacher']);
            final day = _day(item['dayOfWeek']);
            final time = '${_value(item['startTime'])}–${_value(item['endTime'])}';
            final detail = [day, time, _value(classroom['name']), _value(teacher['displayName'])].where((part) => part.isNotEmpty).join(' · ');
            return _feedItem(_value(subject['name'], 'Class'), detail, _value(item['venue']), Icons.schedule_outlined);
          }),
        ],
      ),
    );
  }

  Widget _schoolLogo() => Container(
    width: 42,
    height: 42,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: const Color(0xFF1A1A22), borderRadius: BorderRadius.circular(10)),
    child: const Icon(Icons.school_outlined, color: Color(0xFFB9C9FF)),
  );

  Widget _section(String title, int count) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
        Text('$count', style: const TextStyle(fontSize: 11, color: Colors.white38)),
      ],
    ),
  );

  Widget _emptyLine(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Text(text, style: const TextStyle(color: Colors.white38, fontSize: 12)),
  );

  Widget _feedItem(String title, String body, String meta, IconData icon) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: Colors.white38),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              if (body.isNotEmpty) Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(body, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 11, height: 1.4)),
              ),
              if (meta.isNotEmpty) Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(meta, style: const TextStyle(color: Colors.white38, fontSize: 10)),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _SchoolFeed {
  const _SchoolFeed({required this.announcements, required this.assignments, required this.timetable});
  factory _SchoolFeed.empty() => const _SchoolFeed(announcements: [], assignments: [], timetable: []);
  final List<Map<String, dynamic>> announcements;
  final List<Map<String, dynamic>> assignments;
  final List<Map<String, dynamic>> timetable;
}
