import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/max_api.dart';

class MaxSchoolsTab extends StatefulWidget {
  const MaxSchoolsTab({super.key, required this.api});
  final MaxApi api;

  @override
  State<MaxSchoolsTab> createState() => _MaxSchoolsTabState();
}

class _MaxSchoolsTabState extends State<MaxSchoolsTab> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _memberships = [];
  final Map<String, Map<String, List<Map<String, dynamic>>>> _schoolData = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Map<String, List<Map<String, dynamic>>>> _loadSchool(
    String schoolId,
    String role,
  ) async {
    Future<List<Map<String, dynamic>>> safe(
      Future<List<Map<String, dynamic>>> request,
    ) async {
      try {
        return await request;
      } catch (_) {
        return [];
      }
    }

    final canSeeClassData = ['OWNER', 'ADMIN', 'TEACHER', 'STUDENT'].contains(role);
    final values = await Future.wait([
      safe(widget.api.schoolAnnouncements(schoolId)),
      canSeeClassData
          ? safe(widget.api.schoolAssignments(schoolId))
          : Future.value(<Map<String, dynamic>>[]),
      canSeeClassData
          ? safe(widget.api.schoolTimetable(schoolId))
          : Future.value(<Map<String, dynamic>>[]),
    ]);
    return {
      'announcements': values[0],
      'assignments': values[1],
      'timetable': values[2],
    };
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final memberships = await widget.api.schoolMemberships();
      final loaded = <String, Map<String, List<Map<String, dynamic>>>>{};
      for (final membership in memberships) {
        final school = membership['school'];
        if (school is! Map) continue;
        final id = school['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        loaded[id] = await _loadSchool(id, membership['role']?.toString() ?? '');
      }
      if (!mounted) return;
      setState(() {
        _memberships = memberships;
        _schoolData
          ..clear()
          ..addAll(loaded);
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openSchoolsPortal() async {
    final uri = Uri.parse('https://schools.max-ai.name.ng');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open MAX AI for Schools.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _memberships.isEmpty) {
      return _message('Could not load your school access. Pull down to retry.');
    }
    if (_memberships.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 72),
            SvgPicture.asset('assets/building-icon.svg', width: 76, height: 76),
            const SizedBox(height: 20),
            const Text('MAX AI for Schools', textAlign: TextAlign.center,
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            const Text(
              'Your Student plan gives you access to Schools. Join or get invited to a school to see its announcements, assignments and timetable here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white60, height: 1.5),
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _openSchoolsPortal, child: const Text('Open MAX AI for Schools')),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
        children: [
          const Text('MAX AI for Schools',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
          const SizedBox(height: 5),
          const Text('Your school updates and learning activity',
              style: TextStyle(color: Colors.white54, fontSize: 13)),
          const SizedBox(height: 18),
          for (final membership in _memberships) ...[
            _schoolCard(membership),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }

  Widget _message(String message) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.school_outlined, size: 38, color: Colors.white54),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white60)),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: _load, child: const Text('Try again')),
      ]),
    ),
  );

  Widget _schoolCard(Map<String, dynamic> membership) {
    final schoolValue = membership['school'];
    final school = schoolValue is Map
        ? Map<String, dynamic>.from(schoolValue)
        : <String, dynamic>{};
    final id = school['id']?.toString() ?? '';
    final data = _schoolData[id] ?? const {};
    final announcements = data['announcements'] ?? const [];
    final assignments = data['assignments'] ?? const [];
    final timetable = data['timetable'] ?? const [];
    final logo = school['logoUrl']?.toString() ?? '';

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF141419),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF292930)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: logo.isNotEmpty
                ? Image.network(logo, width: 44, height: 44, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => SvgPicture.asset('assets/building-icon.svg', width: 44, height: 44))
                : SvgPicture.asset('assets/building-icon.svg', width: 44, height: 44),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(school['name']?.toString() ?? 'Your school',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 3),
            Text((membership['role']?.toString() ?? 'MEMBER').replaceAll('_', ' '),
                style: const TextStyle(color: Colors.white54, fontSize: 11)),
          ])),
          const Icon(Icons.verified_outlined, color: Color(0xFF60A5FA), size: 19),
        ]),
        const SizedBox(height: 18),
        _sectionTitle('Announcements', Icons.campaign_outlined),
        if (announcements.isEmpty) _empty('No new announcements.')
        else for (final item in announcements.take(5)) _feedItem(
          item['title']?.toString() ?? 'Announcement',
          item['content']?.toString() ?? '',
          item['publishedAt']?.toString(),
        ),
        const SizedBox(height: 14),
        _sectionTitle('Assignments', Icons.assignment_outlined),
        if (assignments.isEmpty) _empty('No assignments available.')
        else for (final item in assignments.take(5)) _feedItem(
          item['title']?.toString() ?? 'Assignment',
          [
            if (item['subject'] is Map) (item['subject']['name'] ?? '').toString(),
            if (item['classroom'] is Map) (item['classroom']['name'] ?? '').toString(),
            if (item['dueAt'] != null) 'Due ' + item['dueAt'].toString(),
          ].where((part) => part.isNotEmpty).join(' · '),
          null,
        ),
        const SizedBox(height: 14),
        _sectionTitle('Timetable', Icons.calendar_month_outlined),
        if (timetable.isEmpty) _empty('No timetable entries available.')
        else for (final item in timetable.take(5)) _feedItem(
          item['subject'] is Map ? (item['subject']['name'] ?? 'Class').toString() : 'Class',
          [
            _dayName(item['dayOfWeek']),
            (item['startTime'] ?? '').toString() + '–' + (item['endTime'] ?? '').toString(),
            if (item['venue'] != null) item['venue'].toString(),
          ].where((part) => part.isNotEmpty).join(' · '),
          null,
        ),
      ]),
    );
  }

  Widget _sectionTitle(String title, IconData icon) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(children: [
      Icon(icon, size: 17, color: const Color(0xFF93C5FD)),
      const SizedBox(width: 7),
      Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
    ]),
  );

  Widget _feedItem(String title, String detail, String? date) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1B22),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        if (detail.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(detail, style: const TextStyle(color: Colors.white60, fontSize: 11, height: 1.4)),
        ],
        if (date != null && date.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(date, style: const TextStyle(color: Colors.white38, fontSize: 10)),
        ],
      ]),
    ),
  );

  Widget _empty(String value) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(value, style: const TextStyle(color: Colors.white38, fontSize: 11)),
  );

  String _dayName(dynamic value) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final index = int.tryParse(value?.toString() ?? '') ?? 0;
    return index >= 1 && index <= 7 ? days[index - 1] : '';
  }
}

class MaxCodeTab extends StatefulWidget {
  const MaxCodeTab({super.key, required this.api});
  final MaxApi api;

  @override
  State<MaxCodeTab> createState() => _MaxCodeTabState();
}

class _MaxCodeTabState extends State<MaxCodeTab> {
  bool _loading = true;
  bool _creating = false;
  String? _error;
  List<Map<String, dynamic>> _projects = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final projects = await widget.api.maxCodeProjects();
      if (mounted) setState(() => _projects = projects);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createProject() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New MAX Code project'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 100,
          decoration: const InputDecoration(hintText: 'Project name'),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('Create')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return;
    setState(() { _creating = true; _error = null; });
    try {
      await widget.api.createMaxCodeProject(name.trim());
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _openProject(Map<String, dynamic> project) async {
    try {
      final detail = await widget.api.maxCodeProject(project['id'].toString());
      if (!mounted) return;
      final files = detail['files'] is List ? detail['files'] as List : const [];
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: const Color(0xFF17171D),
        builder: (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(project['name']?.toString() ?? 'Project',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(files.isEmpty ? 'No project files yet.' : files.length.toString() + ' project files',
                  style: const TextStyle(color: Colors.white54, fontSize: 12)),
              const SizedBox(height: 14),
              if (files.isNotEmpty) ...files.take(30).map((file) => ListTile(
                dense: true,
                leading: const Icon(Icons.description_outlined, size: 18),
                title: Text(file is Map ? (file['path']?.toString() ?? 'File') : 'File',
                    style: const TextStyle(fontSize: 12)),
                subtitle: Text(file is Map ? (file['mimeType']?.toString() ?? '') : '',
                    style: const TextStyle(fontSize: 10, color: Colors.white38)),
              )),
            ]),
          ),
        ),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open project: ' + error.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
        children: [
          Row(children: [
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('MAX Code', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
              SizedBox(height: 5),
              Text('Your development projects', style: TextStyle(color: Colors.white54, fontSize: 13)),
            ])),
            IconButton(onPressed: _loading || _creating ? null : _createProject,
                tooltip: 'New project', icon: _creating
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.add_circle_outline)),
          ]),
          if (_error != null) Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!, style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12)),
          ),
          if (_loading) const Padding(
            padding: EdgeInsets.only(top: 48),
            child: Center(child: CircularProgressIndicator()),
          ) else if (_projects.isEmpty) Padding(
            padding: const EdgeInsets.only(top: 64),
            child: Column(children: [
              const Icon(Icons.code_rounded, size: 54, color: Colors.white38),
              const SizedBox(height: 16),
              const Text('No projects yet', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 7),
              const Text('Create a project to start building with MAX Code.',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.white54, fontSize: 12)),
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: _creating ? null : _createProject,
                  icon: const Icon(Icons.add), label: const Text('Create project')),
            ]),
          ) else ..._projects.map((project) => Card(
            color: const Color(0xFF17171D),
            margin: const EdgeInsets.only(top: 10),
            child: ListTile(
              onTap: () => _openProject(project),
              leading: const CircleAvatar(
                backgroundColor: Color(0xFF202B43),
                child: Icon(Icons.code, color: Color(0xFF93C5FD)),
              ),
              title: Text(project['name']?.toString() ?? 'Untitled project',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              subtitle: Text(
                (project['fileCount'] ?? 0).toString() + ' files · Updated ' +
                    (project['lastActivityAt'] ?? project['updatedAt'] ?? '').toString(),
                maxLines: 2,
                style: const TextStyle(color: Colors.white54, fontSize: 10),
              ),
              trailing: const Icon(Icons.chevron_right, color: Colors.white54),
            ),
          )),
        ],
      ),
    );
  }
}
