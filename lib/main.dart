import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  String? initError;
  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 10));
  } catch (e) {
    initError = e.toString();
  }

  runApp(NadeemChatApp(initError: initError));
}

class NadeemChatApp extends StatelessWidget {
  final String? initError;
  const NadeemChatApp({super.key, this.initError});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'نديم شات',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF008080),
          primary: const Color(0xFF008080),
          secondary: const Color(0xFF20B2AA),
          surface: const Color(0xFFF0FAFA),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF008080),
          foregroundColor: Colors.white,
          centerTitle: true,
        ),
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: initError != null
            ? InitErrorScreen(error: initError!)
            : const AuthGate(),
      ),
    );
  }
}

class InitErrorScreen extends StatelessWidget {
  final String error;
  const InitErrorScreen({super.key, required this.error});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 56, color: Colors.red),
              const SizedBox(height: 12),
              const Text(
                'تعذر تهيئة Firebase',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(error, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasData) {
          return const HomeScreen();
        }
        return const LoginScreen();
      },
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLogin = true;
  bool _loading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showMsg(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty || (!_isLogin && name.isEmpty)) {
      _showMsg('يرجى تعبئة جميع الحقول المطلوبة.');
      return;
    }

    setState(() => _loading = true);
    try {
      final usersCol = FirebaseFirestore.instance.collection('users');

      if (_isLogin) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
        final current = FirebaseAuth.instance.currentUser;
        if (current != null) {
          await usersCol.doc(current.uid).set({
            'email': email,
            'emailLower': email,
            'uid': current.uid,
            'isOnline': true,
            'lastSeen': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      } else {
        final nameLower = name.toLowerCase();

        final existingByEmail = await usersCol
            .where('emailLower', isEqualTo: email)
            .limit(1)
            .get();
        if (existingByEmail.docs.isNotEmpty) {
          _showMsg('هذا البريد الإلكتروني مرتبط بحساب آخر بالفعل.');
          return;
        }

        final existingByName = await usersCol
            .where('usernameLower', isEqualTo: nameLower)
            .limit(1)
            .get();
        if (existingByName.docs.isNotEmpty) {
          _showMsg('اسم المستخدم مستخدم بالفعل، يرجى اختيار اسم آخر.');
          return;
        }

        final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );

        await cred.user!.updateDisplayName(name);

        await usersCol.doc(cred.user!.uid).set({
          'uid': cred.user!.uid,
          'email': email,
          'emailLower': email,
          'username': name,
          'usernameLower': nameLower,
          'bio': 'مرحباً بك في نديم شات',
          'showOnlineStatus': true,
          'allowPrivateMessages': true,
          'soundEnabled': true,
          'publicNotifEnabled': true,
          'privateNotifEnabled': true,
          'isOnline': true,
          'blockedUsers': <String>[],
          'createdAt': FieldValue.serverTimestamp(),
          'lastSeen': FieldValue.serverTimestamp(),
        });
      }
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        _showMsg('البريد الإلكتروني مستخدم بالفعل ولا يمكن ربطه بحساب آخر.');
      } else if (e.code == 'weak-password') {
        _showMsg('كلمة المرور ضعيفة، يرجى استخدام 6 أحرف أو أكثر.');
      } else if (e.code == 'invalid-email') {
        _showMsg('صيغة البريد الإلكتروني غير صحيحة.');
      } else if (e.code == 'user-not-found' ||
          e.code == 'wrong-password' ||
          e.code == 'invalid-credential') {
        _showMsg('البريد الإلكتروني أو كلمة المرور غير صحيحة.');
      } else {
        _showMsg(e.message ?? 'حدث خطأ في المصادقة.');
      }
    } catch (_) {
      _showMsg('تعذر إتمام العملية، تحقق من الاتصال وحاول مجدداً.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE0F7F7),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Card(
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.chat_bubble_rounded,
                    size: 64,
                    color: Color(0xFF008080),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'نديم شات',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF006666),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'حساب واحد فريد لكل بريد إلكتروني واسم مستخدم',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                  const SizedBox(height: 20),
                  if (!_isLogin) ...[
                    TextField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'الاسم الكامل / اسم المستخدم',
                        prefixIcon: Icon(Icons.person_outline),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'البريد الإلكتروني',
                      prefixIcon: Icon(Icons.email_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _passwordController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'كلمة المرور',
                      prefixIcon: Icon(Icons.lock_outline),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF008080),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _loading ? null : _submit,
                      child: _loading
                          ? const CircularProgressIndicator(color: Colors.white)
                          : Text(
                              _isLogin ? 'تسجيل الدخول' : 'إنشاء حساب جديد',
                              style: const TextStyle(fontSize: 16),
                            ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _isLogin = !_isLogin),
                    child: Text(
                      _isLogin
                          ? 'ليس لديك حساب؟ أنشئ حساباً الآن'
                          : 'لديك حساب بالفعل؟ سجّل الدخول',
                      style: const TextStyle(color: Color(0xFF008080)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class NotificationSoundHelper {
  static Future<void> playIncomingAlert() async {
    await SystemSound.play(SystemSoundType.alert);
    await HapticFeedback.lightImpact();
  }

  static Future<void> playSendTick() async {
    await SystemSound.play(SystemSoundType.click);
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  StreamSubscription<QuerySnapshot>? _notifSub;
  bool _initialNotifLoaded = false;
  int _lastUnreadCount = 0;
  bool _soundEnabled = true;
  bool _privateNotifEnabled = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setOnlineStatus(true);
    _listenForIncomingNotifications();
    _searchController.addListener(() {
      setState(() => _searchQuery = _searchController.text.trim().toLowerCase());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notifSub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _listenForIncomingNotifications() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _notifSub = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('notifications')
        .where('isRead', isEqualTo: false)
        .snapshots()
        .listen((snap) async {
      final unreadCount = snap.docs.length;
      if (!_initialNotifLoaded) {
        _initialNotifLoaded = true;
        _lastUnreadCount = unreadCount;
        return;
      }

      if (unreadCount > _lastUnreadCount &&
          _soundEnabled &&
          _privateNotifEnabled) {
        await NotificationSoundHelper.playIncomingAlert();
      }
      _lastUnreadCount = unreadCount;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _setOnlineStatus(true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _setOnlineStatus(false);
    }
  }

  Future<void> _setOnlineStatus(bool online) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
      'isOnline': online,
      'lastSeen': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  String _chatRoomId(String uid1, String uid2) {
    final ids = [uid1, uid2]..sort();
    return '${ids[0]}_${ids[1]}';
  }

  Future<void> _toggleBlockUser(String targetUid, bool currentlyBlocked) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null || targetUid == currentUser.uid) return;

    await FirebaseFirestore.instance
        .collection('users')
        .doc(currentUser.uid)
        .set({
      'blockedUsers': currentlyBlocked
          ? FieldValue.arrayRemove([targetUid])
          : FieldValue.arrayUnion([targetUid]),
    }, SetOptions(merge: true));

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          currentlyBlocked
              ? 'تم إلغاء حظر المستخدم.'
              : 'تم حظر المستخدم وإخفاء رسائله.',
        ),
      ),
    );
  }

  void _openPrivateChat({
    required BuildContext context,
    required String currentUid,
    required String targetUid,
    required String targetName,
    required Map<String, dynamic> myData,
    required Map<String, dynamic> targetData,
  }) {
    final myBlocked = List<String>.from(myData['blockedUsers'] ?? []);
    final targetBlocked = List<String>.from(targetData['blockedUsers'] ?? []);
    final iBlockedTarget = myBlocked.contains(targetUid);
    final targetBlockedMe = targetBlocked.contains(currentUid);
    final allowsPrivate = targetData['allowPrivateMessages'] as bool? ?? true;
    final soundEnabled = myData['soundEnabled'] as bool? ?? true;

    final roomId = _chatRoomId(currentUid, targetUid);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(
              title: Text(targetName),
              actions: [
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert),
                  onSelected: (value) async {
                    if (value == 'block') {
                      await _toggleBlockUser(targetUid, iBlockedTarget);
                      if (context.mounted) Navigator.pop(context);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'block',
                      child: Row(
                        children: [
                          Icon(
                            iBlockedTarget ? Icons.lock_open : Icons.block,
                            color: iBlockedTarget ? Colors.teal : Colors.red,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            iBlockedTarget ? 'إلغاء حظر المستخدم' : 'حظر المستخدم',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            body: ChatRoomView(
              collectionPath: 'private_chats/$roomId/messages',
              title: targetName,
              isPrivate: true,
              recipientUid: targetUid,
              soundEnabled: soundEnabled,
              iBlockedOther: iBlockedTarget,
              otherBlockedMe: targetBlockedMe,
              otherAllowsPrivate: allowsPrivate,
              onToggleBlock: () => _toggleBlockUser(targetUid, iBlockedTarget),
            ),
          ),
        ),
      ),
    );
  }

  void _showUserQuickActions({
    required BuildContext context,
    required String currentUid,
    required String targetUid,
    required Map<String, dynamic> myData,
  }) async {
    if (targetUid == currentUid) return;

    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(targetUid)
        .get();
    if (!context.mounted) return;

    final targetData = doc.data() ?? {};
    final targetName =
        (targetData['username'] as String?)?.trim().isNotEmpty == true
            ? targetData['username'] as String
            : (targetData['email'] as String? ?? 'مستخدم');
    final bio = targetData['bio'] as String? ?? 'عضو في نديم شات';
    final isBlocked =
        List<String>.from(myData['blockedUsers'] ?? []).contains(targetUid);

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: const Color(0xFF008080),
                    child: Text(
                      targetName.isNotEmpty ? targetName[0].toUpperCase() : 'ن',
                      style: const TextStyle(color: Colors.white, fontSize: 18),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          targetName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          bio,
                          style: const TextStyle(color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              ListTile(
                leading: const Icon(
                  Icons.chat_bubble_outline,
                  color: Color(0xFF008080),
                ),
                title: const Text('مراسلة خاصة'),
                onTap: () {
                  Navigator.pop(context);
                  _openPrivateChat(
                    context: context,
                    currentUid: currentUid,
                    targetUid: targetUid,
                    targetName: targetName,
                    myData: myData,
                    targetData: targetData,
                  );
                },
              ),
              ListTile(
                leading: Icon(
                  isBlocked ? Icons.lock_open : Icons.block,
                  color: isBlocked ? Colors.teal : Colors.red,
                ),
                title: Text(isBlocked ? 'إلغاء حظر هذا الشخص' : 'حظر هذا الشخص'),
                onTap: () async {
                  Navigator.pop(context);
                  await _toggleBlockUser(targetUid, isBlocked);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser!;

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .snapshots(),
      builder: (context, mySnapshot) {
        final myData = mySnapshot.data?.data() as Map<String, dynamic>? ??
            <String, dynamic>{};
        final blockedUsers = List<String>.from(myData['blockedUsers'] ?? []);
        _soundEnabled = myData['soundEnabled'] as bool? ?? true;
        _privateNotifEnabled = myData['privateNotifEnabled'] as bool? ?? true;
        final publicNotifEnabled = myData['publicNotifEnabled'] as bool? ?? true;

        return DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('نديم شات'),
              actions: [
                StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('users')
                      .doc(currentUser.uid)
                      .collection('notifications')
                      .where('isRead', isEqualTo: false)
                      .snapshots(),
                  builder: (context, notifSnap) {
                    final unread = notifSnap.data?.docs.length ?? 0;
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.notifications_outlined),
                          tooltip: 'الإشعارات',
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => Directionality(
                                  textDirection: TextDirection.rtl,
                                  child: NotificationsScreen(
                                    currentUid: currentUser.uid,
                                    myData: myData,
                                    onOpenChat: (targetUid, targetName, targetData) {
                                      _openPrivateChat(
                                        context: context,
                                        currentUid: currentUser.uid,
                                        targetUid: targetUid,
                                        targetName: targetName,
                                        myData: myData,
                                        targetData: targetData,
                                      );
                                    },
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        if (unread > 0)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.red,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                unread > 9 ? '+9' : '$unread',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.settings),
                  tooltip: 'الإعدادات والخصوصية',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => Directionality(
                          textDirection: TextDirection.rtl,
                          child: SettingsScreen(
                            uid: currentUser.uid,
                            email: currentUser.email ?? '',
                          ),
                        ),
                      ),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.logout),
                  tooltip: 'تسجيل الخروج',
                  onPressed: () async {
                    await _setOnlineStatus(false);
                    await FirebaseAuth.instance.signOut();
                  },
                ),
              ],
              bottom: const TabBar(
                indicatorColor: Colors.white,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                tabs: [
                  Tab(icon: Icon(Icons.public), text: 'الدردشة العامة'),
                  Tab(icon: Icon(Icons.people), text: 'المحادثات والأشخاص'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                ChatRoomView(
                  collectionPath: 'public_messages',
                  title: 'غرفة الوطن العربي العامة',
                  blockedUsers: blockedUsers,
                  soundEnabled: _soundEnabled && publicNotifEnabled,
                  onSenderTap: (senderUid) => _showUserQuickActions(
                    context: context,
                    currentUid: currentUser.uid,
                    targetUid: senderUid,
                    myData: myData,
                  ),
                ),
                Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'ابحث عن شخص بالاسم أو البريد...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear),
                                  onPressed: () => _searchController.clear(),
                                )
                              : null,
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: StreamBuilder<QuerySnapshot>(
                        stream: FirebaseFirestore.instance
                            .collection('users')
                            .snapshots(),
                        builder: (context, snapshot) {
                          if (!snapshot.hasData) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                          final users = snapshot.data!.docs
                              .where((doc) => doc.id != currentUser.uid)
                              .where((doc) {
                            final data =
                                doc.data() as Map<String, dynamic>? ?? {};
                            if (_searchQuery.isEmpty) return true;
                            final uname =
                                (data['username'] as String? ?? '').toLowerCase();
                            final uemail =
                                (data['email'] as String? ?? '').toLowerCase();
                            return uname.contains(_searchQuery) ||
                                uemail.contains(_searchQuery);
                          }).toList();

                          if (users.isEmpty) {
                            return const Center(
                              child: Text('لا يوجد أعضاء مطابقون للبحث.'),
                            );
                          }

                          return ListView.separated(
                            itemCount: users.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final doc = users[index];
                              final data =
                                  doc.data() as Map<String, dynamic>? ?? {};
                              final displayName =
                                  (data['username'] as String?)
                                              ?.trim()
                                              .isNotEmpty ==
                                          true
                                      ? data['username'] as String
                                      : (data['email'] as String? ?? 'مستخدم');
                              final bio = data['bio'] as String? ??
                                  'اضغط لبدء محادثة خاصة';
                              final showOnline =
                                  data['showOnlineStatus'] as bool? ?? true;
                              final isOnline = showOnline &&
                                  (data['isOnline'] as bool? ?? false);
                              final isBlocked = blockedUsers.contains(doc.id);

                              return ListTile(
                                leading: Stack(
                                  children: [
                                    CircleAvatar(
                                      backgroundColor: const Color(0xFF20B2AA),
                                      child: Text(
                                        displayName.isNotEmpty
                                            ? displayName[0].toUpperCase()
                                            : 'ن',
                                        style: const TextStyle(
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    if (isOnline)
                                      Positioned(
                                        bottom: 0,
                                        right: 0,
                                        child: Container(
                                          width: 11,
                                          height: 11,
                                          decoration: BoxDecoration(
                                            color: Colors.green,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.white,
                                              width: 2,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                title: Text(displayName),
                                subtitle: Text(
                                  isBlocked
                                      ? 'هذا الحساب محظور'
                                      : (isOnline ? 'متصل الآن • $bio' : bio),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: Icon(
                                  isBlocked
                                      ? Icons.block
                                      : Icons.arrow_forward_ios,
                                  size: 16,
                                  color: isBlocked
                                      ? Colors.red
                                      : const Color(0xFF008080),
                                ),
                                onTap: () => _openPrivateChat(
                                  context: context,
                                  currentUid: currentUser.uid,
                                  targetUid: doc.id,
                                  targetName: displayName,
                                  myData: myData,
                                  targetData: data,
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  final String currentUid;
  final Map<String, dynamic> myData;
  final void Function(
    String targetUid,
    String targetName,
    Map<String, dynamic> targetData,
  ) onOpenChat;

  const NotificationsScreen({
    super.key,
    required this.currentUid,
    required this.myData,
    required this.onOpenChat,
  });

  Future<void> _markAllAsRead() async {
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .doc(currentUid)
        .collection('notifications')
        .where('isRead', isEqualTo: false)
        .get();

    for (final doc in snap.docs) {
      await doc.reference.update({'isRead': true});
    }
  }

  Future<void> _clearAll() async {
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .doc(currentUid)
        .collection('notifications')
        .get();

    for (final doc in snap.docs) {
      await doc.reference.delete();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الإشعارات'),
        actions: [
          IconButton(
            icon: const Icon(Icons.done_all),
            tooltip: 'تحديد الكل كمقروء',
            onPressed: _markAllAsRead,
          ),
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined),
            tooltip: 'مسح الإشعارات',
            onPressed: _clearAll,
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(currentUid)
            .collection('notifications')
            .orderBy('timestamp', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.notifications_none,
                    size: 56,
                    color: Colors.black38,
                  ),
                  SizedBox(height: 8),
                  Text(
                    'لا توجد إشعارات حالياً.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            itemCount: docs.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data() as Map<String, dynamic>;
              final isRead = data['isRead'] as bool? ?? false;
              final title = data['title'] as String? ?? 'إشعار جديد';
              final body = data['body'] as String? ?? '';
              final senderId = data['senderId'] as String? ?? '';
              final senderName = data['senderName'] as String? ?? 'مستخدم';

              return ListTile(
                tileColor: isRead ? null : const Color(0xFFE0F7F7),
                leading: CircleAvatar(
                  backgroundColor:
                      isRead ? Colors.teal.shade200 : const Color(0xFF008080),
                  child: const Icon(
                    Icons.chat_bubble_outline,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                title: Text(
                  title,
                  style: TextStyle(
                    fontWeight: isRead ? FontWeight.normal : FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  body,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: isRead
                    ? null
                    : const Icon(Icons.circle, size: 10, color: Colors.teal),
                onTap: () async {
                  await doc.reference.update({'isRead': true});
                  if (senderId.isNotEmpty) {
                    final userDoc = await FirebaseFirestore.instance
                        .collection('users')
                        .doc(senderId)
                        .get();
                    if (context.mounted) {
                      Navigator.pop(context);
                      onOpenChat(
                        senderId,
                        senderName,
                        userDoc.data() ?? <String, dynamic>{},
                      );
                    }
                  }
                },
              );
            },
          );
        },
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  final String uid;
  final String email;

  const SettingsScreen({
    super.key,
    required this.uid,
    required this.email,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _nameController = TextEditingController();
  final _bioController = TextEditingController();
  bool _loadedInitial = false;
  bool _saving = false;
  bool _showOnlineStatus = true;
  bool _allowPrivateMessages = true;
  bool _soundEnabled = true;
  bool _publicNotifEnabled = true;
  bool _privateNotifEnabled = true;
  List<String> _blockedUsers = [];

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _saveProfileAndPrivacy() async {
    final newName = _nameController.text.trim();
    final newBio = _bioController.text.trim();

    if (newName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى إدخال اسم المستخدم.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final usersCol = FirebaseFirestore.instance.collection('users');
      final nameLower = newName.toLowerCase();

      final duplicate = await usersCol
          .where('usernameLower', isEqualTo: nameLower)
          .get();
      final takenByOther = duplicate.docs.any((d) => d.id != widget.uid);

      if (takenByOther) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('اسم المستخدم مستخدم من قِبل شخص آخر.'),
            ),
          );
        }
        return;
      }

      await usersCol.doc(widget.uid).set({
        'username': newName,
        'usernameLower': nameLower,
        'bio': newBio.isEmpty ? 'مرحباً بك في نديم شات' : newBio,
        'showOnlineStatus': _showOnlineStatus,
        'allowPrivateMessages': _allowPrivateMessages,
        'soundEnabled': _soundEnabled,
        'publicNotifEnabled': _publicNotifEnabled,
        'privateNotifEnabled': _privateNotifEnabled,
      }, SetOptions(merge: true));

      await FirebaseAuth.instance.currentUser?.updateDisplayName(newName);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ الإعدادات والأصوات والخصوصية بنجاح.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _unblockUser(String targetUid) async {
    await FirebaseFirestore.instance.collection('users').doc(widget.uid).set({
      'blockedUsers': FieldValue.arrayRemove([targetUid]),
    }, SetOptions(merge: true));

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إلغاء الحظر.')),
      );
    }
  }

  Future<void> _confirmLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تسجيل الخروج'),
          content: const Text('هل أنت متأكد من رغبتك في تسجيل الخروج من حسابك؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('خروج'),
            ),
          ],
        ),
      ),
    );

    if (confirm == true) {
      await FirebaseFirestore.instance.collection('users').doc(widget.uid).set({
        'isOnline': false,
        'lastSeen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await FirebaseAuth.instance.signOut();
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات والخصوصية')),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(widget.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snapshot.data!.data() as Map<String, dynamic>? ??
              <String, dynamic>{};

          if (!_loadedInitial) {
            _nameController.text =
                data['username'] as String? ?? widget.email.split('@').first;
            _bioController.text =
                data['bio'] as String? ?? 'مرحباً بك في نديم شات';
            _showOnlineStatus = data['showOnlineStatus'] as bool? ?? true;
            _allowPrivateMessages =
                data['allowPrivateMessages'] as bool? ?? true;
            _soundEnabled = data['soundEnabled'] as bool? ?? true;
            _publicNotifEnabled = data['publicNotifEnabled'] as bool? ?? true;
            _privateNotifEnabled = data['privateNotifEnabled'] as bool? ?? true;
            _loadedInitial = true;
          }

          _blockedUsers = List<String>.from(data['blockedUsers'] ?? []);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'الملف الشخصي والهوية',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF006666),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'اسم المستخدم الفريد',
                  prefixIcon: Icon(Icons.badge_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _bioController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'النبذة التعريفية',
                  prefixIcon: Icon(Icons.info_outline),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading:
                    const Icon(Icons.verified_user, color: Color(0xFF008080)),
                title: const Text('البريد الإلكتروني المرتبط بالحساب'),
                subtitle: Text(
                  '${widget.email} • غير قابل للربط بأكثر من حساب',
                ),
              ),
              const Divider(height: 28),
              const Text(
                'الأصوات والإشعارات',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF006666),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('أصوات الإشعارات والرسائل'),
                subtitle: const Text('تشغيل نغمة تنبيه عند وصول أو إرسال رسالة'),
                value: _soundEnabled,
                onChanged: (val) async {
                  setState(() => _soundEnabled = val);
                  if (val) {
                    await NotificationSoundHelper.playIncomingAlert();
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.volume_up, color: Color(0xFF008080)),
                title: const Text('تجربة صوت الإشعار'),
                subtitle: const Text('اضغط لسماع نغمة تنبيه الرسائل'),
                onTap: () => NotificationSoundHelper.playIncomingAlert(),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('إشعارات المحادثات الخاصة'),
                subtitle: const Text('تنبيه فوري عند وصول رسالة خاصة جديدة'),
                value: _privateNotifEnabled,
                onChanged: (val) => setState(() => _privateNotifEnabled = val),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('إشعارات الدردشة العامة'),
                subtitle: const Text('صوت تنبيه للرسائل الجديدة في الغرفة العامة'),
                value: _publicNotifEnabled,
                onChanged: (val) => setState(() => _publicNotifEnabled = val),
              ),
              const Divider(height: 28),
              const Text(
                'الخصوصية والظهور',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF006666),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('إظهار حالة الاتصال'),
                subtitle: const Text('السماح للآخرين برؤية متى تكون متصلاً'),
                value: _showOnlineStatus,
                onChanged: (val) => setState(() => _showOnlineStatus = val),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('السماح بالمحادثات الخاصة'),
                subtitle: const Text('استقبال رسائل خاصة من الأعضاء'),
                value: _allowPrivateMessages,
                onChanged: (val) => setState(() => _allowPrivateMessages = val),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 46,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF008080),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _saving ? null : _saveProfileAndPrivacy,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.save),
                  label: const Text('حفظ التغييرات'),
                ),
              ),
              const Divider(height: 28),
              Text(
                'الحسابات المحظورة (${_blockedUsers.length})',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF006666),
                ),
              ),
              const SizedBox(height: 8),
              if (_blockedUsers.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'لا توجد حسابات محظورة حالياً.',
                    style: TextStyle(color: Colors.black54),
                  ),
                )
              else
                ..._blockedUsers.map(
                  (blockedUid) => FutureBuilder<DocumentSnapshot>(
                    future: FirebaseFirestore.instance
                        .collection('users')
                        .doc(blockedUid)
                        .get(),
                    builder: (context, bSnap) {
                      final bData =
                          bSnap.data?.data() as Map<String, dynamic>? ?? {};
                      final bName = (bData['username'] as String?)
                                  ?.trim()
                                  .isNotEmpty ==
                              true
                          ? bData['username'] as String
                          : (bData['email'] as String? ?? blockedUid);
                      return ListTile(
                        leading: const Icon(Icons.block, color: Colors.red),
                        title: Text(bName),
                        trailing: TextButton(
                          onPressed: () => _unblockUser(blockedUid),
                          child: const Text('إلغاء الحظر'),
                        ),
                      );
                    },
                  ),
                ),
              const Divider(height: 28),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: _confirmLogout,
                icon: const Icon(Icons.logout),
                label: const Text('تسجيل الخروج'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class ChatRoomView extends StatefulWidget {
  final String collectionPath;
  final String title;
  final bool isPrivate;
  final String? recipientUid;
  final bool soundEnabled;
  final List<String> blockedUsers;
  final bool iBlockedOther;
  final bool otherBlockedMe;
  final bool otherAllowsPrivate;
  final void Function(String senderUid)? onSenderTap;
  final VoidCallback? onToggleBlock;

  const ChatRoomView({
    super.key,
    required this.collectionPath,
    required this.title,
    this.isPrivate = false,
    this.recipientUid,
    this.soundEnabled = true,
    this.blockedUsers = const [],
    this.iBlockedOther = false,
    this.otherBlockedMe = false,
    this.otherAllowsPrivate = true,
    this.onSenderTap,
    this.onToggleBlock,
  });

  @override
  State<ChatRoomView> createState() => _ChatRoomViewState();
}

class _ChatRoomViewState extends State<ChatRoomView> {
  final _msgController = TextEditingController();
  String? _lastSeenDocId;

  @override
  void dispose() {
    _msgController.dispose();
    super.dispose();
  }

  bool get _canSend {
    if (!widget.isPrivate) return true;
    return !widget.iBlockedOther &&
        !widget.otherBlockedMe &&
        widget.otherAllowsPrivate;
  }

  String get _blockedReason {
    if (widget.iBlockedOther) {
      return 'لقد قمت بحظر هذا المستخدم. ألغِ الحظر لإرسال الرسائل.';
    }
    if (widget.otherBlockedMe) {
      return 'لا يمكنك إرسال رسائل لهذا الحساب حالياً.';
    }
    if (!widget.otherAllowsPrivate) {
      return 'هذا المستخدم أوقف استقبال المحادثات الخاصة.';
    }
    return '';
  }

  Future<void> _sendMessage() async {
    if (!_canSend) return;
    final text = _msgController.text.trim();
    if (text.isEmpty) return;

    final user = FirebaseAuth.instance.currentUser!;
    _msgController.clear();

    if (widget.soundEnabled) {
      await NotificationSoundHelper.playSendTick();
    }

    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();
    final userData = userDoc.data() ?? {};
    final senderName =
        (userData['username'] as String?)?.trim().isNotEmpty == true
            ? userData['username'] as String
            : (user.displayName?.trim().isNotEmpty == true
                ? user.displayName!
                : (user.email ?? 'مستخدم'));

    await FirebaseFirestore.instance.collection(widget.collectionPath).add({
      'text': text,
      'senderId': user.uid,
      'senderName': senderName,
      'senderEmail': user.email ?? 'مستخدم',
      'timestamp': FieldValue.serverTimestamp(),
    });

    if (widget.isPrivate &&
        widget.recipientUid != null &&
        widget.recipientUid != user.uid) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.recipientUid)
          .collection('notifications')
          .add({
        'title': 'رسالة خاصة من $senderName',
        'body': text,
        'senderId': user.uid,
        'senderName': senderName,
        'isRead': false,
        'timestamp': FieldValue.serverTimestamp(),
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = FirebaseAuth.instance.currentUser!.uid;

    return Column(
      children: [
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection(widget.collectionPath)
                .orderBy('timestamp', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final docs = snapshot.data!.docs.where((d) {
                final data = d.data() as Map<String, dynamic>;
                final senderId = data['senderId'] as String? ?? '';
                if (!widget.isPrivate &&
                    widget.blockedUsers.contains(senderId)) {
                  return false;
                }
                return true;
              }).toList();

              if (docs.isNotEmpty) {
                final newest = docs.first;
                final newestData = newest.data() as Map<String, dynamic>;
                final newestSender = newestData['senderId'] as String? ?? '';
                if (_lastSeenDocId != null &&
                    _lastSeenDocId != newest.id &&
                    newestSender != currentUid &&
                    widget.soundEnabled) {
                  NotificationSoundHelper.playIncomingAlert();
                }
                _lastSeenDocId = newest.id;
              }

              return ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(12),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final data = docs[index].data() as Map<String, dynamic>;
                  final senderId = data['senderId'] as String? ?? '';
                  final isMe = senderId == currentUid;
                  final label =
                      (data['senderName'] as String?)?.trim().isNotEmpty == true
                          ? data['senderName'] as String
                          : (data['senderEmail'] as String? ?? '');

                  return Align(
                    alignment:
                        isMe ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isMe
                            ? const Color(0xFF008080)
                            : const Color(0xFFD5F3F3),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!isMe)
                            GestureDetector(
                              onTap:
                                  widget.onSenderTap == null || senderId.isEmpty
                                      ? null
                                      : () => widget.onSenderTap!(senderId),
                              child: Text(
                                label,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF005555),
                                ),
                              ),
                            ),
                          Text(
                            data['text'] ?? '',
                            style: TextStyle(
                              color: isMe ? Colors.white : Colors.black87,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        if (!_canSend)
          Container(
            width: double.infinity,
            color: const Color(0xFFFFEBEE),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _blockedReason,
                    style: const TextStyle(color: Colors.red, fontSize: 13),
                  ),
                ),
                if (widget.iBlockedOther && widget.onToggleBlock != null)
                  TextButton(
                    onPressed: widget.onToggleBlock,
                    child: const Text('إلغاء الحظر'),
                  ),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            color: Colors.white,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _msgController,
                    decoration: InputDecoration(
                      hintText: 'اكتب رسالتك هنا...',
                      filled: true,
                      fillColor: const Color(0xFFF0FAFA),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                CircleAvatar(
                  backgroundColor: const Color(0xFF008080),
                  child: IconButton(
                    icon: const Icon(Icons.send, color: Colors.white),
                    onPressed: _sendMessage,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
