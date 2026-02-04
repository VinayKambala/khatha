import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class BalancesScreen extends StatefulWidget {
  final String groupId;

  const BalancesScreen({super.key, required this.groupId});

  @override
  State<BalancesScreen> createState() => _BalancesScreenState();
}

class _BalancesScreenState extends State<BalancesScreen> {
  bool loading = true;

  Map<String, dynamic>? group;
  List<Map<String, dynamic>> members = [];
  List<Map<String, dynamic>> expenses = [];
  List<Map<String, dynamic>> splits = [];
  List<Map<String, dynamic>> settlements = [];

  Map<String, String> memberNames = {}; // memberId -> name
  Map<String, String> memberRoles = {}; // memberId -> role

  // debtor -> creditor -> amount
  Map<String, Map<String, int>> owes = {};

  @override
  void initState() {
    super.initState();
    loadBalances();
  }

  Future<void> loadBalances() async {
    setState(() => loading = true);
    final client = Supabase.instance.client;

    try {
      // 1) group
      final g =
          await client.from("groups").select().eq("id", widget.groupId).single();

      // 2) members
      final m = await client
          .from("group_members")
          .select()
          .eq("group_id", widget.groupId)
          .order("created_at");

      final membersList = List<Map<String, dynamic>>.from(m);

      final names = <String, String>{};
      final roles = <String, String>{};
      for (final row in membersList) {
        names[row["id"]] = (row["member_name"] ?? "Member").toString();
        roles[row["id"]] = (row["role"] ?? "MEMBER").toString();
      }

      // 3) expenses
      final e = await client
          .from("expenses")
          .select()
          .eq("group_id", widget.groupId)
          .order("created_at", ascending: false);

      final expenseList = List<Map<String, dynamic>>.from(e);
      final expenseIds = expenseList.map((x) => x["id"]).toList();

      // 4) expense_splits
      List<Map<String, dynamic>> splitList = [];
      if (expenseIds.isNotEmpty) {
        final s = await client
            .from("expense_splits")
            .select()
            .inFilter("expense_id", expenseIds);
        splitList = List<Map<String, dynamic>>.from(s);
      }

      // 5) settlements (your schema)
      final st = await client
          .from("settlements")
          .select()
          .eq("group_id", widget.groupId)
          .order("created_at", ascending: false);

      setState(() {
        group = g;
        members = membersList;
        expenses = expenseList;
        splits = splitList;
        settlements = List<Map<String, dynamic>>.from(st);
        memberNames = names;
        memberRoles = roles;
        loading = false;
      });

      computeHybridBalances();
    } catch (e) {
      setState(() => loading = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Load balances failed: $e")),
      );
    }
  }

  String? getOwnerMemberId() {
    for (final m in members) {
      if ((m["role"] ?? "") == "OWNER") return m["id"];
    }
    return null;
  }

  void addOwes(String debtorId, String creditorId, int amount) {
    if (amount <= 0) return;
    owes[debtorId] ??= {};
    owes[debtorId]![creditorId] = (owes[debtorId]![creditorId] ?? 0) + amount;
  }

  void subtractOwes(String debtorId, String creditorId, int amount) {
    if (amount <= 0) return;

    owes[debtorId] ??= {};
    owes[debtorId]![creditorId] =
        (owes[debtorId]![creditorId] ?? 0) - amount;

    if ((owes[debtorId]![creditorId] ?? 0) <= 0) {
      owes[debtorId]!.remove(creditorId);
    }

    if (owes[debtorId]!.isEmpty) {
      owes.remove(debtorId);
    }
  }

  void computeHybridBalances() {
    owes = {};

    if (members.isEmpty) {
      setState(() {});
      return;
    }

    final ownerId = getOwnerMemberId();
    final targetBudget = group?["target_budget"] as int?;
    final expectedShare =
        (targetBudget == null || members.isEmpty) ? null : (targetBudget ~/ members.length);

    // ✅ PART 1: SPLIT expenses (Splitwise)
    for (final ex in expenses) {
      final type = (ex["expense_type"] ?? "SPLIT").toString();
      if (type != "SPLIT") continue;

      final expenseId = ex["id"];
      final paidBy = ex["paid_by_member_id"];
      if (paidBy == null) continue;

      final exSplits = splits.where((s) => s["expense_id"] == expenseId).toList();

      for (final sp in exSplits) {
        final memberId = sp["member_id"];
        final share = (sp["share_amount"] ?? 0) as int;

        if (memberId == null || share <= 0) continue;
        if (memberId == paidBy) continue;

        // member owes payer
        addOwes(memberId.toString(), paidBy.toString(), share);
      }
    }

    // ✅ PART 2: POOL expenses => only excess owed to OWNER
    if (expectedShare != null && ownerId != null) {
      final poolUsed = <String, int>{};

      for (final ex in expenses) {
        final type = (ex["expense_type"] ?? "SPLIT").toString();
        if (type != "POOL") continue;

        final expenseId = ex["id"];
        final exSplits = splits.where((s) => s["expense_id"] == expenseId).toList();

        for (final sp in exSplits) {
          final memberId = sp["member_id"];
          final share = (sp["share_amount"] ?? 0) as int;
          if (memberId == null || share <= 0) continue;

          final id = memberId.toString();
          poolUsed[id] = (poolUsed[id] ?? 0) + share;
        }
      }

      for (final entry in poolUsed.entries) {
        final memberId = entry.key;
        final used = entry.value;
        final excess = used - expectedShare;

        if (excess > 0 && memberId != ownerId) {
          addOwes(memberId, ownerId, excess);
        }
      }
    }

    // ✅ PART 3: subtract settlements (your schema)
    // settlement means: paid_by_member_id paid received_by_member_id some amount
    for (final st in settlements) {
      final paidById = st["paid_by_member_id"]?.toString();
      final receivedById = st["received_by_member_id"]?.toString();
      final amount = (st["amount"] ?? 0) as int;

      if (paidById == null || receivedById == null || amount <= 0) continue;

      // this reduces debtor->creditor
      subtractOwes(paidById, receivedById, amount);
    }

    setState(() {});
  }

  List<Map<String, dynamic>> buildOweList() {
    final list = <Map<String, dynamic>>[];

    owes.forEach((debtorId, toMap) {
      toMap.forEach((creditorId, amount) {
        if (amount <= 0) return;
        list.add({
          "from_id": debtorId,
          "to_id": creditorId,
          "from_name": memberNames[debtorId] ?? "Member",
          "to_name": memberNames[creditorId] ?? "Member",
          "amount": amount,
        });
      });
    });

    list.sort((a, b) => (b["amount"] as int).compareTo(a["amount"] as int));
    return list;
  }

  Future<void> settleDialog(Map<String, dynamic> row) async {
    final debtorId = row["from_id"].toString();
    final creditorId = row["to_id"].toString();
    final amount = row["amount"] as int;

    final debtorName = row["from_name"].toString();
    final creditorName = row["to_name"].toString();

    final noteCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Settle Up"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("$debtorName → $creditorName"),
            const SizedBox(height: 6),
            Text("Amount: ₹$amount",
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: "Note (optional)",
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
            child: const Text("Mark Settled"),
          ),
        ],
      ),
    );

    if (ok != true) return;

    try {
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser!.id;

      // ✅ insert settlement with YOUR column names
      await client.from("settlements").insert({
        "group_id": widget.groupId,
        "paid_by_member_id": debtorId,
        "received_by_member_id": creditorId,
        "amount": amount,
        "settlement_type": "MANUAL",
        "note": noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
        "created_by_user_id": userId,
      });

      await loadBalances();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Settled ✅")),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Settle failed: $e")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final ownerId = getOwnerMemberId();
    final ownerName = ownerId == null ? "Owner" : (memberNames[ownerId] ?? "Owner");

    final oweList = buildOweList();

    return RefreshIndicator(
      onRefresh: loadBalances,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Hybrid Balances",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text("Owner: $ownerName"),
                  const SizedBox(height: 6),
                  const Text(
                    "✅ Split: members owe payer\n"
                    "✅ Pool: only excess over share owed to Owner\n"
                    "✅ Settlements reduce balances automatically",
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          if (oweList.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.only(top: 50),
                child: Text("No balances to settle ✅"),
              ),
            )
          else
            ...oweList.map((row) {
              final fromName = row["from_name"];
              final toName = row["to_name"];
              final amount = row["amount"];

              final isToOwner = (row["to_id"] == ownerId);

              return Card(
                color: isToOwner ? Colors.orange.shade50 : null,
                child: ListTile(
                  title: Text("$fromName owes ₹$amount"),
                  subtitle: Text("→ $toName"),
                  trailing: ElevatedButton(
                    onPressed: () => settleDialog(row),
                    child: const Text("Settle"),
                  ),
                ),
              );
            }),

          const SizedBox(height: 30),
        ],
      ),
    );
  }
}
