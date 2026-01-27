import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class GroupScreen extends StatefulWidget {
  final String groupId;
  const GroupScreen({super.key, required this.groupId});

  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<GroupScreen> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  Map<String, dynamic>? group;
  List<Map<String, dynamic>> expenses = [];
  bool _loading = true;

  Future<void> loadGroupAndExpenses() async {
    setState(() => _loading = true);

    final client = Supabase.instance.client;

    final groupData = await client
        .from("groups")
        .select()
        .eq("id", widget.groupId)
        .single();

    final expenseData = await client
        .from("expenses")
        .select()
        .eq("group_id", widget.groupId)
        .order("created_at", ascending: false);

    setState(() {
      group = groupData;
      expenses = List<Map<String, dynamic>>.from(expenseData);
      _loading = false;
    });
  }

  int getTotalSpent() {
    int sum = 0;
    for (final e in expenses) {
      sum += (e["amount"] ?? 0) as int;
    }
    return sum;
  }

  Future<void> addExpense() async {
    final amount = int.tryParse(_amountController.text.trim());
    final note = _noteController.text.trim();

    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Enter valid amount")),
      );
      return;
    }

    final client = Supabase.instance.client;

    await client.from("expenses").insert({
      "group_id": widget.groupId,
      "amount": amount,
      "note": note.isEmpty ? null : note,
    });

    _amountController.clear();
    _noteController.clear();

    await loadGroupAndExpenses();
  }

  @override
  void initState() {
    super.initState();
    loadGroupAndExpenses();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final groupName = group?["name"] ?? "Group";
    final budget = group?["budget"] ?? 0;
    final inviteCode = group?["invite_code"] ?? "N/A";

    final spent = getTotalSpent();
    final remaining = budget - spent;

    return Scaffold(
      appBar: AppBar(title: Text(groupName)),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text("Invite Code: $inviteCode"),
            const SizedBox(height: 12),

            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text("Budget: ₹$budget", style: const TextStyle(fontSize: 18)),
                    const SizedBox(height: 8),
                    Text("Spent: ₹$spent", style: const TextStyle(fontSize: 18)),
                    const SizedBox(height: 8),
                    Text(
                      "Remaining: ₹$remaining",
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "Amount (₹)",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),

            TextField(
              controller: _noteController,
              decoration: const InputDecoration(
                labelText: "Reason (optional)",
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: addExpense,
                child: const Text("Add Expense"),
              ),
            ),

            const SizedBox(height: 16),
            const Text(
              "Expenses History",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),

            Expanded(
              child: expenses.isEmpty
                  ? const Center(child: Text("No expenses yet"))
                  : ListView.builder(
                      itemCount: expenses.length,
                      itemBuilder: (context, index) {
                        final e = expenses[index];
                        final amount = e["amount"] ?? 0;
                        final note = e["note"] ?? "";

                        return ListTile(
                          title: Text("₹$amount"),
                          subtitle: note.toString().isEmpty ? null : Text(note),
                        );
                      },
                    ),
            )
          ],
        ),
      ),
    );
  }
}

