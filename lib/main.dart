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
import 'package:path_provider/path_provider.dart';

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
    } catch (_) {
      await SystemSound.play(SystemSoundType.alert);
    }
  }

  static Future<void> playSendTick() async {
    try {
      await _player.stop();
      await SystemSound.play(SystemSoundType.click);
    } catch (_) {}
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
      final request = await httpClient.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode == 200) {
        final bytes = await consolidateHttpClientResponseBytes(response);
        await targetFile.writeAsBytes(bytes);
        return targetFile;
      }
    } catch (_) {}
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
        await NotificationSoundHelper.playIncomingAlert(tone: _notifTone);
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

  void _openPrivate
