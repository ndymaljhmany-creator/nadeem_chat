import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  String? initError;
  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 10));
  } catch (e) {
    initError = e.toString();
  }

  await LocalNotificationService.initialize();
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
          'showLastSeen': true,
          'showTypingStatus': true,
          'autoSaveMedia': false,
          'subscriberBadgeEnabled': true,
          'allowPrivateMessages': true,
          'soundEnabled': true,
          'notifTone': 'classic',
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
  static final AudioPlayer _player = AudioPlayer();

  static Future<void> playIncomingAlert({String tone = 'classic'}) async {
    try {
      if (tone == 'chime') {
        await HapticFeedback.mediumImpact();
        await SystemSound.play(SystemSoundType.click);
      } else if (tone == 'gentle') {
        await HapticFeedback.selectionClick();
        await SystemSound.play(SystemSoundType.click);
      } else {
        await HapticFeedback.lightImpact();
        await SystemSound.play(SystemSoundType.alert);
      }
    } catch (error, stackTrace) {
      debugPrint('Incoming sound playback failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (fallbackError) {
        debugPrint('Fallback alert playback failed: $fallbackError');
      }
    }
  }

  static Future<void> playSendTick() async {
    try {
      await _player.stop();
      await SystemSound.play(SystemSoundType.click);
    } catch (error, stackTrace) {
      debugPrint('Send sound playback failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }
}

String _firebaseFailureMessage(Object error, String action) {
  if (error is FirebaseException) {
    if (error.code == 'permission-denied') {
      return 'رفضت قواعد Firebase $action. تحقق من صلاحيات Firestore وFirebase Storage.';
    }
    if (error.code == 'unavailable' || error.code == 'deadline-exceeded') {
      return 'تعذر $action بسبب الاتصال. تحقق من الإنترنت وحاول مجدداً.';
    }
    if (error.code == 'unauthenticated') {
      return 'انتهت جلسة الدخول. سجّل الدخول مجدداً ثم أعد المحاولة.';
    }
    return 'تعذر $action (رمز الخطأ: ${error.code}).';
  }
  return 'تعذر $action بسبب خطأ غير متوقع. حاول مجدداً.';
}

class LocalNotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'nadeem_messages',
    'الرسائل والإشعارات',
    description: 'تنبيهات الرسائل والإشعارات الجديدة',
    importance: Importance.high,
    playSound: true,
    enableVibration: true,
  );
  static const AndroidNotificationChannel _silentChannel =
      AndroidNotificationChannel(
    'nadeem_messages_silent',
    'الرسائل والإشعارات بدون صوت',
    description: 'تنبيهات الرسائل عند إيقاف الصوت',
    importance: Importance.high,
    playSound: false,
    enableVibration: true,
  );
  static bool _initialized = false;

  static Future<void> initialize() async {
    try {
      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(_channel);
      await android?.createNotificationChannel(_silentChannel);
      _initialized = true;
    } catch (error, stackTrace) {
      debugPrint('Local notification initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  static Future<bool> requestPermission() async {
    if (!_initialized) await initialize();
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? false;
    } catch (error, stackTrace) {
      debugPrint('Notification permission request failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  static Future<void> show({
    required int id,
    required String title,
    required String body,
    bool playSound = true,
  }) async {
    if (!_initialized) return;
    try {
      await _plugin.show(
        id,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            playSound ? 'nadeem_messages' : 'nadeem_messages_silent',
            'الرسائل والإشعارات',
            channelDescription: 'تنبيهات الرسائل والإشعارات الجديدة',
            importance: Importance.high,
            priority: Priority.high,
            playSound: playSound,
          ),
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('Displaying local notification failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }
}

class MediaUploadHelper {
  static final ImagePicker _picker = ImagePicker();

  static Future<XFile?> pickImage({
    ImageSource source = ImageSource.gallery,
  }) async {
    return _picker.pickImage(source: source, imageQuality: 80);
  }

  static Future<XFile?> pickVideo({
    ImageSource source = ImageSource.gallery,
  }) async {
    return _picker.pickVideo(source: source);
  }

  static Future<String> uploadFile({
    required File file,
    required String storagePath,
  }) async {
    final ref = FirebaseStorage.instance.ref().child(storagePath);
    await ref.putFile(file);
    return ref.getDownloadURL();
  }

  static Future<File?> autoSaveMediaToLocalFolder({
    required String url,
    required String mediaType,
  }) async {
    if (url.isEmpty) return null;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final saveDir = Directory('${dir.path}/NadeemMedia');
      if (!await saveDir.exists()) {
        await saveDir.create(recursive: true);
      }
      final ext = mediaType == 'video'
          ? 'mp4'
          : (mediaType == 'audio' ? 'm4a' : 'jpg');
      final fileName =
          'nadeem_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final targetFile = File('${saveDir.path}/$fileName');
      if (await targetFile.exists()) return targetFile;

      final httpClient = HttpClient();
      try {
        final request = await httpClient.getUrl(Uri.parse(url));
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) {
          throw HttpException(
            'Media download returned HTTP ${response.statusCode}.',
            uri: Uri.parse(url),
          );
        }
        final bytes = await consolidateHttpClientResponseBytes(response);
        await targetFile.writeAsBytes(bytes);
        return targetFile;
      } finally {
        httpClient.close(force: true);
      }
    } catch (error, stackTrace) {
      debugPrint('Automatic media save failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
    return null;
  }
}

class AudioMessagePlayer extends StatefulWidget {
  final String url;
  final bool isMe;
  const AudioMessagePlayer({super.key, required this.url, required this.isMe});

  @override
  State<AudioMessagePlayer> createState() => _AudioMessagePlayerState();
}

class _AudioMessagePlayerState extends State<AudioMessagePlayer> {
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _audioPlayer.onPlayerStateChanged.listen((state) {
      if (mounted) {
        setState(() => _playing = state == PlayerState.playing);
      }
    });
    _audioPlayer.onPositionChanged.listen((pos) {
      if (mounted) setState(() => _position = pos);
    });
    _audioPlayer.onDurationChanged.listen((dur) {
      if (mounted) setState(() => _duration = dur);
    });
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    if (_playing) {
      await _audioPlayer.pause();
    } else {
      await _audioPlayer.play(UrlSource(widget.url));
    }
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.isMe ? Colors.white : const Color(0xFF006666);
    final maxMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds.toDouble()
        : 1.0;
    final curMs = _position.inMilliseconds
        .clamp(0, _duration.inMilliseconds > 0 ? _duration.inMilliseconds : 1)
        .toDouble();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(_playing ? Icons.pause_circle : Icons.play_circle, color: fg),
          onPressed: _togglePlay,
        ),
        SizedBox(
          width: 120,
          child: Slider(
            value: curMs,
            max: maxMs,
            activeColor: fg,
            inactiveColor: fg.withOpacity(0.3),
            onChanged: (v) async {
              await _audioPlayer.seek(Duration(milliseconds: v.toInt()));
            },
          ),
        ),
        Text(
          _fmt(_playing ? _position : _duration),
          style: TextStyle(fontSize: 11, color: fg),
        ),
      ],
    );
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
  String _notifTone = 'classic';
  bool _privateNotifEnabled = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(LocalNotificationService.requestPermission());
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

      final added = snap.docChanges
          .where((change) => change.type == DocumentChangeType.added)
          .toList();
      if (unreadCount > _lastUnreadCount &&
          added.isNotEmpty &&
          _privateNotifEnabled) {
        final notification = added.last.doc.data() as Map<String, dynamic>;
        await LocalNotificationService.show(
          id: DateTime.now().microsecondsSinceEpoch % 2147483647,
          title: notification['title'] as String? ?? 'إشعار جديد',
          body: notification['body'] as String? ?? 'لديك تحديث جديد في نديم.',
          playSound: _soundEnabled,
        );
      }
      _lastUnreadCount = unreadCount;
    }, onError: (Object error, StackTrace stackTrace) {
      debugPrint('Notification listener failed: $error');
      debugPrintStack(stackTrace: stackTrace);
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
    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'isOnline': online,
        'lastSeen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (error, stackTrace) {
      debugPrint('Updating online status failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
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
    final notifTone = myData['notifTone'] as String? ?? 'classic';
    final autoSaveMedia = myData['autoSaveMedia'] as bool? ?? false;
    final shareTyping = myData['showTypingStatus'] as bool? ?? true;
    final showTargetLastSeen = targetData['showLastSeen'] as bool? ?? true;
    final showTargetOnline = targetData['showOnlineStatus'] as bool? ?? true;

    final roomId = _chatRoomId(currentUid, targetUid);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: StatefulBuilder(
            builder: (ctx, setChatBarState) {
              return Scaffold(
                appBar: AppBar(
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(targetName, style: const TextStyle(fontSize: 17)),
                      StreamBuilder<DocumentSnapshot>(
                        stream: FirebaseFirestore.instance
                            .collection('users')
                            .doc(targetUid)
                            .snapshots(),
                        builder: (context, tSnap) {
                          final tData =
                              tSnap.data?.data() as Map<String, dynamic>? ??
                                  targetData;
                          final isTypingToMe =
                              tData['typingTo'] == currentUid &&
                                  (tData['showTypingStatus'] as bool? ?? true);
                          final online = showTargetOnline &&
                              (tData['isOnline'] as bool? ?? false);

                          if (isTypingToMe) {
                            return const Text(
                              'جاري الكتابة...',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.amberAccent,
                              ),
                            );
                          }
                          if (online) {
                            return const Text(
                              'متصل الآن',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white70,
                              ),
                            );
                          }
                          if (showTargetLastSeen && tData['lastSeen'] != null) {
                            return const Text(
                              'آخر ظهور مؤخراً',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white70,
                              ),
                            );
                          }
                          return const SizedBox.shrink();
                        },
                      ),
                    ],
                  ),
                  actions: [
                    IconButton(
                      icon: Icon(
                        iBlockedTarget ? Icons.lock_open : Icons.block,
                        color: iBlockedTarget ? Colors.amber : Colors.white,
                      ),
                      tooltip:
                          iBlockedTarget ? 'إلغاء حظر المستخدم' : 'حظر المستخدم',
                      onPressed: () async {
                        await _toggleBlockUser(targetUid, iBlockedTarget);
                        setChatBarState(() {});
                      },
                    ),
                  ],
                ),
                body: ChatRoomView(
                  collectionPath: 'private_chats/$roomId/messages',
                  title: targetName,
                  isPrivate: true,
                  recipientUid: targetUid,
                  soundEnabled: soundEnabled,
                  notifTone: notifTone,
                  autoSaveMedia: autoSaveMedia,
                  shareTypingStatus: shareTyping,
                  iBlockedOther: iBlockedTarget,
                  otherBlockedMe: targetBlockedMe,
                  otherAllowsPrivate: allowsPrivate,
                  onToggleBlock: () async {
                    await _toggleBlockUser(targetUid, iBlockedTarget);
                    setChatBarState(() {});
                  },
                ),
              );
            },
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
        _notifTone = myData['notifTone'] as String? ?? 'classic';
        _privateNotifEnabled = myData['privateNotifEnabled'] as bool? ?? true;
        final publicNotifEnabled = myData['publicNotifEnabled'] as bool? ?? true;
        final autoSaveMedia = myData['autoSaveMedia'] as bool? ?? false;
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
                  notifTone: _notifTone,
                  autoSaveMedia: autoSaveMedia,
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
                  onToggleBlock: _toggleBlockUser,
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
  final String notifTone;
  final bool autoSaveMedia;
  final TextEditingController searchController;
  final String searchQuery;
  final void Function(
    String targetUid,
    String targetName,
    Map<String, dynamic> targetData,
  ) onOpenPrivateChat;
  final void Function(String senderUid) onSenderTap;
  final Future<void> Function(String targetUid, bool currentlyBlocked)
      onToggleBlock;

  const ChatsSectionTab({
    super.key,
    required this.currentUid,
    required this.myData,
    required this.blockedUsers,
    required this.soundEnabled,
    required this.notifTone,
    required this.autoSaveMedia,
    required this.searchController,
    required this.searchQuery,
    required this.onOpenPrivateChat,
    required this.onSenderTap,
    required this.onToggleBlock,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
          child: Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFF008080),
                child: Icon(Icons.public, color: Colors.white),
              ),
              title: const Text(
                'غرفة الدردشة العامة',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('تحدث مع أعضاء نديم في الغرفة العامة'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Directionality(
                      textDirection: TextDirection.rtl,
                      child: Scaffold(
                        appBar: AppBar(title: const Text('غرفة الدردشة العامة')),
                        body: ChatRoomView(
                          collectionPath: 'public_messages',
                          title: 'غرفة الدردشة العامة',
                          blockedUsers: blockedUsers,
                          soundEnabled: soundEnabled,
                          notifTone: notifTone,
                          autoSaveMedia: autoSaveMedia,
                          onSenderTap: onSenderTap,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: TextField(
            controller: searchController,
            decoration: InputDecoration(
              hintText: 'ابحث عن شخص بالاسم أو البريد...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => searchController.clear(),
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
            stream: FirebaseFirestore.instance.collection('users').snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final users = snapshot.data!.docs
                  .where((doc) => doc.id != currentUid)
                  .where((doc) {
                final data = doc.data() as Map<String, dynamic>? ?? {};
                if (searchQuery.isEmpty) return true;
                final uname =
                    (data['username'] as String? ?? '').toLowerCase();
                final uemail = (data['email'] as String? ?? '').toLowerCase();
                return uname.contains(searchQuery) ||
                    uemail.contains(searchQuery);
              }).toList();

              if (users.isEmpty) {
                return const Center(
                  child: Text('لا يوجد أعضاء مطابقون للبحث.'),
                );
              }

              return ListView.separated(
                itemCount: users.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final doc = users[index];
                  final data = doc.data() as Map<String, dynamic>? ?? {};
                  final displayName =
                      (data['username'] as String?)?.trim().isNotEmpty == true
                          ? data['username'] as String
                          : (data['email'] as String? ?? 'مستخدم');
                  final avatarUrl = data['avatarUrl'] as String? ?? '';
                  final bio =
                      data['bio'] as String? ?? 'اضغط لبدء محادثة خاصة';
                  final showOnline = data['showOnlineStatus'] as bool? ?? true;
                  final isOnline =
                      showOnline && (data['isOnline'] as bool? ?? false);
                  final isBlocked = blockedUsers.contains(doc.id);

                  return ListTile(
                    leading: Stack(
                      children: [
                        CircleAvatar(
                          backgroundColor: const Color(0xFF20B2AA),
                          backgroundImage:
                              avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
                          child: avatarUrl.isEmpty
                              ? Text(
                                  displayName.isNotEmpty
                                      ? displayName[0].toUpperCase()
                                      : 'ن',
                                  style: const TextStyle(color: Colors.white),
                                )
                              : null,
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
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(
                            isBlocked ? Icons.lock_open : Icons.block,
                            color: isBlocked ? Colors.teal : Colors.redAccent,
                            size: 20,
                          ),
                          tooltip: isBlocked ? 'إلغاء الحظر' : 'حظر',
                          onPressed: () => onToggleBlock(doc.id, isBlocked),
                        ),
                        const Icon(Icons.arrow_forward_ios, size: 15),
                      ],
                    ),
                    onTap: () => onOpenPrivateChat(doc.id, displayName, data),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class FeedAndStoriesTab extends StatefulWidget {
  final String currentUid;
  final String myName;
  final String myAvatar;
  final List<String> blockedUsers;
  final bool soundEnabled;
  final void Function(String targetUid) onUserTap;

  const FeedAndStoriesTab({
    super.key,
    required this.currentUid,
    required this.myName,
    required this.myAvatar,
    required this.blockedUsers,
    required this.soundEnabled,
    required this.onUserTap,
  });

  @override
  State<FeedAndStoriesTab> createState() => _FeedAndStoriesTabState();
}

class _FeedAndStoriesTabState extends State<FeedAndStoriesTab> {
  bool _uploading = false;

  Future<void> _createPostDialog() async {
    final textController = TextEditingController();
    String mediaType = 'none';
    XFile? pickedFile;
    String? validationMessage;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'إنشاء منشور جديد',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: textController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'بماذا تفكر؟ اكتب منشورك هنا...',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (validationMessage != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    validationMessage!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        final img = await MediaUploadHelper.pickImage(
                          source: ImageSource.gallery,
                        );
                        if (img != null) {
                          setModalState(() {
                            pickedFile = img;
                            mediaType = 'image';
                          });
                        }
                      },
                      icon: const Icon(Icons.image),
                      label: const Text('صورة'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final img = await MediaUploadHelper.pickImage(
                          source: ImageSource.camera,
                        );
                        if (img != null) {
                          setModalState(() {
                            pickedFile = img;
                            mediaType = 'image';
                          });
                        }
                      },
                      icon: const Icon(Icons.camera_alt),
                      label: const Text('كاميرا'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final vid = await MediaUploadHelper.pickVideo(
                          source: ImageSource.gallery,
                        );
                        if (vid != null) {
                          setModalState(() {
                            pickedFile = vid;
                            mediaType = 'video';
                          });
                        }
                      },
                      icon: const Icon(Icons.videocam),
                      label: const Text('فيديو'),
                    ),
                  ],
                ),
                if (pickedFile != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'تم اختيار ${mediaType == 'video' ? 'فيديو' : 'صورة'}: ${pickedFile!.name}',
                    style: const TextStyle(fontSize: 12, color: Colors.teal),
                  ),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF008080),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () async {
                      final caption = textController.text.trim();
                      if (caption.isEmpty && pickedFile == null) {
                        setModalState(() {
                          validationMessage = 'اكتب نصاً أو أرفق صورة/فيديو.';
                        });
                        return;
                      }
                      Navigator.pop(ctx);
                      await _publishPost(
                        caption: caption,
                        mediaType: mediaType,
                        file: pickedFile,
                      );
                    },
                    child: const Text('نشر الآن'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    textController.dispose();
  }

  Future<void> _publishPost({
    required String caption,
    required String mediaType,
    XFile? file,
  }) async {
    if (_uploading) return;
    setState(() => _uploading = true);
    try {
      String mediaUrl = '';
      if (file != null) {
        final ext = mediaType == 'video' ? 'mp4' : 'jpg';
        mediaUrl = await MediaUploadHelper.uploadFile(
          file: File(file.path),
          storagePath:
              'posts/${widget.currentUid}_${DateTime.now().millisecondsSinceEpoch}.$ext',
        );
      }

      await FirebaseFirestore.instance.collection('posts').add({
        'authorId': widget.currentUid,
        'authorName': widget.myName,
        'authorAvatar': widget.myAvatar,
        'text': caption,
        'mediaType': mediaType,
        'mediaUrl': mediaUrl,
        'reactions': <String, String>{},
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (widget.soundEnabled) {
        await NotificationSoundHelper.playSendTick();
      }
    } catch (error, stackTrace) {
      debugPrint('Publishing post failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_firebaseFailureMessage(error, 'نشر المنشور')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _addStoryDialog() async {
    final captionController = TextEditingController();
    String mediaType = 'text';
    XFile? pickedFile;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'إضافة قصة ستوري',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: captionController,
                  decoration: const InputDecoration(
                    hintText: 'نص أو تعليق القصة...',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        final img = await MediaUploadHelper.pickImage(
                          source: ImageSource.gallery,
                        );
                        if (img != null) {
                          setModalState(() {
                            pickedFile = img;
                            mediaType = 'image';
                          });
                        }
                      },
                      icon: const Icon(Icons.image),
                      label: const Text('ستوري صورة'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final img = await MediaUploadHelper.pickImage(
                          source: ImageSource.camera,
                        );
                        if (img != null) {
                          setModalState(() {
                            pickedFile = img;
                            mediaType = 'image';
                          });
                        }
                      },
                      icon: const Icon(Icons.camera_alt),
                      label: const Text('تصوير ستوري'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final vid = await MediaUploadHelper.pickVideo(
                          source: ImageSource.gallery,
                        );
                        if (vid != null) {
                          setModalState(() {
                            pickedFile = vid;
                            mediaType = 'video';
                          });
                        }
                      },
                      icon: const Icon(Icons.videocam),
                      label: const Text('ستوري فيديو'),
                    ),
                  ],
                ),
                if (pickedFile != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'الملف المختار: ${pickedFile!.name}',
                      style: const TextStyle(fontSize: 12, color: Colors.teal),
                    ),
                  ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF008080),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () async {
                      final caption = captionController.text.trim();
                      if (caption.isEmpty && pickedFile == null) return;
                      Navigator.pop(ctx);
                      await _publishStory(
                        caption: caption,
                        mediaType: mediaType,
                        file: pickedFile,
                      );
                    },
                    child: const Text('نشر الستوري'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _publishStory({
    required String caption,
    required String mediaType,
    XFile? file,
  }) async {
    setState(() => _uploading = true);
    try {
      String mediaUrl = '';
      if (file != null) {
        final ext = mediaType == 'video' ? 'mp4' : 'jpg';
        mediaUrl = await MediaUploadHelper.uploadFile(
          file: File(file.path),
          storagePath:
              'stories/${widget.currentUid}_${DateTime.now().millisecondsSinceEpoch}.$ext',
        );
      }

      await FirebaseFirestore.instance.collection('stories').add({
        'authorId': widget.currentUid,
        'authorName': widget.myName,
        'authorAvatar': widget.myAvatar,
        'caption': caption,
        'mediaType': mediaType,
        'mediaUrl': mediaUrl,
        'reactions': <String, String>{},
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (error, stackTrace) {
      debugPrint('Publishing story failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_firebaseFailureMessage(error, 'نشر القصة')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _toggleReaction({
    required DocumentReference docRef,
    required Map<String, dynamic> currentReactions,
    required String emoji,
  }) async {
    final updated = Map<String, String>.from(currentReactions);
    if (updated[widget.currentUid] == emoji) {
      updated.remove(widget.currentUid);
    } else {
      updated[widget.currentUid] = emoji;
    }
    await docRef.update({'reactions': updated});
    if (widget.soundEnabled) {
      await NotificationSoundHelper.playSendTick();
    }
  }

  Future<void> _openCommentsSheet({
    required DocumentReference postRef,
    required String authorName,
  }) async {
    final commentController = TextEditingController();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 14,
          ),
          child: SizedBox(
            height: 420,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'تعليقات منشور $authorName',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Divider(),
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: postRef
                        .collection('comments')
                        .orderBy('createdAt', descending: false)
                        .snapshots(),
                    builder: (context, snap) {
                      final comments = (snap.data?.docs ?? []).where((d) {
                        final m = d.data() as Map<String, dynamic>? ?? {};
                        final cid = m['authorId'] as String? ?? '';
                        return !widget.blockedUsers.contains(cid);
                      }).toList();

                      if (comments.isEmpty) {
                        return const Center(
                          child: Text('لا توجد تعليقات بعد. كن أول من يعلّق!'),
                        );
                      }

                      return ListView.builder(
                        itemCount: comments.length,
                        itemBuilder: (context, i) {
                          final cData =
                              comments[i].data() as Map<String, dynamic>? ?? {};
                          return ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFF008080),
                              child: Icon(
                                Icons.comment,
                                color: Colors.white,
                                size: 16,
                              ),
                            ),
                            title: Text(
                              cData['authorName'] as String? ?? 'مستخدم',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            subtitle: Text(cData['text'] as String? ?? ''),
                          );
                        },
                      );
                    },
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: commentController,
                        decoration: const InputDecoration(
                          hintText: 'اكتب تعليقاً...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.send, color: Color(0xFF008080)),
                      onPressed: () async {
                        final txt = commentController.text.trim();
                        if (txt.isEmpty) return;
                        commentController.clear();
                        await postRef.collection('comments').add({
                          'authorId': widget.currentUid,
                          'authorName': widget.myName,
                          'text': txt,
                          'createdAt': FieldValue.serverTimestamp(),
                        });
                        if (widget.soundEnabled) {
                          await NotificationSoundHelper.playSendTick();
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _sharePost({
    required String authorName,
    required String text,
    required String mediaUrl,
  }) async {
    final shareSummary = [
      'منشور من $authorName عبر نديم:',
      if (text.isNotEmpty) text,
      if (mediaUrl.isNotEmpty) mediaUrl,
    ].join('\n');

    await Clipboard.setData(ClipboardData(text: shareSummary));
    if (widget.soundEnabled) {
      await NotificationSoundHelper.playSendTick();
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم نسخ رابط/محتوى المنشور للمشاركة بنجاح.'),
      ),
    );
  }

  void _viewStoryModal(DocumentSnapshot storyDoc) {
    final data = storyDoc.data() as Map<String, dynamic>? ?? {};
    final authorName = data['authorName'] as String? ?? 'مستخدم';
    final caption = data['caption'] as String? ?? '';
    final mediaType = data['mediaType'] as String? ?? 'text';
    final mediaUrl = data['mediaUrl'] as String? ?? '';
    final reactions = Map<String, dynamic>.from(data['reactions'] ?? {});

    showDialog(
      context: context,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('ستوري $authorName'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (mediaType == 'image' && mediaUrl.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(mediaUrl, fit: BoxFit.cover),
                  )
                else if (mediaType == 'video' && mediaUrl.isNotEmpty)
                  VideoPostPlayer(url: mediaUrl),
                if (caption.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(caption, style: const TextStyle(fontSize: 15)),
                ],
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: ['❤️', '😂', '👏', '🔥'].map((e) {
                    final count = reactions.values.where((v) => v == e).length;
                    return TextButton(
                      onPressed: () {
                        _toggleReaction(
                          docRef: storyDoc.reference,
                          currentReactions: reactions,
                          emoji: e,
                        );
                        Navigator.pop(context);
                      },
                      child: Text('$e $count'),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF008080),
        foregroundColor: Colors.white,
        onPressed: _uploading ? null : _createPostDialog,
        icon: _uploading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : const Icon(Icons.add_photo_alternate),
        label: const Text('منشور جديد'),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 105,
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('stories')
                  .orderBy('createdAt', descending: true)
                  .snapshots(),
              builder: (context, snap) {
                final stories = (snap.data?.docs ?? []).where((d) {
                  final data = d.data() as Map<String, dynamic>? ?? {};
                  final authorId = data['authorId'] as String? ?? '';
                  return !widget.blockedUsers.contains(authorId);
                }).toList();

                return ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  itemCount: stories.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return GestureDetector(
                        onTap: _uploading ? null : _addStoryDialog,
                        child: Container(
                          width: 74,
                          margin: const EdgeInsets.only(left: 8),
                          child: Column(
                            children: [
                              const CircleAvatar(
                                radius: 28,
                                backgroundColor: Color(0xFF008080),
                                child: Icon(Icons.add, color: Colors.white),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'قصتي',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    final doc = stories[index - 1];
                    final data = doc.data() as Map<String, dynamic>? ?? {};
                    final name = data['authorName'] as String? ?? 'مستخدم';
                    final avatar = data['authorAvatar'] as String? ?? '';

                    return GestureDetector(
                      onTap: () => _viewStoryModal(doc),
                      child: Container(
                        width: 74,
                        margin: const EdgeInsets.only(left: 8),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFF008080),
                                  width: 2.5,
                                ),
                              ),
                              child: CircleAvatar(
                                radius: 26,
                                backgroundColor: const Color(0xFF20B2AA),
                                backgroundImage: avatar.isNotEmpty
                                    ? NetworkImage(avatar)
                                    : null,
                                child: avatar.isEmpty
                                    ? Text(
                                        name.isNotEmpty
                                            ? name[0].toUpperCase()
                                            : 'ن',
                                        style: const TextStyle(
                                          color: Colors.white,
                                        ),
                                      )
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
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
          const Divider(height: 1),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('posts')
                  .orderBy('createdAt', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'تعذر تحميل المنشورات. تحقق من اتصالك وصلاحية قراءة مجموعة posts في Firebase.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final posts = snapshot.data!.docs.where((d) {
                  final data = d.data() as Map<String, dynamic>? ?? {};
                  final authorId = data['authorId'] as String? ?? '';
                  return !widget.blockedUsers.contains(authorId);
                }).toList();

                if (posts.isEmpty) {
                  return const Center(
                    child: Text('لا توجد منشورات بعد. أضف أول منشور!'),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80, top: 8),
                  itemCount: posts.length,
                  itemBuilder: (context, index) {
                    final doc = posts[index];
                    final data = doc.data() as Map<String, dynamic>? ?? {};
                    final authorId = data['authorId'] as String? ?? '';
                    final authorName = data['authorName'] as String? ?? 'مستخدم';
                    final authorAvatar = data['authorAvatar'] as String? ?? '';
                    final text = data['text'] as String? ?? '';
                    final mediaType = data['mediaType'] as String? ?? 'none';
                    final mediaUrl = data['mediaUrl'] as String? ?? '';
                    final reactions =
                        Map<String, dynamic>.from(data['reactions'] ?? {});
                    final myReaction = reactions[widget.currentUid] as String?;

                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GestureDetector(
                              onTap: () => widget.onUserTap(authorId),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 20,
                                    backgroundColor: const Color(0xFF008080),
                                    backgroundImage: authorAvatar.isNotEmpty
                                        ? NetworkImage(authorAvatar)
                                        : null,
                                    child: authorAvatar.isEmpty
                                        ? Text(
                                            authorName.isNotEmpty
                                                ? authorName[0].toUpperCase()
                                                : 'ن',
                                            style: const TextStyle(
                                              color: Colors.white,
                                            ),
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    authorName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (text.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(text, style: const TextStyle(fontSize: 15)),
                            ],
                            if (mediaType == 'image' && mediaUrl.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.network(
                                  mediaUrl,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ] else if (mediaType == 'video' &&
                                mediaUrl.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: VideoPostPlayer(url: mediaUrl),
                              ),
                            ],
                            const Divider(height: 18),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              alignment: WrapAlignment.spaceBetween,
                              children: ['❤️', '😂', '👏', '🔥'].map((emoji) {
                                final count = reactions.values
                                    .where((v) => v == emoji)
                                    .length;
                                final selected = myReaction == emoji;
                                return InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () => _toggleReaction(
                                    docRef: doc.reference,
                                    currentReactions: reactions,
                                    emoji: emoji,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? const Color(0xFFD5F3F3)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      '$emoji ${count > 0 ? count : ''}',
                                      style: TextStyle(
                                        fontWeight: selected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                TextButton.icon(
                                  onPressed: () => _openCommentsSheet(
                                    postRef: doc.reference,
                                    authorName: authorName,
                                  ),
                                  icon: const Icon(Icons.comment_outlined),
                                  label: const Text('تعليق'),
                                ),
                                TextButton.icon(
                                  onPressed: () => _sharePost(
                                    authorName: authorName,
                                    text: text,
                                    mediaUrl: mediaUrl,
                                  ),
                                  icon: const Icon(Icons.share_outlined),
                                  label: const Text('مشاركة'),
                                ),
                              ],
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
        ],
      ),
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
  bool _uploadingAvatar = false;
  String _avatarUrl = '';
  bool _showOnlineStatus = true;
  bool _showLastSeen = true;
  bool _showTypingStatus = true;
  bool _autoSaveMedia = false;
  bool _subscriberBadgeEnabled = true;
  bool _allowPrivateMessages = true;
  bool _soundEnabled = true;
  String _notifTone = 'classic';
  bool _publicNotifEnabled = true;
  bool _privateNotifEnabled = true;
  List<String> _blockedUsers = [];

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadAvatar() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const Text('التقاط صورة بالكاميرا'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('اختيار صورة من المعرض'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null) return;

    final picked = await MediaUploadHelper.pickImage(source: source);
    if (picked == null || !mounted) return;

    setState(() => _uploadingAvatar = true);
    try {
      final url = await MediaUploadHelper.uploadFile(
        file: File(picked.path),
        storagePath: 'avatars/${widget.uid}.jpg',
      );
      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.uid)
          .set({'avatarUrl': url}, SetOptions(merge: true));

      if (mounted) {
        setState(() => _avatarUrl = url);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تحديث صورة البروفايل بنجاح.')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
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
        'avatarUrl': _avatarUrl,
        'bio': newBio.isEmpty ? 'مرحباً بك في نديم' : newBio,
        'showOnlineStatus': _showOnlineStatus,
        'showLastSeen': _showLastSeen,
        'showTypingStatus': _showTypingStatus,
        'autoSaveMedia': _autoSaveMedia,
        'subscriberBadgeEnabled': _subscriberBadgeEnabled,
        'allowPrivateMessages': _allowPrivateMessages,
        'soundEnabled': _soundEnabled,
        'notifTone': _notifTone,
        'publicNotifEnabled': _publicNotifEnabled,
        'privateNotifEnabled': _privateNotifEnabled,
      }, SetOptions(merge: true));

      await FirebaseAuth.instance.currentUser?.updateDisplayName(newName);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ البروفايل والإعدادات والخصوصية بنجاح.'),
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
        'typingTo': '',
        'lastSeen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await FirebaseAuth.instance.signOut();
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: Color(0xFF006666),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('البروفايل والإعدادات')),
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
            _bioController.text = data['bio'] as String? ?? 'مرحباً بك في نديم';
            _avatarUrl = data['avatarUrl'] as String? ?? '';
            _showOnlineStatus = data['showOnlineStatus'] as bool? ?? true;
            _showLastSeen = data['showLastSeen'] as bool? ?? true;
            _showTypingStatus = data['showTypingStatus'] as bool? ?? true;
            _autoSaveMedia = data['autoSaveMedia'] as bool? ?? false;
            _subscriberBadgeEnabled =
                data['subscriberBadgeEnabled'] as bool? ?? true;
            _allowPrivateMessages =
                data['allowPrivateMessages'] as bool? ?? true;
            _soundEnabled = data['soundEnabled'] as bool? ?? true;
            _notifTone = data['notifTone'] as String? ?? 'classic';
            _publicNotifEnabled = data['publicNotifEnabled'] as bool? ?? true;
            _privateNotifEnabled = data['privateNotifEnabled'] as bool? ?? true;
            _loadedInitial = true;
          }

          _blockedUsers = List<String>.from(data['blockedUsers'] ?? []);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: Column(
                  children: [
                    Stack(
                      children: [
                        CircleAvatar(
                          radius: 46,
                          backgroundColor: const Color(0xFF008080),
                          backgroundImage: _avatarUrl.isNotEmpty
                              ? NetworkImage(_avatarUrl)
                              : null,
                          child: _uploadingAvatar
                              ? const CircularProgressIndicator(
                                  color: Colors.white,
                                )
                              : (_avatarUrl.isEmpty
                                  ? Text(
                                      _nameController.text.isNotEmpty
                                          ? _nameController.text[0]
                                              .toUpperCase()
                                          : 'ن',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 28,
                                      ),
                                    )
                                  : null),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: CircleAvatar(
                            radius: 16,
                            backgroundColor: const Color(0xFF20B2AA),
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              icon: const Icon(
                                Icons.camera_alt,
                                color: Colors.white,
                                size: 16,
                              ),
                              onPressed: _uploadingAvatar
                                  ? null
                                  : _pickAndUploadAvatar,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed:
                          _uploadingAvatar ? null : _pickAndUploadAvatar,
                      icon: const Icon(Icons.photo),
                      label: const Text('تغيير صورة البروفايل'),
                    ),
                  ],
                ),
              ),
              _sectionHeader('1. الملف الشخصي والهوية'),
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
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading:
                    const Icon(Icons.verified_user, color: Color(0xFF008080)),
                title: const Text('البريد الإلكتروني المرتبط بالحساب'),
                subtitle: Text(
                  '${widget.email} • غير قابل للربط بأكثر من حساب',
                ),
              ),
              const Divider(height: 24),
              _sectionHeader('2. الأصوات والنغمات'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('أصوات الإشعارات والرسائل'),
                subtitle:
                    const Text('تشغيل نغمة تنبيه عند وصول أو إرسال رسالة'),
                value: _soundEnabled,
                onChanged: (val) async {
                  setState(() => _soundEnabled = val);
                  if (val) {
                    await NotificationSoundHelper.playIncomingAlert(
                      tone: _notifTone,
                    );
                  }
                },
              ),
              DropdownButtonFormField<String>(
                value: _notifTone,
                decoration: const InputDecoration(
                  labelText: 'نغمة التنبيه',
                  prefixIcon: Icon(Icons.music_note),
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'classic',
                    child: Text('نغمة نديم الكلاسيكية'),
                  ),
                  DropdownMenuItem(value: 'chime', child: Text('رنين خفيف')),
                  DropdownMenuItem(value: 'gentle', child: Text('تنبيه هادئ')),
                ],
                onChanged: (val) async {
                  if (val == null) return;
                  setState(() => _notifTone = val);
                  if (_soundEnabled) {
                    await NotificationSoundHelper.playIncomingAlert(tone: val);
                  }
                },
              ),
              const SizedBox(height: 6),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.volume_up, color: Color(0xFF008080)),
                title: const Text('تجربة صوت الإشعار'),
                subtitle: const Text('اضغط لسماع نغمة التنبيه المختارة'),
                onTap: () =>
                    NotificationSoundHelper.playIncomingAlert(tone: _notifTone),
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
              const Divider(height: 24),
              _sectionHeader('3. إعدادات المشتركين والوسائط'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('إخفاء "جاري الكتابة"'),
                subtitle: const Text(
                  'عدم إظهار مؤشر الكتابة للطرف الآخر أثناء كتابة الرسائل',
                ),
                value: !_showTypingStatus,
                onChanged: (hide) => setState(() => _showTypingStatus = !hide),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('إخفاء آخر ظهور'),
                subtitle: const Text(
                  'عدم إظهار وقت آخر ظهور للآخرين عند عدم الاتصال',
                ),
                value: !_showLastSeen,
                onChanged: (hide) => setState(() => _showLastSeen = !hide),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('حفظ تلقائي للوسائط'),
                subtitle: const Text(
                  'حفظ الصور والفيديوهات والمقاطع الصوتية المستلمة تلقائياً',
                ),
                value: _autoSaveMedia,
                onChanged: (val) => setState(() => _autoSaveMedia = val),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('شارة عضوية المشترك'),
                subtitle: const Text('إبراز حالة العضوية النشطة في حسابك'),
                value: _subscriberBadgeEnabled,
                onChanged: (val) =>
                    setState(() => _subscriberBadgeEnabled = val),
              ),
              const Divider(height: 24),
              _sectionHeader('4. الخصوصية والحظر'),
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
              const SizedBox(height: 10),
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
              const SizedBox(height: 16),
              Text(
                'الحسابات المحظورة (${_blockedUsers.length})',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF006666),
                ),
              ),
              const SizedBox(height: 6),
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
  final String notifTone;
  final bool autoSaveMedia;
  final bool shareTypingStatus;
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
    this.notifTone = 'classic',
    this.autoSaveMedia = false,
    this.shareTypingStatus = true,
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
  bool _sendingMedia = false;
  bool _sendingMessage = false;
  String? _lastSeenDocId;
  final Set<String> _savedMsgIds = {};
  Timer? _typingDebounce;

  @override
  void initState() {
    super.initState();
    _msgController.addListener(_onTypingChanged);
  }

  @override
  void dispose() {
    _typingDebounce?.cancel();
    _setTypingState('');
    _msgController.dispose();
    super.dispose();
  }

  void _onTypingChanged() {
    if (!widget.isPrivate ||
        widget.recipientUid == null ||
        !widget.shareTypingStatus) {
      return;
    }
    if (_msgController.text.trim().isNotEmpty) {
      _setTypingState(widget.recipientUid!);
      _typingDebounce?.cancel();
      _typingDebounce = Timer(const Duration(seconds: 3), () {
        _setTypingState('');
      });
    } else {
      _setTypingState('');
    }
  }

  Future<void> _setTypingState(String targetUid) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'typingTo': targetUid,
      }, SetOptions(merge: true));
    } catch (error, stackTrace) {
      debugPrint('Updating typing status failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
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

  Future<String> _resolveSenderName(User user) async {
    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();
    final userData = userDoc.data() ?? {};
    return (userData['username'] as String?)?.trim().isNotEmpty == true
        ? userData['username'] as String
        : (user.displayName?.trim().isNotEmpty == true
            ? user.displayName!
            : (user.email ?? 'مستخدم'));
  }

  Future<void> _pushMessageDoc({
    required String text,
    String mediaType = 'text',
    String mediaUrl = '',
  }) async {
    final user = FirebaseAuth.instance.currentUser!;
    final senderName = await _resolveSenderName(user);

    await FirebaseFirestore.instance.collection(widget.collectionPath).add({
      'text': text,
      'mediaType': mediaType,
      'mediaUrl': mediaUrl,
      'senderId': user.uid,
      'senderName': senderName,
      'senderEmail': user.email ?? 'مستخدم',
      'timestamp': FieldValue.serverTimestamp(),
    });

    if (widget.isPrivate &&
        widget.recipientUid != null &&
        widget.recipientUid != user.uid) {
      final preview = mediaType == 'image'
          ? '📷 صورة'
          : (mediaType == 'video' ? '🎥 فيديو' : text);
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(widget.recipientUid)
            .collection('notifications')
            .add({
          'title': 'رسالة خاصة من $senderName',
          'body': preview,
          'senderId': user.uid,
          'senderName': senderName,
          'isRead': false,
          'timestamp': FieldValue.serverTimestamp(),
        });
      } catch (error, stackTrace) {
        debugPrint('Creating message notification failed: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم إرسال الرسالة، لكن تعذر تنبيه المستلم.'),
            ),
          );
        }
      }
    }
  }

  Future<void> _sendMessage() async {
    if (!_canSend || _sendingMessage) return;
    final text = _msgController.text.trim();
    if (text.isEmpty) return;

    setState(() => _sendingMessage = true);
    try {
      await _pushMessageDoc(text: text, mediaType: 'text');
      _msgController.clear();
      await _setTypingState('');
      if (widget.soundEnabled) {
        await NotificationSoundHelper.playSendTick();
      }
    } catch (error, stackTrace) {
      debugPrint('Sending message failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_firebaseFailureMessage(error, 'إرسال الرسالة')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingMessage = false);
    }
  }

  Future<void> _sendMedia({
    required String mediaType,
    required ImageSource source,
  }) async {
    if (!_canSend || _sendingMedia) return;
    final XFile? picked = mediaType == 'video'
        ? await MediaUploadHelper.pickVideo(source: source)
        : await MediaUploadHelper.pickImage(source: source);
    if (picked == null) return;

    setState(() => _sendingMedia = true);
    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      final ext = mediaType == 'video' ? 'mp4' : 'jpg';
      final url = await MediaUploadHelper.uploadFile(
        file: File(picked.path),
        storagePath:
            'chat_media/${uid}_${DateTime.now().millisecondsSinceEpoch}.$ext',
      );
      await _pushMessageDoc(
        text: mediaType == 'video' ? 'فيديو' : 'صورة',
        mediaType: mediaType,
        mediaUrl: url,
      );
      if (widget.soundEnabled) {
        await NotificationSoundHelper.playSendTick();
      }
    } catch (error, stackTrace) {
      debugPrint('Sending chat media failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_firebaseFailureMessage(error, 'إرسال الوسائط')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingMedia = false);
    }
  }

  Future<void> _handleVoiceButtonTap() async {
    if (!_canSend || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('التسجيل الصوتي معطل مؤقتاً لاختبار البناء.'),
      ),
    );
  }

  void _showAttachmentOptions() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt, color: Color(0xFF008080)),
                title: const Text('تصوير صورة بالكاميرا'),
                onTap: () {
                  Navigator.pop(ctx);
                  _sendMedia(
                    mediaType: 'image',
                    source: ImageSource.camera,
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo, color: Color(0xFF008080)),
                title: const Text('اختيار صورة من المعرض'),
                onTap: () {
                  Navigator.pop(ctx);
                  _sendMedia(
                    mediaType: 'image',
                    source: ImageSource.gallery,
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.videocam, color: Color(0xFF008080)),
                title: const Text('تصوير فيديو بالكاميرا'),
                onTap: () {
                  Navigator.pop(ctx);
                  _sendMedia(
                    mediaType: 'video',
                    source: ImageSource.camera,
                  );
                },
              ),
              ListTile(
                leading:
                    const Icon(Icons.video_library, color: Color(0xFF008080)),
                title: const Text('اختيار فيديو من المعرض'),
                onTap: () {
                  Navigator.pop(ctx);
                  _sendMedia(
                    mediaType: 'video',
                    source: ImageSource.gallery,
                  );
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
    final currentUid = FirebaseAuth.instance.currentUser!.uid;

    return Column(
      children: [
        if (_sendingMedia) const LinearProgressIndicator(),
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
                    newestSender != currentUid) {
                  if (widget.soundEnabled) {
                    NotificationSoundHelper.playIncomingAlert(
                      tone: widget.notifTone,
                    );
                  }
                }
                _lastSeenDocId = newest.id;

                if (widget.autoSaveMedia) {
                  for (final d in docs.take(10)) {
                    if (_savedMsgIds.contains(d.id)) continue;
                    _savedMsgIds.add(d.id);
                    final mData = d.data() as Map<String, dynamic>;
                    final mType = mData['mediaType'] as String? ?? 'text';
                    final mUrl = mData['mediaUrl'] as String? ?? '';
                    if (mType != 'text' && mUrl.isNotEmpty) {
                      MediaUploadHelper.autoSaveMediaToLocalFolder(
                        url: mUrl,
                        mediaType: mType,
                      );
                    }
                  }
                }
              }

              return ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(12),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final data = docs[index].data() as Map<String, dynamic>;
                  final senderId = data['senderId'] as String? ?? '';
                  final isMe = senderId == currentUid;
                  final mediaType = data['mediaType'] as String? ?? 'text';
                  final mediaUrl = data['mediaUrl'] as String? ?? '';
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
                          if (mediaType == 'image' && mediaUrl.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.network(
                                mediaUrl,
                                width: 210,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ] else if (mediaType == 'video' &&
                              mediaUrl.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            SizedBox(
                              width: 220,
                              child: VideoPostPlayer(url: mediaUrl),
                            ),
                          ] else if (mediaType == 'audio' &&
                              mediaUrl.isNotEmpty) ...[
                            AudioMessagePlayer(url: mediaUrl, isMe: isMe),
                          ] else ...[
                            Text(
                              data['text'] ?? '',
                              style: TextStyle(
                                color: isMe ? Colors.white : Colors.black87,
                                fontSize: 15,
                              ),
                            ),
                          ],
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
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            color: Colors.white,
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.attach_file, color: Color(0xFF008080)),
                  onPressed: _showAttachmentOptions,
                ),
                IconButton(
                  icon: const Icon(Icons.mic_off, color: Colors.grey),
                  onPressed: _handleVoiceButtonTap,
                ),
                Expanded(
                  child: TextField(
                    controller: _msgController,
                    readOnly: _sendingMessage,
                    decoration: InputDecoration(
                      hintText: 'اكتب رسالتك هنا...',
                      filled: true,
                      fillColor: const Color(0xFFF0FAFA),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                CircleAvatar(
                  backgroundColor: const Color(0xFF008080),
                  child: IconButton(
                    icon: const Icon(Icons.send, color: Colors.white),
                    onPressed: _sendingMessage ? null : _sendMessage,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
