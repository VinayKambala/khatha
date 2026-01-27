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

  List<Map<String, dynamic>> members = [];
  List<Map<String, dynamic>> expenses = [];
  List<Map<String, dynamic>> splits = [];
  List<Map<String, dynamic>> contributions = [];

  // Computed
  Map<String, int> contributedBy = {}; // memberId -> total contributed
  Map<String, int> poolConsumedBy = {}; // memberId -> consumed share from POOL expenses
  Map<String, int> splitNetBy = {}; // memberId -> net from SPLIT expenses only (paid - owed)
  Map<String, int> finalNetBy = {}; // memberId -> final net including pool + split

  @override
  void initState() {
    super.initState();
    loadHybridBalances();
  }

  Future<void> loadHybridBalances() async {
    setState(() => loading = true);

    final client = Supabase.instance.client;

    // 1) members
    final m = await client
        .from("group_members")
        .select()
        .eq("group_id", widget.groupId)
        .order("created_at");

    // 2) expenses
    final e = await client
        .from("expenses")
        .select()
        .eq("group_id", widget.groupId)
        .order("created_at", ascending: false);

    final expenseIds = (e as List).map((x) => x["id"]).toList();

    // 3) expense_splits
    List<dynamic> s = [];
    if (expenseIds.isNotEmpty) {
      s = await client
          .from("expense_splits")
          .select()
          .inFilter("expense_id", expenseIds);
    }

    // 4) contributions
    final c = await client
        .from("budget_contributions")
        .select()
        .eq("group_id", widget.groupId);

    members = List<Map<String, dynamic>>.from(m);
    expenses = List<Map<String, dynamic>>.from(e);
    splits = List<Map<String, dynamic>>.from(s);
    contributions = List<Map<String, dynamic>>.from(c);

    final memberIds = members.map((x) => x["id"] as String).toList();

    // --- init maps ---
    contributedBy = {for (final id in memberIds) id: 0};
    poolConsumedBy = {for (final id in memberIds) id: 0};
    splitNetBy = {for (final id in memberIds) id: 0};

    // --- compute contributions ---
    for (final row in contributions) {
      final memberId = row["member_id"];
      final amount = (row["amount"] ?? 0) as int;
      if (memberId != null && contributedBy.containsKey(memberId)) {
        contributedBy[memberId] = (contributedBy[memberId] ?? 0) + amount;
      }
    }

    // --- separate expenses into POOL and SPLIT types ---
    final Map<String, String> expenseTypeById = {};
    final Map<String, String?> paidByByExpenseId = {};
    final Map<String, int> amountByExpenseId = {};

    for (final ex in expenses) {
      final id = ex["id"] as String;
      final type = (ex["expense_type"] ?? "SPLIT") as String;
      expenseTypeById[id] = type;
      paidByByExpenseId[id] = ex["paid_by_member_id"];
      amountByExpenseId[id] = (ex["amount"] ?? 0) as int;
    }

    // --- compute pool consumption (POOL expenses) ---
    for (final sp in splits) {
      final expenseId = sp["expense_id"];
      final memberId = sp["member_id"];
      final share = (sp["share_amount"] ?? 0) as int;

      if (expenseId == null || memberId == null) continue;
      if (!poolConsumedBy.containsKey(memberId)) continue;

      final type = expenseTypeById[expenseId] ?? "SPLIT";

      if (type == "POOL") {
        poolConsumedBy[memberId] = (poolConsumedBy[memberId] ?? 0) + share;
      }
    }

    // --- compute splitwise net (SPLIT expenses) ---
    // SPLIT rule:
    // payer gets +amount
    // each split member gets -share_amount
    for (final ex in expenses) {
      final expenseId = ex["id"] as String;
      final type = expenseTypeById[expenseId] ?? "SPLIT";

      if (type != "SPLIT") continue;

      final paidBy = paidByByExpenseId[expenseId];
      final amount = amountByExpenseId[expenseId] ?? 0;

      if (paidBy != null && splitNetBy.containsKey(paidBy)) {
        splitNetBy[paidBy] = (splitNetBy[paidBy] ?? 0) + amount;
      }
    }

    for (final sp in splits) {
      final expenseId = sp["expense_id"];
      final memberId = sp["member_id"];
      final share = (sp["share_amount"] ?? 0) as int;

      if (expenseId == null || memberId == null) continue;
      if (!splitNetBy.containsKey(memberId)) continue;

      final type = expenseTypeById[expenseId] ?? "SPLIT";
      if (type != "SPLIT") continue;

      splitNetBy[memberId] = (splitNetBy[memberId] ?? 0) - share;
    }

    // --- final net calculation ---
    // Pool net = contributed - poolConsumed
    // Split net = splitNetBy already
    // Final = pool net + split net
    finalNetBy = {for (final id in memberIds) id: 0};
    for (final id in memberIds) {
      final poolNet = (contributedBy[id] ?? 0) - (poolConsumedBy[id] ?? 0);
      final splitNet = splitNetBy[id] ?? 0;
      finalNetBy[id] = poolNet + splitNet;
    }

    setState(() => loading = false);
  }

  String memberName(String memberId) {
    final found = members.where((m) => m["id"] == memberId).toList();
    if (found.isEmpty) return "Member";
    return found.first["member_name"] ?? "Member";
  }

  String memberRoleBadge(String memberId) {
    final found = members.where((m) => m["id"] == memberId).toList();
    if (found.isEmpty) return "";
    final role = found.first["role"] ?? "MEMBER";
    if (role == "OWNER") return "🥇";
    if (role == "ADMIN") return "🥈";
    return "";
  }

  // Greedy settle-up based on finalNetBy
  List<Map<String, dynamic>> buildSettleUp() {
    final creditors = <Map<String, dynamic>>[];
    final debtors = <Map<String, dynamic>>[];

    finalNetBy.forEach((memberId, net) {
      if (net > 0) {
        creditors.add({"id": memberId, "amount": net});
      } else if (net < 0) {
        debtors.add({"id": memberId, "amount": -net}); // store positive
      }
    });

    creditors.sort((a, b) => (b["amount"] as int).compareTo(a["amount"] as int));
    debtors.sort((a, b) => (b["amount"] as int).compareTo(a["amount"] as int));

    final settlements = <Map<String, dynamic>>[];

    int i = 0, j = 0;
    while (i < debtors.length && j < creditors.length) {
      final debtor = debtors[i];
      final creditor = creditors[j];

      final payAmount = (debtor["amount"] as int) < (creditor["amount"] as int)
          ? debtor["amount"] as int
          : creditor["amount"] as int;

      settlements.add({
        "from": debtor["id"],
        "to": creditor["id"],
        "amount": payAmount,
      });

      debtor["amount"] = (debtor["amount"] as int) - payAmount;
      creditor["amount"] = (creditor["amount"] as int) - payAmount;

      if (debtor["amount"] == 0) i++;
      if (creditor["amount"] == 0) j++;
    }

    return settlements;
  }

  Widget moneyText(int value) {
    return Text(
      value >= 0 ? "+₹$value" : "-₹${-value}",
      style: TextStyle(
        fontWeight: FontWeight.bold,
        color: value >= 0 ? Colors.green : Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settlements = buildSettleUp();

    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: loadHybridBalances,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            "Budget Pool (Contributed vs Consumed)",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),

          ...members.map((m) {
            final id = m["id"] as String;
            final name = m["member_name"] ?? "Member";

            final contributed = contributedBy[id] ?? 0;
            final consumed = poolConsumedBy[id] ?? 0;
            final poolNet = contributed - consumed;

            return Card(
              child: ListTile(
                title: Text("$name ${memberRoleBadge(id)}"),
                subtitle: Text("Contributed ₹$contributed • Consumed ₹$consumed"),
                trailing: moneyText(poolNet),
              ),
            );
          }),

          const SizedBox(height: 20),

          const Text(
            "Splitwise Expenses Net",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),

          ...members.map((m) {
            final id = m["id"] as String;
            final name = m["member_name"] ?? "Member";
            final net = splitNetBy[id] ?? 0;

            return Card(
              child: ListTile(
                title: Text("$name ${memberRoleBadge(id)}"),
                subtitle: const Text("Net from SPLIT expenses only"),
                trailing: moneyText(net),
              ),
            );
          }),

          const SizedBox(height: 20),

          const Text(
            "Final Net (Pool + Split)",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),

          ...members.map((m) {
            final id = m["id"] as String;
            final name = m["member_name"] ?? "Member";
            final net = finalNetBy[id] ?? 0;

            return Card(
              child: ListTile(
                title: Text("$name ${memberRoleBadge(id)}"),
                subtitle: const Text("Positive = receive, Negative = owes"),
                trailing: moneyText(net),
              ),
            );
          }),

          const SizedBox(height: 20),

          const Text(
            "Settle Up Suggestions",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),

          if (settlements.isEmpty)
            const Text("All settled ✅")
          else
            ...settlements.map((s) {
              final fromName = memberName(s["from"]);
              final toName = memberName(s["to"]);
              final amt = s["amount"];

              return Card(
                child: ListTile(
                  leading: const Icon(Icons.currency_rupee),
                  title: Text("$fromName → $toName"),
                  subtitle: Text("Pay ₹$amt"),
                ),
              );
            }),

          const SizedBox(height: 40),
        ],
      ),
    );
  }

}
