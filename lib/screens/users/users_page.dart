import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_utils.dart';
import '../../core/supabase_config.dart';
import '../../widgets/common.dart';

class AppUser {
  final String id;
  final String name;
  final String email;
  final String role;
  final DateTime createdAt;
  AppUser(this.id, this.name, this.email, this.role, this.createdAt);
  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        j['id'],
        (j['full_name'] ?? '') as String,
        (j['email'] ?? '') as String,
        j['role'],
        DateTime.parse(j['created_at']),
      );
}

/// Admin-only: list users, change roles, create new staff/admin accounts.
class UsersPage extends StatefulWidget {
  const UsersPage({super.key});
  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  SupabaseClient get _db => Supabase.instance.client;
  List<AppUser> _users = [];
  bool _loading = true;
  String? _error;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await _db.from('profiles').select().order('created_at');
      _users = rows.map(AppUser.fromJson).toList();
      _error = null;
    } catch (e) {
      _error = friendlyError(e);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _setRole(AppUser u, String role) async {
    if (role == u.role) return;
    final ok = await confirmDialog(context,
        title: 'Change role?',
        message: '${u.name.isEmpty ? u.email : u.name} will become ${role == 'admin' ? 'an Admin' : 'Staff'}.',
        confirmLabel: 'Change');
    if (!ok) return;
    try {
      await _db.rpc('set_user_role', params: {'p_user_id': u.id, 'p_role': role});
      if (mounted) showSuccess(context, 'Role updated');
      await _load();
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _rename(AppUser u) async {
    final c = TextEditingController(text: u.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit name'),
        content: TextField(controller: c, autofocus: true, decoration: fieldDecoration('Full name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    c.dispose();
    if (name == null || name.isEmpty) return;
    try {
      await _db.rpc('set_user_name', params: {'p_user_id': u.id, 'p_name': name});
      if (mounted) showSuccess(context, 'Name updated');
      await _load();
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _create() async {
    final created = await showDialog<bool>(context: context, builder: (_) => const _CreateUserDialog());
    if (created == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final me = _db.auth.currentUser?.id;
    final q = _q.toLowerCase();
    final list = _users.where((u) => q.isEmpty || u.name.toLowerCase().contains(q) || u.email.toLowerCase().contains(q)).toList();
    final admins = _users.where((u) => u.role == 'admin').length;

    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageTitle(
          title: 'Users',
          subtitle: '${_users.length} users • $admins admin${admins == 1 ? '' : 's'}',
          actions: [
            IconButton.outlined(tooltip: 'Refresh', onPressed: _load, icon: const Icon(Icons.refresh)),
            FilledButton.icon(onPressed: _create, icon: const Icon(Icons.person_add), label: const Text('Add User')),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: 320,
          child: TextField(
            decoration: fieldDecoration('Search name or email', icon: Icons.search),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _loading && _users.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? ErrorState(message: _error!, onRetry: _load)
                  : list.isEmpty
                      ? const EmptyState(icon: Icons.people_outline, title: 'No users found')
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: list.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final u = list[i];
                              final isMe = u.id == me;
                              return AppCard(
                                padding: const EdgeInsets.all(12),
                                child: Row(children: [
                                  CircleAvatar(
                                    backgroundColor: const Color(0xFFDBEAFE),
                                    child: Text((u.name.isNotEmpty ? u.name : u.email).characters.first.toUpperCase(),
                                        style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold)),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text('${u.name.isEmpty ? '(no name)' : u.name}${isMe ? '  (you)' : ''}',
                                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                                      Text('${u.email} • joined ${Fmt.date(u.createdAt)}',
                                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                                    ]),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    width: 120,
                                    child: DropdownButtonFormField<String>(
                                      initialValue: u.role,
                                      isExpanded: true,
                                      decoration: fieldDecoration('Role'),
                                      items: const [
                                        DropdownMenuItem(value: 'admin', child: Text('Admin')),
                                        DropdownMenuItem(value: 'staff', child: Text('Staff')),
                                      ],
                                      onChanged: (v) => v == null ? null : _setRole(u, v),
                                    ),
                                  ),
                                  IconButton(tooltip: 'Edit name', icon: const Icon(Icons.edit_outlined, size: 20), onPressed: () => _rename(u)),
                                ]),
                              );
                            },
                          ),
                        ),
        ),
      ]),
    );
  }
}

class _CreateUserDialog extends StatefulWidget {
  const _CreateUserDialog();
  @override
  State<_CreateUserDialog> createState() => _CreateUserDialogState();
}

class _CreateUserDialogState extends State<_CreateUserDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  String _role = 'staff';
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final main = Supabase.instance.client;
    // Separate, non-persisted client: signing up the new user must not replace the admin's session.
    final temp = SupabaseClient(supabaseUrl, supabaseAnonKey,
        authOptions: const AuthClientOptions(autoRefreshToken: false));
    try {
      final res = await temp.auth.signUp(
        email: _email.text.trim(),
        password: _pass.text,
        data: {'full_name': _name.text.trim()},
      );
      final id = res.user?.id;
      if (id == null) throw Exception('Could not create the user.');
      if (_role == 'admin') {
        await main.rpc('set_user_role', params: {'p_user_id': id, 'p_role': 'admin'});
      }
      if (!mounted) return;
      showSuccess(context, 'User created');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        showError(context, friendlyError(e));
        setState(() => _busy = false);
      }
    } finally {
      await temp.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add User'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: _name,
                decoration: fieldDecoration('Full name', icon: Icons.person_outline),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Name is required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: fieldDecoration('Email', icon: Icons.email_outlined),
                validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : 'Enter a valid email',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _pass,
                obscureText: _obscure,
                decoration: fieldDecoration('Password (min 6)', icon: Icons.lock_outline).copyWith(
                  suffixIcon: IconButton(
                    icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                validator: (v) => (v ?? '').length < 6 ? 'At least 6 characters' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: fieldDecoration('Role'),
                items: const [
                  DropdownMenuItem(value: 'staff', child: Text('Staff')),
                  DropdownMenuItem(value: 'admin', child: Text('Admin')),
                ],
                onChanged: (v) => setState(() => _role = v ?? 'staff'),
              ),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Create'),
        ),
      ],
    );
  }
}
