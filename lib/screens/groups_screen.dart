import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

typedef _GroupRef = DocumentReference<Map<String, dynamic>>;

CollectionReference<Map<String, dynamic>> get _groups =>
    FirebaseFirestore.instance.collection('groups');

Map<String, dynamic> _membership(String uid) => {
  'userId': uid,
  'role': 'member',
  'joinedAt': FieldValue.serverTimestamp(),
};

void _openGroup(BuildContext context, _GroupRef group) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => _GroupDetails(group: group)));
}

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  late final _activeGroups = _groups
      .where('status', isEqualTo: 'active')
      .snapshots();
  String _search = '';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Gruppen entdecken')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () async {
        final group = await Navigator.of(context).push<_GroupRef>(
          MaterialPageRoute(builder: (_) => const _CreateGroupScreen()),
        );
        if (context.mounted && group != null) _openGroup(context, group);
      },
      icon: const Icon(Icons.add),
      label: const Text('Gruppe erstellen'),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            decoration: const InputDecoration(
              labelText: 'Gruppenname',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) =>
                setState(() => _search = value.trim().toLowerCase()),
          ),
        ),
        Expanded(
          child: StreamBuilder(
            stream: _activeGroups,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(
                  child: Text('Gruppen konnten nicht geladen werden.'),
                );
              }
              final groups = snapshot.data?.docs;
              if (groups == null) {
                return const Center(child: CircularProgressIndicator());
              }
              final matches =
                  groups.where((group) {
                    final name = group.data()['name'] as String? ?? '';
                    return name.toLowerCase().contains(_search);
                  }).toList()..sort(
                    (a, b) => (a.data()['name'] as String)
                        .toLowerCase()
                        .compareTo((b.data()['name'] as String).toLowerCase()),
                  );
              if (matches.isEmpty) {
                return const Center(child: Text('Keine Gruppen gefunden.'));
              }
              return ListView.builder(
                padding: const EdgeInsets.only(bottom: 88),
                itemCount: matches.length,
                itemBuilder: (_, index) => _GroupTile(group: matches[index]),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class MyGroupsSection extends StatefulWidget {
  const MyGroupsSection({super.key, required this.userId});
  final String userId;

  @override
  State<MyGroupsSection> createState() => _MyGroupsSectionState();
}

class _MyGroupsSectionState extends State<MyGroupsSection> {
  late final _memberships = FirebaseFirestore.instance
      .collectionGroup('members')
      .where('userId', isEqualTo: widget.userId)
      .snapshots();

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _memberships,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Text('Deine Gruppen konnten nicht geladen werden.');
      }
      final memberships = snapshot.data?.docs;
      if (memberships == null) {
        return const Center(child: CircularProgressIndicator());
      }
      if (memberships.isEmpty) {
        return Column(
          children: [
            const Text('Du bist noch keiner Gruppe beigetreten.'),
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const GroupsScreen()),
              ),
              child: const Text('Gruppen entdecken'),
            ),
          ],
        );
      }
      return Column(
        children: [
          for (final membership in memberships)
            _MyGroupTile(
              key: ValueKey(membership.reference.path),
              group: membership.reference.parent.parent!,
            ),
        ],
      );
    },
  );
}

class _MyGroupTile extends StatefulWidget {
  const _MyGroupTile({super.key, required this.group});
  final _GroupRef group;

  @override
  State<_MyGroupTile> createState() => _MyGroupTileState();
}

class _MyGroupTileState extends State<_MyGroupTile> {
  late final _group = widget.group.snapshots();

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _group,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Text('Gruppe konnte nicht geladen werden.');
      }
      final group = snapshot.data;
      if (group == null) return const LinearProgressIndicator();
      return group.exists ? _GroupTile(group: group) : const SizedBox.shrink();
    },
  );
}

class _GroupTile extends StatelessWidget {
  const _GroupTile({required this.group});
  final DocumentSnapshot<Map<String, dynamic>> group;

  @override
  Widget build(BuildContext context) {
    final data = group.data()!;
    final closed = data['type'] == 'closed';
    return ListTile(
      leading: Icon(closed ? Icons.lock_outline : Icons.groups_outlined),
      title: Text(data['name'] as String),
      subtitle: Text(
        data['status'] != 'active'
            ? 'Deaktiviert'
            : closed
            ? 'Geschlossene Gruppe'
            : 'Offene Gruppe',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _openGroup(context, group.reference),
    );
  }
}

class _CreateGroupScreen extends StatefulWidget {
  const _CreateGroupScreen();

  @override
  State<_CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<_CreateGroupScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  String _type = 'open';
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    setState(() => _saving = true);
    final group = _groups.doc();
    final batch = FirebaseFirestore.instance.batch();
    batch.set(group, {
      'name': _name.text.trim(),
      'description': _description.text.trim(),
      'type': _type,
      'status': 'active',
      'leaderUid': uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(group.collection('members').doc(uid), _membership(uid));
    try {
      await batch.commit();
      if (mounted) Navigator.of(context).pop(group);
    } on FirebaseException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Die Gruppe konnte nicht erstellt werden.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Gruppe erstellen')),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextFormField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Gruppenname'),
            maxLength: 100,
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Gib der Gruppe einen Namen.'
                : null,
          ),
          TextFormField(
            controller: _description,
            decoration: const InputDecoration(labelText: 'Beschreibung'),
            maxLength: 2000,
            maxLines: 4,
          ),
          DropdownButtonFormField<String>(
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'Gruppentyp'),
            items: const [
              DropdownMenuItem(value: 'open', child: Text('Offen')),
              DropdownMenuItem(value: 'closed', child: Text('Geschlossen')),
            ],
            onChanged: _saving
                ? null
                : (type) {
                    if (type != null) setState(() => _type = type);
                  },
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Wird erstellt …' : 'Gruppe erstellen'),
          ),
        ],
      ),
    ),
  );
}

class _GroupDetails extends StatefulWidget {
  const _GroupDetails({required this.group});
  final _GroupRef group;

  @override
  State<_GroupDetails> createState() => _GroupDetailsState();
}

class _GroupDetailsState extends State<_GroupDetails> {
  late final _uid = FirebaseAuth.instance.currentUser!.uid;
  late final _group = widget.group.snapshots();
  late final _member = widget.group.collection('members').doc(_uid);
  late final _membershipState = _member.snapshots();
  int _selectedTab = 0;
  bool _saving = false;

  Future<void> _changeMembership(bool joined) async {
    setState(() => _saving = true);
    try {
      if (joined) {
        await _member.delete();
      } else {
        await _member.set(_membership(_uid));
      }
    } on FirebaseException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mitgliedschaft konnte nicht geändert werden.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _group,
    builder: (context, snapshot) {
      final data = snapshot.data?.data();
      if (data == null) {
        final unavailable = snapshot.hasError || snapshot.hasData;
        return Scaffold(
          appBar: AppBar(title: const Text('Gruppe')),
          body: Center(
            child: unavailable
                ? const Text('Diese Gruppe ist nicht verfügbar.')
                : const CircularProgressIndicator(),
          ),
        );
      }
      final active = data['status'] == 'active';
      final open = data['type'] == 'open';
      return Scaffold(
        appBar: AppBar(title: Text(data['name'] as String)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              !active
                  ? 'Deaktiviert'
                  : open
                  ? 'Offene Gruppe'
                  : 'Geschlossene Gruppe',
            ),
            const SizedBox(height: 8),
            Text(data['description'] as String),
            const SizedBox(height: 16),
            StreamBuilder(
              stream: _membershipState,
              builder: (context, membership) {
                if (membership.hasError) {
                  return const Text(
                    'Mitgliedschaft konnte nicht geladen werden.',
                  );
                }
                if (!membership.hasData) return const LinearProgressIndicator();
                final joined = membership.data!.exists;
                final canReadContent = joined || (active && open);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (data['leaderUid'] == _uid)
                      const Text('Du leitest diese Gruppe.')
                    else if (!joined && active && !open)
                      _JoinRequestButton(group: widget.group, userId: _uid)
                    else if (joined || active)
                      FilledButton(
                        onPressed: _saving
                            ? null
                            : () => _changeMembership(joined),
                        child: Text(joined ? 'Austreten' : 'Beitreten'),
                      ),
                    if (active &&
                        !open &&
                        joined &&
                        (data['leaderUid'] == _uid ||
                            membership.data!.data()?['role'] == 'moderator'))
                      _IncomingRequests(group: widget.group),
                    const SizedBox(height: 16),
                    DefaultTabController(
                      length: 2,
                      initialIndex: _selectedTab,
                      child: TabBar(
                        onTap: (index) => setState(() => _selectedTab = index),
                        tabs: const [
                          Tab(text: 'Beiträge'),
                          Tab(text: 'Mitglieder'),
                        ],
                      ),
                    ),
                    if (canReadContent && _selectedTab == 0)
                      _GroupFeed(
                        group: widget.group,
                        userId: _uid,
                        canPost: active && joined,
                      )
                    else if (canReadContent)
                      _GroupMembers(
                        group: widget.group,
                        leaderUid: data['leaderUid'] as String?,
                      )
                    else if (active)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(
                          _selectedTab == 0
                              ? 'Beiträge sind nur für Mitglieder sichtbar.'
                              : 'Die Mitgliederliste ist nur für Mitglieder sichtbar.',
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      );
    },
  );
}

class _GroupMembers extends StatefulWidget {
  const _GroupMembers({required this.group, required this.leaderUid});

  final _GroupRef group;
  final String? leaderUid;

  @override
  State<_GroupMembers> createState() => _GroupMembersState();
}

class _GroupMembersState extends State<_GroupMembers> {
  late final _members = widget.group.collection('members').snapshots();

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _members,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Text('Mitglieder konnten nicht geladen werden.');
      }
      final members = snapshot.data?.docs;
      if (members == null) return const LinearProgressIndicator();
      if (members.isEmpty) return const Text('Noch keine Mitglieder.');
      return Column(
        children: [
          for (final member in members)
            ListTile(
              title: _GroupProfileName(
                key: ValueKey(member.id),
                userId: member.id,
                fallback: 'Unbekanntes Mitglied',
                suffix: member.id == widget.leaderUid
                    ? ' (Gruppenleitung)'
                    : member.data()['role'] == 'moderator'
                    ? ' (Moderator)'
                    : '',
              ),
            ),
        ],
      );
    },
  );
}

class _GroupProfileName extends StatefulWidget {
  const _GroupProfileName({
    super.key,
    required this.userId,
    required this.fallback,
    this.suffix = '',
  });

  final String? userId;
  final String fallback;
  final String suffix;

  @override
  State<_GroupProfileName> createState() => _GroupProfileNameState();
}

class _GroupProfileNameState extends State<_GroupProfileName> {
  late final _profile = _loadProfile();

  Future<DocumentSnapshot<Map<String, dynamic>>?> _loadProfile() async {
    final uid = widget.userId;
    if (uid == null || uid.isEmpty) return null;
    return FirebaseFirestore.instance.collection('users').doc(uid).get();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _profile,
    builder: (context, snapshot) {
      final name = snapshot.data?.data()?['displayName'];
      final label = name is String && name.trim().isNotEmpty
          ? name.trim()
          : widget.fallback;
      return Text('$label${widget.suffix}');
    },
  );
}

class _GroupFeed extends StatefulWidget {
  const _GroupFeed({
    required this.group,
    required this.userId,
    required this.canPost,
  });

  final _GroupRef group;
  final String userId;
  final bool canPost;

  @override
  State<_GroupFeed> createState() => _GroupFeedState();
}

class _GroupFeedState extends State<_GroupFeed> {
  final _composer = TextEditingController();
  late final _posts = widget.group.collection('posts');
  late final _feed = _posts.orderBy('createdAt', descending: true).snapshots();
  bool _sending = false;

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _composer.text.trim();
    if (!widget.canPost || _sending || text.isEmpty || text.length > 5000) {
      return;
    }
    setState(() => _sending = true);
    try {
      await _posts.add({
        'userId': widget.userId,
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (mounted) _composer.clear();
    } on FirebaseException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Der Beitrag konnte nicht gesendet werden.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Beiträge', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        if (widget.canPost) ...[
          TextField(
            controller: _composer,
            enabled: !_sending,
            minLines: 2,
            maxLines: 5,
            maxLength: 5000,
            decoration: const InputDecoration(labelText: 'Neuer Beitrag'),
          ),
          ValueListenableBuilder(
            valueListenable: _composer,
            builder: (context, value, _) => FilledButton(
              onPressed: _sending || value.text.trim().isEmpty ? null : _send,
              child: Text(
                _sending ? 'Wird gesendet …' : 'Beitrag veröffentlichen',
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        StreamBuilder(
          stream: _feed,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Text('Beiträge konnten nicht geladen werden.');
            }
            final posts = snapshot.data?.docs;
            if (posts == null) return const LinearProgressIndicator();
            if (posts.isEmpty) return const Text('Noch keine Beiträge.');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final post in posts)
                  Card(
                    key: ValueKey(post.id),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _GroupProfileName(
                            userId: post.data()['userId'] as String?,
                            fallback: 'Unbekannter Verfasser',
                          ),
                          const SizedBox(height: 8),
                          Text(post.data()['text'] as String),
                          _GroupPostActions(
                            post: post.reference,
                            userId: widget.userId,
                            canInteract: widget.canPost,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class _GroupPostActions extends StatefulWidget {
  const _GroupPostActions({
    required this.post,
    required this.userId,
    required this.canInteract,
  });

  final _GroupRef post;
  final String userId;
  final bool canInteract;

  @override
  State<_GroupPostActions> createState() => _GroupPostActionsState();
}

class _GroupPostActionsState extends State<_GroupPostActions> {
  late final _likes = widget.post.collection('likes');
  late final _stars = _likes.snapshots();
  bool _showComments = false;
  bool _savingStar = false;

  Future<void> _toggleStar(bool starred) async {
    if (_savingStar || !widget.canInteract) return;
    setState(() => _savingStar = true);
    final star = _likes.doc(widget.userId);
    try {
      if (starred) {
        await star.delete();
      } else {
        await star.set({'userId': widget.userId});
      }
    } on FirebaseException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Der Stern konnte nicht geändert werden.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _savingStar = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StreamBuilder(
            stream: _stars,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Sterne konnten nicht geladen werden.');
              }
              final stars = snapshot.data?.docs;
              final starred =
                  stars?.any((star) => star.id == widget.userId) ?? false;
              return TextButton.icon(
                onPressed: !widget.canInteract || _savingStar || stars == null
                    ? null
                    : () => _toggleStar(starred),
                icon: Icon(starred ? Icons.star : Icons.star_border),
                label: Text(switch (stars?.length) {
                  null => 'Sterne',
                  1 => '1 Stern',
                  final count => '$count Sterne',
                }),
              );
            },
          ),
          TextButton.icon(
            onPressed: () => setState(() => _showComments = !_showComments),
            icon: const Icon(Icons.chat_bubble_outline),
            label: Text(_showComments ? 'Kommentare ausblenden' : 'Kommentare'),
          ),
        ],
      ),
      if (_showComments)
        _GroupPostComments(
          post: widget.post,
          userId: widget.userId,
          canComment: widget.canInteract,
        ),
    ],
  );
}

class _GroupPostComments extends StatefulWidget {
  const _GroupPostComments({
    required this.post,
    required this.userId,
    required this.canComment,
  });

  final _GroupRef post;
  final String userId;
  final bool canComment;

  @override
  State<_GroupPostComments> createState() => _GroupPostCommentsState();
}

class _GroupPostCommentsState extends State<_GroupPostComments> {
  final _composer = TextEditingController();
  late final _comments = widget.post.collection('comments');
  late final _thread = _comments.orderBy('createdAt').snapshots();
  bool _sending = false;

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _composer.text.trim();
    if (!widget.canComment || _sending || text.isEmpty || text.length > 1000) {
      return;
    }
    setState(() => _sending = true);
    try {
      await _comments.add({
        'userId': widget.userId,
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (mounted) _composer.clear();
    } on FirebaseException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Der Kommentar konnte nicht gesendet werden.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Divider(),
      StreamBuilder(
        stream: _thread,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text('Kommentare konnten nicht geladen werden.');
          }
          final comments = snapshot.data?.docs;
          if (comments == null) return const LinearProgressIndicator();
          if (comments.isEmpty) return const Text('Noch keine Kommentare.');
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final comment in comments)
                ListTile(
                  key: ValueKey(comment.id),
                  contentPadding: EdgeInsets.zero,
                  title: _GroupProfileName(
                    userId: comment.data()['userId'] as String?,
                    fallback: 'Unbekannter Verfasser',
                  ),
                  subtitle: Text(comment.data()['text'] as String),
                ),
            ],
          );
        },
      ),
      if (widget.canComment) ...[
        TextField(
          controller: _composer,
          enabled: !_sending,
          maxLength: 1000,
          minLines: 1,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Kommentar'),
        ),
        ValueListenableBuilder(
          valueListenable: _composer,
          builder: (context, value, _) => FilledButton(
            onPressed: _sending || value.text.trim().isEmpty ? null : _send,
            child: Text(_sending ? 'Wird gesendet …' : 'Kommentieren'),
          ),
        ),
      ],
    ],
  );
}

class _JoinRequestButton extends StatefulWidget {
  const _JoinRequestButton({required this.group, required this.userId});

  final _GroupRef group;
  final String userId;

  @override
  State<_JoinRequestButton> createState() => _JoinRequestButtonState();
}

class _JoinRequestButtonState extends State<_JoinRequestButton> {
  late final _request = widget.group
      .collection('joinRequests')
      .doc(widget.userId);
  late final _state = _request.snapshots();
  bool _saving = false;

  Future<void> _changeRequest(bool pending) async {
    setState(() => _saving = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      final token = pending ? null : await user?.getIdTokenResult(true);
      final name = token?.claims?['name'];
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final request = await transaction.get(_request);
        if (pending && request.exists) {
          transaction.delete(_request);
        } else if (!pending && !request.exists) {
          transaction.set(_request, {
            'userId': widget.userId,
            if (name is String && name.trim().isNotEmpty) 'displayName': name,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      });
    } on FirebaseException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Die Anfrage konnte nicht geändert werden.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _state,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Text('Die Anfrage konnte nicht geladen werden.');
      }
      final request = snapshot.data;
      if (request == null) return const LinearProgressIndicator();
      if (request.exists) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Deine Anfrage wartet auf Freigabe.'),
            OutlinedButton(
              onPressed: _saving ? null : () => _changeRequest(true),
              child: const Text('Anfrage zurückziehen'),
            ),
          ],
        );
      }
      return FilledButton(
        onPressed: _saving ? null : () => _changeRequest(false),
        child: const Text('Mitgliedschaft beantragen'),
      );
    },
  );
}

class _MyRequestsScreen extends StatefulWidget {
  const _MyRequestsScreen({required this.userId});
  final String userId;

  @override
  State<_MyRequestsScreen> createState() => _MyRequestsScreenState();
}

class _MyRequestsScreenState extends State<_MyRequestsScreen> {
  late final _requests = _ownJoinRequests(widget.userId);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Meine Anfragen')),
    body: StreamBuilder(
      stream: _requests,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Anfragen konnten nicht geladen werden.'),
          );
        }
        final requests = snapshot.data?.docs;
        if (requests == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (requests.isEmpty) {
          return const Center(
            child: Text('Du hast keine offenen Beitrittsanfragen.'),
          );
        }
        return ListView.builder(
          itemCount: requests.length,
          itemBuilder: (_, index) {
            final request = requests[index];
            return _RequestGroupTile(
              key: ValueKey(request.reference.path),
              group: request.reference.parent.parent!,
            );
          },
        );
      },
    ),
  );
}

class _RequestGroupTile extends StatefulWidget {
  const _RequestGroupTile({super.key, required this.group});
  final _GroupRef group;

  @override
  State<_RequestGroupTile> createState() => _RequestGroupTileState();
}

class _RequestGroupTileState extends State<_RequestGroupTile> {
  late final _group = widget.group.snapshots();

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _group,
    builder: (context, snapshot) {
      final name = snapshot.data?.data()?['name'] as String?;
      return ListTile(
        leading: const Icon(Icons.pending_outlined),
        title: Text(name ?? 'Gruppe'),
        subtitle: Text(
          snapshot.hasError || snapshot.data?.exists == false
              ? 'Gruppe nicht verfügbar'
              : 'Freigabe ausstehend',
        ),
        onTap: name == null ? null : () => _openGroup(context, widget.group),
      );
    },
  );
}

class _IncomingRequests extends StatefulWidget {
  const _IncomingRequests({required this.group});
  final _GroupRef group;

  @override
  State<_IncomingRequests> createState() => _IncomingRequestsState();
}

class _IncomingRequestsState extends State<_IncomingRequests> {
  late final _requests = widget.group.collection('joinRequests').snapshots();

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _requests,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Text('Beitrittsanfragen konnten nicht geladen werden.');
      }
      final requests = snapshot.data?.docs;
      if (requests == null) return const LinearProgressIndicator();
      if (requests.isEmpty) return const SizedBox.shrink();
      return ExpansionTile(
        leading: const Icon(Icons.notifications_outlined),
        title: Text('Beitrittsanfragen (${requests.length})'),
        children: [
          for (final request in requests)
            _IncomingRequestTile(
              key: ValueKey(request.id),
              request: request.reference,
              requestedName: request.data()['displayName'] as String?,
              group: widget.group,
            ),
        ],
      );
    },
  );
}

class _IncomingRequestTile extends StatefulWidget {
  const _IncomingRequestTile({
    super.key,
    required this.request,
    required this.requestedName,
    required this.group,
  });

  final _GroupRef request;
  final String? requestedName;
  final _GroupRef group;

  @override
  State<_IncomingRequestTile> createState() => _IncomingRequestTileState();
}

class _IncomingRequestTileState extends State<_IncomingRequestTile> {
  late final _profile = FirebaseFirestore.instance
      .collection('users')
      .doc(widget.request.id)
      .get();
  bool _saving = false;

  Future<void> _resolve({required bool accept}) async {
    setState(() => _saving = true);
    try {
      final batch = FirebaseFirestore.instance.batch();
      if (accept) {
        final member = widget.group
            .collection('members')
            .doc(widget.request.id);
        batch.set(member, _membership(widget.request.id));
      }
      batch.delete(widget.request);
      await batch.commit();
    } on FirebaseException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Die Anfrage konnte nicht bearbeitet werden.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
    title: FutureBuilder(
      future: _profile,
      builder: (context, snapshot) {
        final profileName = (snapshot.data?.data()?['displayName'] as String?)
            ?.trim();
        if (profileName != null && profileName.isNotEmpty)
          return Text(profileName);
        final requestedName = widget.requestedName?.trim();
        return Text(
          requestedName != null && requestedName.isNotEmpty
              ? requestedName
              : snapshot.connectionState == ConnectionState.waiting
              ? 'Name wird geladen …'
              : 'Unbekanntes Mitglied',
        );
      },
    ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Annehmen',
          icon: const Icon(Icons.check),
          onPressed: _saving ? null : () => _resolve(accept: true),
        ),
        IconButton(
          tooltip: 'Ablehnen',
          icon: const Icon(Icons.close),
          onPressed: _saving ? null : () => _resolve(accept: false),
        ),
      ],
    ),
  );
}

Stream<QuerySnapshot<Map<String, dynamic>>> _ownJoinRequests(String userId) =>
    FirebaseFirestore.instance
        .collectionGroup('joinRequests')
        .where('userId', isEqualTo: userId)
        .snapshots();

class GroupRequestNotices extends StatefulWidget {
  const GroupRequestNotices({super.key, required this.userId});
  final String userId;

  @override
  State<GroupRequestNotices> createState() => _GroupRequestNoticesState();
}

class _GroupRequestNoticesState extends State<GroupRequestNotices> {
  late final _ownRequests = _ownJoinRequests(widget.userId);
  late final _ledGroups = _groups
      .where('status', isEqualTo: 'active')
      .where('leaderUid', isEqualTo: widget.userId)
      .snapshots();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      StreamBuilder(
        stream: _ownRequests,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text(
              'Eigene Beitrittsanfragen konnten nicht geladen werden.',
            );
          }
          final count = snapshot.data?.size ?? 0;
          if (count == 0) return const SizedBox.shrink();
          return Card(
            child: ListTile(
              leading: const Icon(Icons.pending_outlined),
              title: const Text('Meine Anfragen'),
              subtitle: Text(
                count == 1
                    ? 'Eine Anfrage wartet auf Freigabe.'
                    : '$count Anfragen warten auf Freigabe.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => _MyRequestsScreen(userId: widget.userId),
                ),
              ),
            ),
          );
        },
      ),
      StreamBuilder(
        stream: _ledGroups,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text('Gruppenhinweise konnten nicht geladen werden.');
          }
          final groups = snapshot.data?.docs ?? [];
          return Column(
            children: [
              for (final group in groups)
                if (group.data()['type'] == 'closed')
                  _LedGroupNotice(
                    key: ValueKey(group.id),
                    group: group.reference,
                    name: group.data()['name'] as String,
                  ),
            ],
          );
        },
      ),
    ],
  );
}

class _LedGroupNotice extends StatefulWidget {
  const _LedGroupNotice({super.key, required this.group, required this.name});
  final _GroupRef group;
  final String name;

  @override
  State<_LedGroupNotice> createState() => _LedGroupNoticeState();
}

class _LedGroupNoticeState extends State<_LedGroupNotice> {
  late final _requests = widget.group.collection('joinRequests').snapshots();

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _requests,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Text(
          'Anfragen für „${widget.name}“ konnten nicht geladen werden.',
        );
      }
      final count = snapshot.data?.size ?? 0;
      if (count == 0) return const SizedBox.shrink();
      return Card(
        child: ListTile(
          leading: const Icon(Icons.group_add_outlined),
          title: Text('Beitrittsanfragen ($count)'),
          subtitle: Text(widget.name),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _openGroup(context, widget.group),
        ),
      );
    },
  );
}
