import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'group_dashboard_screen.dart';
import 'profile_setup_screen.dart';

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  String userName = "";
  List<Map<String, dynamic>> groups = [];
  bool loading = true;
  String? myName;
  bool loadingName = true;

  @override
  void initState() {
    super.initState();
    loadUserAndGroups();
    loadMyName();
  }

  Future<void> loadMyName() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    final row = await Supabase.instance.client
        .from("profiles")
        .select("full_name")
        .eq("user_id", user.id)
        .maybeSingle();

    setState(() {
      myName = row?["full_name"];
      loadingName = false;
    });

    // ✅ If name not set, force profile setup screen once
    if (myName == null) {
      final updated = await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ProfileSetupScreen()),
      );

      // ✅ After user saves name, reload again
      if (updated == true) {
        await loadMyName();
      }
    }
  }



  Future<void> loadUserAndGroups() async {
    setState(() => loading = true);

    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString("user_name") ?? "";

    // We store joined groupIds locally because we have no login
    final groupIds = prefs.getStringList("my_groups") ?? [];

    userName = name;

    if (groupIds.isEmpty) {
      setState(() {
        groups = [];
        loading = false;
      });
      return;
    }

    final data = await Supabase.instance.client
        .from("groups")
        .select()
        .inFilter("id", groupIds)
        .order("created_at", ascending: false);

    setState(() {
      groups = List<Map<String, dynamic>>.from(data);
      loading = false;
    });
  }

  String generateInviteCode() {
    final number = Random().nextInt(90000) + 10000;
    return "KHT$number";
  }

  Future<void> addGroupToLocal(String groupId) async {
    final prefs = await SharedPreferences.getInstance();
    final current = prefs.getStringList("my_groups") ?? [];

    if (!current.contains(groupId)) {
      current.add(groupId);
      await prefs.setStringList("my_groups", current);
    }
  }

  Future<void> createGroupDialog() async {
  debugPrint("✅ CREATE GROUP BUTTON CLICKED");
    print("✅ CREATE GROUP BUTTON CLICKED");

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("CreateGroup() called ✅")),
    );
    final nameCtrl = TextEditingController();
    final budgetCtrl = TextEditingController();

    final created = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Create Group"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: "Group name",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: budgetCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "Budget (optional)",
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () async {
              final groupName = nameCtrl.text.trim();
              final budget = int.tryParse(budgetCtrl.text.trim());

              if (groupName.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Enter group name")),
                );
                return;
              }

              final invite = generateInviteCode();
              final userId = Supabase.instance.client.auth.currentUser!.id;
              final user = Supabase.instance.client.auth.currentUser;
               print("✅ USER: ${user?.id} PHONE: ${user?.phone}");
               await Supabase.instance.client.auth.refreshSession();
               final session = Supabase.instance.client.auth.currentSession;
               debugPrint("✅ session accessToken null? ${session?.accessToken == null}");


              final data = await Supabase.instance.client
                  .from("groups")
                  .insert({
                    "name": groupName,
                    "target_budget": budget, // ✅ planned budget
                    "pool_balance": 0,       // ✅ initially 0 collected
                    "invite_code": invite,
                    "created_by_user_id": userId,
                  })
                  .select()
                  .single();

              final groupId = data["id"] as String;

              // Add creator as a member
              await Supabase.instance.client.from("group_members").insert({
                "group_id": groupId,
                "member_name": myName ?? "User",
                "role": "OWNER",
                "user_id": userId,
              });

              await addGroupToLocal(groupId);

              if (!mounted) return;
              Navigator.pop(context, true);
            },
            child: const Text("Create"),
          )
        ],
      ),
    );

    if (created == true) {
      await loadUserAndGroups();
    }
  }

  Future<void> joinGroupDialog() async {
    final inviteCtrl = TextEditingController();

    final joined = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Join Group"),
        content: TextField(
          controller: inviteCtrl,
          decoration: const InputDecoration(
            labelText: "Invite Code (ex: KHT12345)",
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () async {
              final code = inviteCtrl.text.trim().toUpperCase();
              debugPrint("Invite entered: '$code'");

              if (code.isEmpty) return;

              final group = await Supabase.instance.client
                  .from("groups")
                  .select()
                  .eq("invite_code", code)
                  .maybeSingle();
debugPrint("group is: '$group'");
              if (group == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Invalid invite code")),
                );
                return;
              }

              final groupId = group["id"] as String;

              // Add to local groups list
              await addGroupToLocal(groupId);

              final userId = Supabase.instance.client.auth.currentUser!.id;
              debugPrint("userId is : ${userId}");
              // Insert member (avoid duplicates check is skipped for MVP)
              await Supabase.instance.client.from("group_members").insert({
                "group_id": groupId,
                "member_name": myName ?? "User",
                "role": "MEMBER",
                "user_id": userId,
              });

              if (!mounted) return;
              Navigator.pop(context, true);
            },
            child: const Text("Join"),
          ),
        ],
      ),
    );

    if (joined == true) {
      await loadUserAndGroups();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
       title: Text(
         loadingName
             ? "Kaatha • Hi 👋"
             : "Kaatha • Hi ${myName ?? "there"} 👋",
       ),
        actions: [
          IconButton(
            icon: const Icon(Icons.group_add),
            onPressed: joinGroupDialog,
            tooltip: "Join group",
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: "Logout",
            onPressed: () async {
              await Supabase.instance.client.auth.signOut();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: createGroupDialog,
        child: const Icon(Icons.add),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : groups.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          "No groups yet",
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          "Create a group for hostel/trip budget and start tracking expenses.",
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton(
                          onPressed: createGroupDialog,
                          child: const Text("Create Group"),
                        ),
                        TextButton(
                          onPressed: joinGroupDialog,
                          child: const Text("Join with Invite Code"),
                        )
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: groups.length,
                  itemBuilder: (context, index) {
                    final g = groups[index];
                    final name = g["name"] ?? "Group";
                    final invite = g["invite_code"] ?? "";
                    final budget = g["budget"];

                    return Card(
                      child: ListTile(
                        title: Text(name),
                        subtitle: Text(
                          budget == null
                              ? "Invite: $invite"
                              : "Budget: ₹$budget • Invite: $invite",
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => GroupDashboardScreen(groupId: g["id"]),
    ),
  );
},
                      ),
                    );
                  },
                ),
    );
  }
}

