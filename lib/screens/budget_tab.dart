import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class BudgetTab extends StatefulWidget {
  final String groupId;

  const BudgetTab({super.key, required this.groupId});

  @override
  State<BudgetTab> createState() => _BudgetTabState();
}

class _BudgetTabState extends State<BudgetTab> {
  bool loading = true;

  Map<String, dynamic>? group;
  List<Map<String, dynamic>> members = [];
  List<Map<String, dynamic>> contributions = [];
  List<Map<String, dynamic>> poolExpenses = [];

  Map<String, dynamic>? myMemberRow;

  int poolSpent = 0;
  int poolBalance = 0;

  @override
  void initState() {
    super.initState();
    loadBudgetData();
  }

  bool canManageBudget() {
    final role = myMemberRow?["role"];
    return role == "OWNER" || role == "ADMIN";
  }

  // ------------------- LOAD -------------------

  Future<void> loadBudgetData() async {
    setState(() => loading = true);

    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser!.id;

      final g =
          await client.from("groups").select().eq("id", widget.groupId).single();

      final m = await client
          .from("group_members")
          .select()
          .eq("group_id", widget.groupId)
          .order("created_at");

      final c = await client
          .from("budget_contributions")
          .select()
          .eq("group_id", widget.groupId)
          .order("created_at", ascending: false);

      final pe = await client
          .from("expenses")
          .select()
          .eq("group_id", widget.groupId)
          .eq("expense_type", "POOL")
          .order("created_at", ascending: false);

      final membersList = List<Map<String, dynamic>>.from(m);

      final me = membersList.firstWhere(
        (x) => x["user_id"] == uid,
        orElse: () => {},
      );

      // pool spent
      int spent = 0;
      for (final ex in pe) {
        spent += (ex["amount"] ?? 0) as int;
      }

      // collected
      int collected = 0;
      for (final row in c) {
        collected += (row["amount"] ?? 0) as int;
      }

      setState(() {
        group = g;
        members = membersList;
        contributions = List<Map<String, dynamic>>.from(c);
        poolExpenses = List<Map<String, dynamic>>.from(pe);

        myMemberRow = me.isEmpty ? null : me;

        poolSpent = spent;
        poolBalance = collected - spent;

        loading = false;
      });
    } catch (e) {
      setState(() => loading = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Load failed: $e")),
      );
    }
  }

  // ------------------- HELPERS -------------------

  String roleBadge(String role) {
    if (role == "OWNER") return "🥇 Owner";
    if (role == "ADMIN") return "🥈 Admin";
    return "👤 Member";
  }

  int _totalCollected() {
    int sum = 0;
    for (final row in contributions) {
      sum += (row["amount"] ?? 0) as int;
    }
    return sum;
  }

  Map<String, int> contributedByMember() {
    final map = <String, int>{};

    for (final m in members) {
      map[m["id"]] = 0;
    }

    for (final row in contributions) {
      final memberId = row["member_id"];
      final amount = (row["amount"] ?? 0) as int;

      if (memberId != null) {
        map[memberId] = (map[memberId] ?? 0) + amount;
      }
    }

    return map;
  }

  int expectedSharePerMember(int targetBudget) {
    if (members.isEmpty) return 0;
    return (targetBudget / members.length).floor();
  }

  String memberNameById(String id) {
    return members
        .firstWhere((m) => m["id"] == id, orElse: () => {"member_name": "Member"})[
            "member_name"]
        .toString();
  }

  String formatTime(dynamic createdAt) {
    try {
      if (createdAt == null) return "";
      final dt = DateTime.parse(createdAt.toString()).toLocal();
      final hh = dt.hour.toString().padLeft(2, "0");
      final mm = dt.minute.toString().padLeft(2, "0");
      final dd = dt.day.toString().padLeft(2, "0");
      final mon = dt.month.toString().padLeft(2, "0");
      final yy = dt.year.toString();
      return "$dd/$mon/$yy  $hh:$mm";
    } catch (_) {
      return "";
    }
  }

  // ------------------- ACTIONS -------------------

  Future<void> editTargetBudgetDialog() async {
    if (!canManageBudget()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Only Owner/Admin can edit target budget")),
      );
      return;
    }

    final ctrl = TextEditingController(
      text: group?["target_budget"]?.toString() ?? "",
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Edit Target Budget"),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: "Target Budget (₹)",
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("Cancel")),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text("Save")),
        ],
      ),
    );

    if (ok != true) return;

    final newTarget = int.tryParse(ctrl.text.trim());
    if (newTarget == null || newTarget <= 0) return;

    try {
      await Supabase.instance.client
          .from("groups")
          .update({"target_budget": newTarget})
          .eq("id", widget.groupId);

      await loadBudgetData();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Target budget updated ✅")),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Update failed: $e")),
      );
    }
  }

  Future<void> addContributionDialog() async {
    if (!canManageBudget()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Only Owner/Admin can add contributions")),
      );
      return;
    }

    if (members.isEmpty) return;

    String selectedMemberId = members.first["id"];
    final amountCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Add Contribution"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              value: selectedMemberId,
              decoration: const InputDecoration(
                labelText: "Member",
                border: OutlineInputBorder(),
              ),
              items: members.map<DropdownMenuItem<String>>((m) {
                final String id = m["id"] as String;
                final String name = (m["member_name"] ?? "Member").toString();
                final String role = (m["role"] ?? "MEMBER").toString();
                return DropdownMenuItem<String>(
                  value: id,
                  child: Text("$name (${roleBadge(role)})"),
                );
              }).toList(),
              onChanged: (val) {
                if (val == null) return;
                selectedMemberId = val;
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "Amount (₹)",
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("Cancel")),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text("Add")),
        ],
      ),
    );

    if (ok != true) return;

    final amount = int.tryParse(amountCtrl.text.trim()) ?? 0;
    if (amount <= 0) return;

    try {
      final userId = Supabase.instance.client.auth.currentUser!.id;

      final profile = await Supabase.instance.client
          .from("profiles")
          .select("full_name")
          .eq("user_id", userId)
          .maybeSingle();

      final fullName = (profile?["full_name"] ?? "User").toString();

      await Supabase.instance.client.from("budget_contributions").insert({
        "group_id": widget.groupId,
        "member_id": selectedMemberId,
        "amount": amount,
        "created_by_user_id": userId,
        "created_by_name_cache": fullName,
      });

      await loadBudgetData();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Contribution added ✅")),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Failed: $e")),
      );
    }
  }

  Future<void> editContributionDialog(Map<String, dynamic> row) async {
    if (!canManageBudget()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Only Owner/Admin can edit contributions")),
      );
      return;
    }

    final contributionId = row["id"] as String;
    final oldAmount = (row["amount"] ?? 0) as int;

    String selectedMemberId = row["member_id"] as String;
    final amountCtrl = TextEditingController(text: oldAmount.toString());

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Edit Contribution"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              value: selectedMemberId,
              decoration: const InputDecoration(
                labelText: "Member",
                border: OutlineInputBorder(),
              ),
              items: members.map<DropdownMenuItem<String>>((m) {
                final String id = m["id"] as String;
                final String name = (m["member_name"] ?? "Member").toString();
                return DropdownMenuItem<String>(
                  value: id,
                  child: Text(name),
                );
              }).toList(),
              onChanged: (val) {
                if (val == null) return;
                selectedMemberId = val;
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "Amount (₹)",
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("Cancel")),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text("Save")),
        ],
      ),
    );

    if (ok != true) return;

    final newAmount = int.tryParse(amountCtrl.text.trim()) ?? 0;
    if (newAmount <= 0) return;

    try {
      await Supabase.instance.client.from("budget_contributions").update({
        "member_id": selectedMemberId,
        "amount": newAmount,
      }).eq("id", contributionId);

      await loadBudgetData();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Contribution updated ✅")),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Edit failed: $e")),
      );
    }
  }

  Future<void> deleteContribution(String contributionId) async {
    if (!canManageBudget()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Only Owner/Admin can delete contributions")),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Delete Contribution?"),
        content: const Text("This will remove it permanently."),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("Cancel")),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text("Delete")),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await Supabase.instance.client
          .from("budget_contributions")
          .delete()
          .eq("id", contributionId);

      await loadBudgetData();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Contribution deleted ✅")),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Delete failed: $e")),
      );
    }
  }

  // ------------------- UI -------------------

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());

    final name = group?["name"] ?? "Group";
    final targetBudget = group?["target_budget"] as int?;

    final collected = _totalCollected();
    final contributedMap = contributedByMember();

    final expectedShare =
        targetBudget == null ? null : expectedSharePerMember(targetBudget);

    final remainingToCollect =
        targetBudget == null ? null : (targetBudget - collected);

    return RefreshIndicator(
      onRefresh: loadBudgetData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Header card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        targetBudget == null
                            ? "Target Budget: Not set"
                            : "Target Budget: ₹$targetBudget",
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (canManageBudget())
                        IconButton(
                          onPressed: editTargetBudgetDialog,
                          icon: const Icon(Icons.edit),
                        ),
                    ],
                  ),

                  if (expectedShare != null) ...[
                    const SizedBox(height: 4),
                    Text("Expected share per member: ₹$expectedShare"),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Wallet / pool card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Wallet (Group Pool)",
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text("Collected so far: ₹$collected"),
                  Text("Spent from pool: ₹$poolSpent"),
                  const SizedBox(height: 6),
                  Text(
                    poolBalance >= 0
                        ? "Remaining Pool: ₹$poolBalance ✅"
                        : "Pool exceeded by ₹${poolBalance.abs()} ❌",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: poolBalance >= 0 ? Colors.green : Colors.red,
                    ),
                  ),
                  if (remainingToCollect != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      remainingToCollect <= 0
                          ? "Remaining to collect: ₹0 ✅"
                          : "Remaining to collect: ₹$remainingToCollect",
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: remainingToCollect <= 0 ? Colors.green : null,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Add contribution
          if (canManageBudget())
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.add),
                label: const Text("Add Contribution"),
                onPressed: addContributionDialog,
              ),
            )
          else
            Card(
              color: Colors.grey.shade100,
              child: const ListTile(
                leading: Icon(Icons.lock_outline),
                title: Text("Only Owner/Admin can add contributions"),
              ),
            ),

          const SizedBox(height: 18),

          const Text(
            "Members (Expected vs Actual)",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),

          ...members.map((m) {
            final memberId = m["id"];
            final memberName = m["member_name"] ?? "Member";
            final role = (m["role"] ?? "MEMBER").toString();
            final contributed = contributedMap[memberId] ?? 0;

            final expected = expectedShare ?? 0;
            final remainingContribution =
                expectedShare == null ? null : (expected - contributed);

            final owes = remainingContribution != null && remainingContribution > 0;

            return Card(
              color: owes ? Colors.red.shade50 : null,
              child: ListTile(
                leading: const Icon(Icons.person),
                title: Text("$memberName  ${roleBadge(role)}"),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Contributed: ₹$contributed"),
                    if (expectedShare != null) Text("Expected: ₹$expected"),
                    if (remainingContribution != null)
                      Text(
                        remainingContribution <= 0
                            ? "Remaining: ₹0 ✅"
                            : "Remaining: ₹$remainingContribution",
                        style: TextStyle(
                          fontWeight: owes ? FontWeight.bold : FontWeight.normal,
                          color: owes ? Colors.red : null,
                        ),
                      ),
                  ],
                ),
              ),
            );
          }),

          const SizedBox(height: 18),

          // Contribution history
          const Text(
            "Contribution History",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),

          if (contributions.isEmpty)
            const Center(child: Text("No contributions yet"))
          else
            ...contributions.map((c) {
              final contributionId = c["id"] as String;
              final memberId = c["member_id"] as String;
              final amount = (c["amount"] ?? 0) as int;
              final createdAt = c["created_at"];
              final createdBy = (c["created_by_user_id"] ?? "").toString();
              final createdByName =
                  (c["created_by_name_cache"] ?? "Unknown").toString();

              final memberName = memberNameById(memberId);
              final timeLabel = formatTime(createdAt);

              return Card(
                child: ListTile(
                  leading: const Icon(Icons.account_balance_wallet_outlined),
                  title: Text("$memberName contributed ₹$amount"),
                  subtitle: Text(
                    timeLabel.isEmpty
                        ? "Added by: $createdByName"
                        : "$timeLabel\nAdded by: $createdByName",
                  ),
                  isThreeLine: true,
                  trailing: canManageBudget()
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: "Edit",
                              icon: const Icon(Icons.edit),
                              onPressed: () => editContributionDialog(c),
                            ),
                            IconButton(
                              tooltip: "Delete",
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => deleteContribution(contributionId),
                            ),
                          ],
                        )
                      : null,
                ),
              );
            }),

          const SizedBox(height: 40),
        ],
      ),
    );
  }
}
