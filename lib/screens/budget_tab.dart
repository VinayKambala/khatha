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

  // computed pool values
  int poolSpent = 0;
  int poolBalance = 0;

  // current user member info in this group
  // NOTE: You have "No Login", so this is a placeholder.
  // For now we treat OWNER as manager.
  Map<String, dynamic>? myMemberRow;

  @override
  void initState() {
    super.initState();
    loadBudgetData();
  }

  Future<void> loadBudgetData() async {
    setState(() => loading = true);

    final client = Supabase.instance.client;

    // 1) group
    final g = await client.from("groups").select().eq("id", widget.groupId).single();

    // 2) members
    final m = await client
        .from("group_members")
        .select()
        .eq("group_id", widget.groupId)
        .order("created_at");

    // 3) contributions
    final c = await client
        .from("budget_contributions")
        .select()
        .eq("group_id", widget.groupId)
        .order("created_at", ascending: false);

    // 4) POOL expenses amount sum
    final poolExpenses = await client
        .from("expenses")
        .select("amount")
        .eq("group_id", widget.groupId)
        .eq("expense_type", "POOL");

    int poolSpentCalc = 0;
    for (final row in poolExpenses) {
      poolSpentCalc += (row["amount"] ?? 0) as int;
    }

    // find OWNER (manager placeholder)
    final owner = (m as List)
        .map((x) => x as Map<String, dynamic>)
        .firstWhere((x) => x["role"] == "OWNER", orElse: () => {});

    final contributionsList = List<Map<String, dynamic>>.from(c);
    final collected = _totalCollected(contributionsList);
    final computedPoolBalance = collected - poolSpentCalc;

    setState(() {
      group = g;
      members = List<Map<String, dynamic>>.from(m);
      contributions = contributionsList;
      poolSpent = poolSpentCalc;
      poolBalance = computedPoolBalance;
      myMemberRow = owner.isEmpty ? null : owner;
      loading = false;
    });
  }

  // ---------- helpers ----------

  int _totalCollected(List<Map<String, dynamic>> contribs) {
    int sum = 0;
    for (final row in contribs) {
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

  bool canManageBudget() {
    final role = myMemberRow?["role"];
    return role == "OWNER" || role == "ADMIN";
  }

  String roleBadge(String role) {
    if (role == "OWNER") return "🥇 Owner";
    if (role == "ADMIN") return "🥈 Admin";
    return "👤 Member";
  }

  int expectedSharePerMember(int targetBudget) {
    if (members.isEmpty) return 0;
    return (targetBudget / members.length).floor();
  }

  // ---------- actions ----------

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

    final newTarget = int.tryParse(ctrl.text.trim());
    if (newTarget == null || newTarget <= 0) return;

    await Supabase.instance.client
        .from("groups")
        .update({"target_budget": newTarget})
        .eq("id", widget.groupId);

    await loadBudgetData();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Target budget updated ✅")),
    );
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
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Add"),
          ),
        ],
      ),
    );

    if (ok != true) return;

    final amount = int.tryParse(amountCtrl.text.trim()) ?? 0;
    if (amount <= 0) return;

    try {
      await Supabase.instance.client.from("budget_contributions").insert({
        "group_id": widget.groupId,
        "member_id": selectedMemberId,
        "amount": amount,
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

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final name = group?["name"] ?? "Group";
    final targetBudget = group?["target_budget"] as int?;

    final collected = _totalCollected(contributions);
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
          // Group + Target Budget Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),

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
                          tooltip: "Edit target budget",
                        ),
                    ],
                  ),

                  if (expectedShare != null) ...[
                    const SizedBox(height: 4),
                    Text("Expected share per member (default equal): ₹$expectedShare"),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Pool Status Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Pool Status",
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),

                  Text("Collected so far: ₹$collected"),
                  const SizedBox(height: 6),

                  Text("Spent from pool: ₹$poolSpent"),
                  const SizedBox(height: 6),

                  Text(
                    poolBalance >= 0
                        ? "Remaining Pool Budget: ₹$poolBalance ✅"
                        : "Budget Exceeded By: ₹${poolBalance.abs()} ❌",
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

          // Add Contribution Button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text("Add Contribution (Owner/Admin)"),
              onPressed: addContributionDialog,
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            "Members & Contributions",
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
                    if (expectedShare != null) Text("Expected share: ₹$expected"),
                    if (remainingContribution != null)
                      Text(
                        remainingContribution <= 0
                            ? "Remaining contribution: ₹0 ✅"
                            : "Remaining contribution: ₹$remainingContribution",
                        style: TextStyle(
                          fontWeight: owes ? FontWeight.bold : FontWeight.normal,
                          color: owes ? Colors.red : null,
                        ),
                      ),
                  ],
                ),
                trailing: owes
                    ? const Text(
                        "OWES",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      )
                    : const Icon(Icons.check_circle, color: Colors.green),
              ),
            );
          }),

          const SizedBox(height: 40),
        ],
      ),
    );
  }
}
