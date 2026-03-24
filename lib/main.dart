import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
);

    runApp(const MyApp());
  } catch (e, st) {
    // If Firebase fails to initialize, show a simple error app so the user
    // sees the problem instead of a white screen.
    debugPrint('Firebase.initializeApp error: $e');
    debugPrint('$st');
    runApp(ErrorApp(error: e.toString()));
  }
}

class ErrorApp extends StatelessWidget {
  final String error;
  const ErrorApp({super.key, required this.error});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('Initialization Error')),
        body: Padding(
          padding: const EdgeInsets.all(16.0),
          child: SingleChildScrollView(child: Text(error)),
        ),
      ),
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Private Chat',
      theme: ThemeData(
        colorSchemeSeed: Colors.deepPurple,
        useMaterial3: true,
      ),
      home: const AuthGate(),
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
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasData) {
          return const ChatPage();
        }
        return const LoginPage();
      },
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;

  Future<void> _signIn() async {
    setState(() => _loading = true);
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
      );
    } on FirebaseAuthException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? e.code)));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _register() async {
    setState(() => _loading = true);
    try {
      await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
      );
    } on FirebaseAuthException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? e.code)));
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign in / Register')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
            const SizedBox(height: 16),
            if (_loading) const CircularProgressIndicator(),
            if (!_loading)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ElevatedButton(onPressed: _signIn, child: const Text('Sign in')),
                  ElevatedButton(onPressed: _register, child: const Text('Register')),
                ],
              ),
            const SizedBox(height: 24),
            const Text('Tip: create the two users from Firebase Console for private chat'),
          ],
        ),
      ),
    );
  }
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _msgCtrl = TextEditingController();
  final _scroll = ScrollController();

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    final user = FirebaseAuth.instance.currentUser;
    if (text.isEmpty || user == null) {
      print('Empty text or no user');
      return;
    }
    _msgCtrl.clear();
    
    try {
      // Ensure the private_chat document exists
      print('Creating/updating private_chat document...');
      await FirebaseFirestore.instance
          .collection('chats')
          .doc('private_chat')
          .set({'created': FieldValue.serverTimestamp()}, SetOptions(merge: true));
      
      print('Adding message to Firestore...');
      // Now add the message
      await FirebaseFirestore.instance
          .collection('chats')
          .doc('private_chat')
          .collection('messages')
          .add({
        'text': text,
        'sender': user.email,
        'time': FieldValue.serverTimestamp(),
      });
      
      print('Message sent successfully');
      // scroll to bottom
      await Future.delayed(const Duration(milliseconds: 100));
      _scroll.animateTo(
        _scroll.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    } catch (e) {
      print('Error sending message: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error sending message: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Private Chat'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => FirebaseAuth.instance.signOut(),
          )
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                  .collection('chats')
                  .doc('private_chat')
                  .collection('messages')
                  .orderBy('time')
                  .snapshots(includeMetadataChanges: true),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  print('Firestore error: ${snapshot.error}');
                  return Center(
                    child: Text('Error: ${snapshot.error}'),
                  );
                }
                final docs = snapshot.data?.docs ?? [];
                print('Messages count: ${docs.length}');
                // Sort client-side and treat null timestamps as 'now' so newly
                // added messages with serverTimestamp placeholders are visible.
                final docsList = List<QueryDocumentSnapshot<Map<String, dynamic>>>.from(docs);
                docsList.sort((a, b) {
                  final ta = a.data()['time'] as Timestamp?;
                  final tb = b.data()['time'] as Timestamp?;
                  final da = ta?.toDate() ?? DateTime.now();
                  final db = tb?.toDate() ?? DateTime.now();
                  return da.compareTo(db);
                });
                if (docsList.isEmpty) {
                  return const Center(child: Text('No messages yet'));
                }
                
                // Build message groups with date separators
                final messageItems = <dynamic>[];
                DateTime? lastDate;
                for (final doc in docsList) {
                  final data = doc.data();
                  final timeData = data['time'];
                  if (timeData is Timestamp) {
                    final dateTime = timeData.toDate();
                    final currentDate = DateTime(dateTime.year, dateTime.month, dateTime.day);
                    
                    // If date is different, add date separator
                    if (lastDate == null || lastDate != currentDate) {
                      messageItems.add({
                        'type': 'date',
                        'date': currentDate,
                      });
                      lastDate = currentDate;
                    }
                  }
                  
                  messageItems.add({
                    'type': 'message',
                    'data': data,
                  });
                }
                
                return ListView.builder(
                  controller: _scroll,
                  itemCount: messageItems.length,
                  itemBuilder: (context, index) {
                    final item = messageItems[index];
                    
                    // Date separator
                    if (item['type'] == 'date') {
                      final dateTime = item['date'] as DateTime;
                      final dateStr = '${dateTime.day.toString().padLeft(2, '0')}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.year}';
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            dateStr,
                            style: const TextStyle(fontSize: 13, color: Colors.grey, fontWeight: FontWeight.w500),
                          ),
                        ),
                      );
                    }
                    
                    // Message item
                    final data = item['data'] as Map<String, dynamic>;
                    final text = data['text'] ?? '';
                    final sender = data['sender'] ?? 'unknown';
                    final isMe = sender == user?.email;
                    
                    // Format timestamp
                    final timeData = data['time'];
                    String timeStr = '';
                    if (timeData is Timestamp) {
                      final dateTime = timeData.toDate();
                      timeStr = '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}:${dateTime.second.toString().padLeft(2, '0')}';
                    }
                    
                    return Align(
                      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isMe ? Colors.blue.shade200 : Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(sender, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                            const SizedBox(height: 4),
                            Text(text),
                            const SizedBox(height: 6),
                            Text(timeStr, style: const TextStyle(fontSize: 11, color: Colors.black45)),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      decoration: const InputDecoration(hintText: 'Message...'),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(onPressed: _send, child: const Text('Send')),
                ],
              ),
            ),
          )
        ],
      ),
    );
  }
}
