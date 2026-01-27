import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class GroupSettingsScreen extends StatefulWidget {
  final String groupId;

  const GroupSettingsScreen({super.key, required this.groupId});

  @override
  State<GroupSettingsScreen> createState() => _GroupSettingsScreenState();
}

class _GroupSettingsScreenState extends State<GroupSettingsScreen> {
  bool loading = true;
  Map<String, dynamic>? group;

  @override
  void initState() {
    super.initState();
    loadGroup();
  }

  Future<void> loadGroup() async {
    setState(() => loading = true);

    final g = await Supabase.instance.client
        .from("groups")
        .select()
        .eq("id", widget.groupId)
        .single();

    setState(() {
      group = g;
      loading = false;
    });
  }

  Future<void> shareInvite() async {
    final inviteCode = group?["invite_code"] ?? "";
    final groupName = group?["name"] ?? "Kaatha Group";

    final msg = """
Hey! Join my Kaatha group: $groupName

Invite Code: $inviteCode

Steps:
1) Open Kaatha app
2) Tap Join Group
3) Enter invite code: $inviteCode
""";

    await Share.share(msg);
  }

  Future<void> updateBudget() async {
    final budgetCtrl = TextEditingController(
      text: group?["budget"]?.toString() ?? "",
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Update Budget"),
        content: TextField(
          controller: budgetCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: "Budget (₹)",
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Save"),
          ),
        ],
      ),
    );

    if (ok != true) return;

    final newBudget = int.tryParse(budgetCtrl.text.trim());

    try {
      await Supabase.instance.client
          .from("groups")
          .update({"target_budget": newBudget})
          .eq("id", widget.groupId);

      await loadGroup();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Budget updated ✅")),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Failed: $e")),
      );
    }
  }

  Future<void> leaveGroupLocalOnly() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Leave group?"),
        content: const Text(
            "This will remove the group from your device only (because Kaatha has no login yet)."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Leave"),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final prefs = await SharedPreferences.getInstance();
    final groupIds = prefs.getStringList("my_groups") ?? [];
    groupIds.remove(widget.groupId);
    await prefs.setStringList("my_groups", groupIds);

    if (!mounted) return;
    Navigator.pop(context); // close settings
    Navigator.pop(context); // go back to groups list
  }

  Future<void> deleteGroup() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Delete group permanently?"),
        content: const Text(
          "This will delete the group, expenses and splits permanently for everyone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Delete"),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await Supabase.instance.client.from("groups").delete().eq("id", widget.groupId);

      // Remove locally too
      final prefs = await SharedPreferences.getInstance();
      final groupIds = prefs.getStringList("my_groups") ?? [];
      groupIds.remove(widget.groupId);
      await prefs.setStringList("my_groups", groupIds);

      if (!mounted) return;
      Navigator.pop(context); // close settings
      Navigator.pop(context); // go back to groups list

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Group deleted ✅")),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Delete failed: $e")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final name = group?["name"] ?? "Group";
    final budget = group?["target_budget"];
    final inviteCode = group?["invite_code"] ?? "";

    return Scaffold(
      appBar: AppBar(title: const Text("Group Settings")),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text("Invite: $inviteCode"),
            ),
          ),
          const SizedBox(height: 10),

          Card(
            child: ListTile(
              leading: const Icon(Icons.currency_rupee),
              title: const Text("Budget"),
              subtitle: Text(budget == null ? "Not set" : "₹$budget"),
              trailing: const Icon(Icons.edit),
              onTap: updateBudget,
            ),
          ),

          Card(
            child: ListTile(
              leading: const Icon(Icons.share),
              title: const Text("Share Invite"),
              subtitle: const Text("WhatsApp / Gmail / Telegram"),
              onTap: shareInvite,
            ),
          ),

          const SizedBox(height: 20),
          const Text("Danger Zone",
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),

          Card(
            color: Colors.orange.shade50,
            child: ListTile(
              leading: const Icon(Icons.exit_to_app),
              title: const Text("Leave Group (local only)"),
              onTap: leaveGroupLocalOnly,
            ),
          ),

          Card(
            color: Colors.red.shade50,
            child: ListTile(
              leading: const Icon(Icons.delete_forever),
              title: const Text("Delete Group Permanently"),
              subtitle: const Text("Deletes all expenses for everyone"),
              onTap: deleteGroup,
            ),
          ),
        ],
      ),
    );
  }
}
