import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'group_screen.dart';

class JoinGroupScreen extends StatefulWidget {
  const JoinGroupScreen({super.key});

  @override
  State<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends State<JoinGroupScreen> {
  final _inviteController = TextEditingController();
  bool _loading = false;

  Future<void> joinGroup() async {
    final inviteCode = _inviteController.text.trim().toUpperCase();

    if (inviteCode.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Enter invite code")),
      );
      return;
    }
debugPrint("Invite entered: '$inviteCode'");

    setState(() => _loading = true);

    try {
      final data = await Supabase.instance.client
          .from("groups")
          .select()
          .eq("invite_code", inviteCode)
          .maybeSingle();

      if (data == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Invalid invite code")),
        );
        return;
      }

      final groupId = data["id"] as String;

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => GroupScreen(groupId: groupId)),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Join group failed: $e")),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _inviteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Join Group")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _inviteController,
              decoration: const InputDecoration(
                labelText: "Invite Code (ex: KHT48392)",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _loading ? null : joinGroup,
                child: _loading
                    ? const CircularProgressIndicator()
                    : const Text("Join"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

