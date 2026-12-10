import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/session.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/auth_service.dart';
import '../services/student_repo.dart';
import '../widgets/common.dart';
import 'archive_screen.dart';
import 'audit_screen.dart';
import 'home_screen.dart';
import 'my_registrations_screen.dart';
import 'review_screen.dart';
import 'staff_screen.dart';
import 'students_screen.dart';

class _Page {
  const _Page(this.key, this.label, this.icon, this.build);
  final String key;
  final String label;
  final IconData icon;
  final Widget Function() build;
}

/// App frame: navigation, bell with alert count, and loading the shared data.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.me});
  final AppUser me;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  String _page = 'home';
  StreamSubscription<List<Student>>? _s1;
  StreamSubscription<List<ChangeRequest>>? _s2;
  bool _students = false, _requests = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    final session = Session.instance..reset();
    session.bindNavigation((p) => setState(() => _page = p));
    _s1 = StudentRepo.instance.activeStudents().listen((v) {
      _students = true;
      session.setData(students: v);
      if (mounted) setState(() {});
    }, onError: (e) => setState(() => _error = e));
    _s2 = StudentRepo.instance.openRequests().listen((v) {
      _requests = true;
      session.setData(requests: v);
      if (mounted) setState(() {});
    }, onError: (e) => setState(() => _error = e));
  }

  @override
  void dispose() {
    _s1?.cancel();
    _s2?.cancel();
    super.dispose();
  }

  List<_Page> get _pages {
    final me = widget.me;
    return [
      _Page('home', 'الرئيسية', Icons.dashboard_outlined, () => const HomeScreen()),
      _Page('students', 'الطلاب', Icons.school_outlined, () => const StudentsScreen()),
      if (me.mayAdd || me.mayEdit)
        _Page('mine', 'تسجيلاتي', Icons.edit_note, () => const MyRegistrationsScreen()),
      if (me.isManager)
        _Page('review', 'المراجعة', Icons.fact_check_outlined, () => const ReviewScreen()),
      _Page('archive', 'الأرشيف', Icons.inventory_2_outlined, () => const ArchiveScreen()),
      if (me.isManager)
        _Page('staff', 'الموظفون', Icons.manage_accounts_outlined, () => const StaffScreen()),
      if (me.isManager)
        _Page('audit', 'سجل التغييرات', Icons.history, () => const AuditScreen()),
    ];
  }

  void _goTo(String key) => setState(() => _page = key);

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            EmptyState('تعذّر تحميل البيانات: ${authErrorMessage(_error!)}', icon: Icons.error_outline),
            FilledButton(onPressed: AuthService.instance.signOut, child: const Text('تسجيل الخروج')),
          ]),
        ),
      );
    }
    if (!_students || !_requests) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final session = Session.of(context);
    final pages = _pages;
    final index = pages.indexWhere((p) => p.key == _page).clamp(0, pages.length - 1);
    final wide = MediaQuery.sizeOf(context).width >= 900;

    Widget badge(_Page p, Widget icon) {
      final n = switch (p.key) {
        'review' => session.reviewCount,
        'home' => session.alerts.length,
        _ => 0,
      };
      return n == 0 ? icon : Badge(label: Text('$n'), child: icon);
    }

    final appBar = AppBar(
      titleSpacing: 12,
      title: Row(children: [
        const CollegeLogo(size: 36),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('نظام إدارة طلاب الدراسات العليا',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text('كلية طب الأسنان - جامعة كربلاء',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          ]),
        ),
      ]),
      actions: [
        IconButton(
          tooltip: 'التنبيهات',
          onPressed: () => _goTo('home'),
          icon: session.alerts.isEmpty
              ? const Icon(Icons.notifications_none)
              : Badge(
                  label: Text('${session.alerts.length}'),
                  backgroundColor: AppColors.red,
                  child: const Icon(Icons.notifications_active_outlined),
                ),
        ),
        PopupMenuButton<String>(
          tooltip: 'الحساب',
          icon: const Icon(Icons.account_circle_outlined),
          itemBuilder: (_) => [
            PopupMenuItem(enabled: false, child: Text('${widget.me.name}\n${widget.me.roleLabel}')),
            const PopupMenuItem(value: 'password', child: Text('تغيير كلمة المرور')),
            const PopupMenuItem(value: 'out', child: Text('تسجيل الخروج')),
          ],
          onSelected: (v) {
            if (v == 'out') AuthService.instance.signOut();
            if (v == 'password') changePasswordDialog(context, widget.me);
          },
        ),
        const SizedBox(width: 8),
      ],
    );

    final body = KeyedSubtree(key: ValueKey(pages[index].key), child: pages[index].build());

    if (wide) {
      return Scaffold(
        appBar: appBar,
        body: Row(children: [
          NavigationRail(
            selectedIndex: index,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (i) => _goTo(pages[i].key),
            destinations: [
              for (final p in pages)
                NavigationRailDestination(icon: badge(p, Icon(p.icon)), label: Text(p.label)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ]),
      );
    }
    return Scaffold(
      appBar: appBar,
      drawer: NavigationDrawer(
        selectedIndex: index,
        onDestinationSelected: (i) {
          Navigator.pop(context);
          _goTo(pages[i].key);
        },
        children: [
          const Padding(padding: EdgeInsets.all(16), child: CollegeLogo(size: 80)),
          for (final p in pages)
            NavigationDrawerDestination(icon: badge(p, Icon(p.icon)), label: Text(p.label)),
        ],
      ),
      body: body,
    );
  }
}
