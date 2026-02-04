import 'dart:math';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'group_screen.dart';

class CreateGroupScreen extends StatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  State<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<CreateGroupScreen> {
  final _nameController = TextEditingController();
  final _budgetController = TextEditingController();
  bool _loading = false;

  String generateInviteCode() {
    final rand = Random();
    final number = rand.nextInt(90000) + 10000;
    return "KHT$number";
  }

  Future<void> createGroup() async {
  debugPrint("✅ CREATE GROUP BUTTON CLICKED");
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text("CreateGroup() called ✅")),
  );

    final name = _nameController.text.trim();
    final budget = int.tryParse(_budgetController.text.trim());

    if (name.isEmpty || budget == null || budget <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Enter valid name and budget")),
      );
      return;
    }

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please login first")),
      );
      return;
    }

    setState(() => _loading = true);

    try {
      final inviteCode = generateInviteCode();
      final userId = user.id;

      print("✅ USER: $userId PHONE: ${user.phone}");

      final data = await Supabase.instance.client
          .from("groups")
          .insert({
            "name": name,
            "target_budget": budget,
            "invite_code": inviteCode,
            "created_by_user_id": userId,
          })
          .select()
          .single();

      final groupId = data["id"] as String;

      await Supabase.instance.client.from("group_members").insert({
        "group_id": groupId,
        "member_name": "Vinay", // later take from profile screen
        "role": "OWNER",
        "user_id": userId,
      });

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => GroupScreen(groupId: groupId)),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Create group failed: $e")),
      );
    } finally {
      setState(() => _loading = false);
    }
  }


  @override
  void dispose() {
    _nameController.dispose();
    _budgetController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Create Group")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: "Group Name",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _budgetController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "Budget (₹)",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _loading ? null : createGroup,
                child: _loading
                    ? const CircularProgressIndicator()
                    : const Text("Create"),
              ),
            )
          ],
        ),
      ),
    );
  }
}

