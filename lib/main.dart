import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  String? initError;
  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 10));
  } catch (e) {
    initError = e.toString();
  }

  runApp(NadeemApp(initError: initError));
}

class NadeemApp extends StatelessWidget {
  final String? initError;
  const NadeemApp({super.key, this.initError});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'نديم',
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
          centerTitle: false,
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
          'avatarUrl': '',
          'bio': 'مرحباً بك في نديم',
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
                    Icons.forum_rounded,
                    size: 64,
                    color: Color(0xFF008080),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'نديم',
                    style: TextStyle(
                      fontSize: 28,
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

class MediaUploadHelper {
  static final ImagePicker _picker = ImagePicker();

  static Future<XFile?> pickImage() async {
    return _picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
  }

  static Future<XFile?> pickVideo() async {
    return _picker.pickVideo(source: ImageSource.gallery);
  }

  static Future<String> uploadFile({
    required File file,
    required String storagePath,
  }) async {
    final ref = FirebaseStorage.instance.ref().child(storagePath);
    await ref.putFile(file);
    return ref.getDownloadURL();
  }
}

class VideoPostPlayer extends StatefulWidget {
  final String url;
  const VideoPostPlayer({super.key, required this.url});

  @override
  State<VideoPostPlayer> createState() => _VideoPostPlayerState();
}

class _VideoPostPlayerState extends State<VideoPostPlayer> {
  late VideoPlayerController _controller;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize().then((_) {
        if (mounted) {
          setState(() => _initialized = true);
        }
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized) {
      return const SizedBox(
        height: 200,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return GestureDetector(
      onTap: () {
        setState(() {
          _controller.value.isPlaying
              ? _controller.pause()
              : _controller.play();
        });
      },
      child: Stack(
        alignment: Alignment.center,
        children: [
          AspectRatio(
            aspectRatio: _controller.value.aspectRatio == 0
                ? 16 / 9
                : _controller.value.aspectRatio,
            child: VideoPlayer(_controller),
          ),
          if (!_controller.value.isPlaying)
            Container(
              decoration: const BoxDecoration(
                color: Colors.black45,
                shape: BoxShape.circle,
              ),
              padding: const EdgeInsets.all(10),
              child: const Icon(
                Icons.play_arrow,
                color: Colors.white,
                size: 36,
              ),
            ),
        ],
      ),
    );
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

  void _openSettings({
    required BuildContext context,
    required String uid,
    required String email,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: SettingsScreen(uid: uid, email: email),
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
    final avatarUrl = targetData['avatarUrl'] as String? ?? '';
    final bio = targetData['bio'] as String? ?? 'عضو في نديم';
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
                    backgroundImage:
                        avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
                    child: avatarUrl.isEmpty
                        ? Text(
                            targetName.isNotEmpty
                                ? targetName[0].toUpperCase()
                                : 'ن',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                            ),
                          )
                        : null,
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
        final myName = (myData['username'] as String?)?.trim().isNotEmpty == true
            ? myData['username'] as String
            : (currentUser.email ?? 'مستخدم');
        final myAvatar = myData['avatarUrl'] as String? ?? '';

        return DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: Row(
                children: [
                  GestureDetector(
                    onTap: () => _openSettings(
                      context: context,
                      uid: currentUser.uid,
                      email: currentUser.email ?? '',
                    ),
                    child: CircleAvatar(
                      radius: 19,
                      backgroundColor: Colors.white24,
                      backgroundImage:
                          myAvatar.isNotEmpty ? NetworkImage(myAvatar) : null,
                      child: myAvatar.isEmpty
                          ? Text(
                              myName.isNotEmpty
                                  ? myName[0].toUpperCase()
                                  : 'ن',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'نديم',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.settings),
                  tooltip: 'الإعدادات والبروفايل',
                  onPressed: () => _openSettings(
                    context: context,
                    uid: currentUser.uid,
                    email: currentUser.email ?? '',
                  ),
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
              bottom: TabBar(
                indicatorColor: Colors.white,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                tabs: [
                  const Tab(icon: Icon(Icons.dynamic_feed), text: 'المنشورات'),
                  const Tab(icon: Icon(Icons.chat), text: 'الدردشات'),
                  Tab(
                    child: StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('users')
                          .doc(currentUser.uid)
                          .collection('notifications')
                          .where('isRead', isEqualTo: false)
                          .snapshots(),
                      builder: (context, notifSnap) {
                        final unread = notifSnap.data?.docs.length ?? 0;
                        return Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.notifications_outlined, size: 20),
                            const SizedBox(width: 4),
                            const Text('الإشعارات'),
                            if (unread > 0) ...[
                              const SizedBox(width: 4),
                              Container(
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
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                FeedAndStoriesTab(
                  currentUid: currentUser.uid,
                  myName: myName,
                  myAvatar: myAvatar,
                  blockedUsers: blockedUsers,
                  soundEnabled: _soundEnabled,
                  onUserTap: (targetUid) => _showUserQuickActions(
                    context: context,
                    currentUid: currentUser.uid,
                    targetUid: targetUid,
                    myData: myData,
                  ),
                ),
                ChatsSectionTab(
                  currentUid: currentUser.uid,
                  myData: myData,
                  blockedUsers: blockedUsers,
                  soundEnabled: _soundEnabled && publicNotifEnabled,
                  searchController: _searchController,
                  searchQuery: _searchQuery,
                  onOpenPrivateChat: (targetUid, targetName, targetData) =>
                      _openPrivateChat(
                    context: context,
                    currentUid: currentUser.uid,
                    targetUid: targetUid,
                    targetName: targetName,
                    myData: myData,
                    targetData: targetData,
                  ),
                  onSenderTap: (senderUid) => _showUserQuickActions(
                    context: context,
                    currentUid: currentUser.uid,
                    targetUid: senderUid,
                    myData: myData,
                  ),
                ),
                NotificationsScreen(
                  currentUid: currentUser.uid,
                  myData: myData,
                  onOpenChat: (targetUid, targetName, targetData) =>
                      _openPrivateChat(
                    context: context,
                    currentUid: currentUser.uid,
                    targetUid: targetUid,
                    targetName: targetName,
                    myData: myData,
                    targetData: targetData,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class ChatsSectionTab extends StatelessWidget {
  final String currentUid;
  final Map<String, dynamic> myData;
  final List<String> blockedUsers;
  final bool soundEnabled;
  final TextEditingController searchController;
  final String searchQuery;
  final void Function(
    String targetUid,
    String targetName,
    Map<String, dynamic> targetData,
  ) onOpenPrivateChat;
  final void Function(String senderUid) onSenderTap;

  
