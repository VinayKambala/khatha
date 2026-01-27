import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'balances_screen.dart';
import 'package:flutter/services.dart';
import 'balances_screen.dart';
import 'package:share_plus/share_plus.dart';
import 'group_settings_screen.dart';
import 'budget_tab.dart';



class GroupDashboardScreen extends StatefulWidget {
  final String groupId;

  const GroupDashboardScreen({super.key, required this.groupId});

  @override
  State<GroupDashboardScreen> createState() => _GroupDashboardScreenState();
}

class TabBarViewFAB extends StatelessWidget {
  final VoidCallback onAddExpense;

  const TabBarViewFAB({super.key, required this.onAddExpense});

  @override
  Widget build(BuildContext context) {
    final tabIndex = DefaultTabController.of(context).index;

    // Only show + button on Expenses tab (index 0)
    if (tabIndex != 0) return const SizedBox.shrink();

    return FloatingActionButton(
      onPressed: onAddExpense,
      child: const Icon(Icons.add),
    );
  }
}

class ExpensesTab extends StatelessWidget {
  final String inviteCode;
  final int? budget;
  final int spent;
  final int? remaining;
  final List<Map<String, dynamic>> expenses;
  final Future<void> Function(String expenseId) onDeleteExpense;

  const ExpensesTab({
    super.key,
    required this.inviteCode,
    required this.budget,
    required this.spent,
    required this.remaining,
    required this.expenses,
    required this.onDeleteExpense,
  });


  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Invite Code: $inviteCode"),
                const SizedBox(height: 12),
                Text(
                  "Total Spent: ₹$spent",
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (budget != null) ...[
                  Text("Budget: ₹$budget"),
                  const SizedBox(height: 6),
                  Text(
                    "Remaining: ₹$remaining",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ] else
                  const Text("No budget set for this group"),
              ],
            ),
          ),
        ),

        const SizedBox(height: 18),
        const Text(
          "Expenses",
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),

        if (expenses.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 40),
            child: Center(child: Text("No expenses yet. Tap + to add one.")),
          )
        else
          ...expenses.map((ex) {
            final expenseId = ex["id"] as String;   // ✅ ADD THIS
            final amount = ex["amount"] ?? 0;
            final title = (ex["title"] ?? "").toString();

            return Card(
              child: ListTile(
                title: Text("₹$amount"),
                subtitle: title.isEmpty ? null : Text(title),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await onDeleteExpense(expenseId); // ✅ NOW WORKS
                  },
                ),
              ),
            );
          }),
      ],
    );
  }
}
class BalancesTab extends StatelessWidget {
  final String groupId;

  const BalancesTab({super.key, required this.groupId});

  @override
  Widget build(BuildContext context) {
    return BalancesScreen(groupId: groupId);
  }
}
class MembersTab extends StatelessWidget {
  final String groupId;
  final String inviteCode;
  final List<Map<String, dynamic>> members;

  final VoidCallback onInvite;
  final VoidCallback onCopy;

  const MembersTab({
    super.key,
    required this.groupId,
    required this.inviteCode,
    required this.members,
    required this.onInvite,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            title: const Text("Invite Code"),
            subtitle: Text(inviteCode),
            trailing: IconButton(
              icon: const Icon(Icons.copy),
              onPressed: onCopy,
              tooltip: "Copy",
            ),
          ),
        ),

        const SizedBox(height: 12),

        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                icon: const Icon(Icons.share),
                label: const Text("Invite via WhatsApp / Gmail"),
                onPressed: onInvite,
              ),
            ),
          ],
        ),

        const SizedBox(height: 20),

        Text(
          "Members (${members.length})",
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),

        const SizedBox(height: 10),

        if (members.isEmpty)
          const Center(child: Text("No members yet"))
        else
          ...members.map((m) {
            return Card(
              child: ListTile(
                leading: const Icon(Icons.person),
                title: Text(m["member_name"] ?? "Member"),
              ),
            );
          }),
      ],
    );
  }
}


class _GroupDashboardScreenState extends State<GroupDashboardScreen> {
  bool loading = true;
  Map<String, dynamic>? group;

  List<Map<String, dynamic>> members = [];
  List<Map<String, dynamic>> expenses = [];

  @override
  void initState() {
    super.initState();
    loadGroup();
  }

  Future<void> loadGroup() async {
    setState(() => loading = true);

    final client = Supabase.instance.client;

    final g =
        await client.from("groups").select().eq("id", widget.groupId).single();

    final m = await client
        .from("group_members")
        .select()
        .eq("group_id", widget.groupId)
        .order("created_at");

    final e = await client
        .from("expenses")
        .select()
        .eq("group_id", widget.groupId)
        .order("created_at", ascending: false);

    setState(() {
      group = g;
      members = List<Map<String, dynamic>>.from(m);
      expenses = List<Map<String, dynamic>>.from(e);
      loading = false;
    });
  }

  int totalSpent() {
    int sum = 0;
    for (final ex in expenses) {
      sum += (ex["amount"] ?? 0) as int;
    }
    return sum;
  }

Future<void> deleteExpense(String expenseId) async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text("Delete Expense?"),
      content: const Text("This will remove the expense permanently."),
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
    // ✅ expense_splits will auto delete due to ON DELETE CASCADE
    await Supabase.instance.client.from("expenses").delete().eq("id", expenseId);

    await loadGroup();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Expense deleted ✅")),
    );
  } catch (e) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("Delete failed: $e")),
    );
  }
}

Future<void> openAddMemberDialog() async {
  final nameCtrl = TextEditingController();

  final added = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text("Add Member"),
      content: TextField(
        controller: nameCtrl,
        decoration: const InputDecoration(
          labelText: "Member name (ex: Prasanth)",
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
            final name = nameCtrl.text.trim();
            if (name.isEmpty) return;

            try {
              // ✅ avoid duplicates
              final existing = await Supabase.instance.client
                  .from("group_members")
                  .select()
                  .eq("group_id", widget.groupId)
                  .eq("member_name", name)
                  .maybeSingle();

              if (existing != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Member already exists")),
                );
                return;
              }

              await Supabase.instance.client.from("group_members").insert({
                "group_id": widget.groupId,
                "member_name": name,
              });

              if (!mounted) return;
              Navigator.pop(context, true);
            } catch (e) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text("Failed: $e")),
              );
            }
          },
          child: const Text("Add"),
        ),
      ],
    ),
  );

  if (added == true) {
    await loadGroup();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Member added ✅")),
    );
  }
}

Future<String> chooseExpenseType() async {
  // Default to SPLIT
  String type = "SPLIT";

  final chosen = await showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text("Record expense as"),
      content: const Text("Choose how to apply this expense."),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, "SPLIT"),
          child: const Text("Splitwise (Members owe)"),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, "POOL"),
          child: const Text("Use Budget Pool"),
        ),
      ],
    ),
  );

  return chosen ?? type;
}


Future<void> copyInvite(String inviteCode) async {
  await Clipboard.setData(ClipboardData(text: inviteCode));
  if (!mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text("Invite code copied ✅")),
  );
}

Future<void> openInviteSheet(String inviteCode) async {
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




  // ✅ Bottom Sheet: Add Expense
  Future<void> openAddExpenseSheet() async {
  final expenseType = await chooseExpenseType();
    if (members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("No members found in group")),
      );
      return;
    }

    final amountCtrl = TextEditingController();
    final titleCtrl = TextEditingController();

    // Paid By default = first member
    String selectedPaidById = members.first["id"];

    // Default split = all members included
    final Map<String, bool> selectedSplitMembers = {
      for (final m in members) m["id"]: true
    };

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 12,
                // ✅ this prevents keyboard overlap
                bottom: MediaQuery.of(context).viewInsets.bottom + 16,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Add Expense",
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),

                    // Amount
                    TextField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: "Amount (₹)",
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Title
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: "Reason (optional)",
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Paid By dropdown
                    const Text(
                      "Paid by",
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),

                    DropdownButtonFormField<String>(
                      value: selectedPaidById,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                      items: members.map((m) {
                        return DropdownMenuItem<String>(
                          value: m["id"],
                          child: Text(m["member_name"]),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        setModalState(() {
                          selectedPaidById = value;
                        });
                      },
                    ),

                    const SizedBox(height: 16),

                    // Split between
                    const Text(
                      "Split between",
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),

                    Card(
                      child: Column(
                        children: members.map((m) {
                          final memberId = m["id"];
                          final name = m["member_name"];

                          return CheckboxListTile(
                            value: selectedSplitMembers[memberId] ?? false,
                            title: Text(name),
                            onChanged: (val) {
                              setModalState(() {
                                selectedSplitMembers[memberId] = val ?? false;
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ),

                    const SizedBox(height: 12),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.save),
                        label: const Text("Save Expense"),
                        onPressed: () async {
                          final amount =
                              int.tryParse(amountCtrl.text.trim()) ?? 0;
                          final title = titleCtrl.text.trim();

                          // selected members
                          final selectedIds = selectedSplitMembers.entries
                              .where((e) => e.value == true)
                              .map((e) => e.key)
                              .toList();

                          if (amount <= 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text("Enter valid amount")),
                            );
                            return;
                          }

                          if (selectedIds.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content:
                                      Text("Select at least 1 member to split")),
                            );
                            return;
                          }

                          // Equal split calculation
                          final perHead = (amount / selectedIds.length).floor();
                          int remainder = amount - (perHead * selectedIds.length);

                          try {
                            final client = Supabase.instance.client;

                            // 1) insert expense
                            final expense = await client
                                .from("expenses")
                                .insert({
                                  "group_id": widget.groupId,
                                  "title": title.isEmpty ? null : title,
                                  "amount": amount,
                                  "paid_by_member_id": selectedPaidById,
                                  "expense_type": expenseType,
                                })
                                .select()
                                .single();

                            if (expenseType == "POOL") {
                              final currentPool = (group?["pool_balance"] ?? 0) as int;
                              final newPool = currentPool - amount;

                              await client.from("groups").update({
                                "pool_balance": newPool,
                              }).eq("id", widget.groupId);
                            }

                            final expenseId = expense["id"] as String;

                            // 2) insert expense_splits
                            final splits = <Map<String, dynamic>>[];

                            for (final memberId in selectedIds) {
                              int share = perHead;

                              // distribute remainder ₹1 to first members
                              if (remainder > 0) {
                                share += 1;
                                remainder -= 1;
                              }

                              splits.add({
                                "expense_id": expenseId,
                                "member_id": memberId,
                                "share_amount": share,
                              });
                            }

                            await client.from("expense_splits").insert(splits);

                            if (!mounted) return;
                            Navigator.pop(context); // close bottom sheet

                            await loadGroup(); // refresh screen

                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Expense added ✅")),
                            );
                          } catch (e) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text("Error: $e")),
                            );
                          }
                        },
                      ),
                    ),

                    const SizedBox(height: 6),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
    @override
    Widget build(BuildContext context) {
      if (loading) {
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      }

      final groupName = group?["name"] ?? "Group";
      final budget = group?["budget"];
      final invite = group?["invite_code"] ?? "N/A";

      final spent = totalSpent();
      final remaining = budget == null ? null : (budget - spent);

      return DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: AppBar(
            title: Text(groupName),
            bottom: const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.savings), text: "Budget"),
                Tab(icon: Icon(Icons.receipt_long), text: "Expenses"),
                Tab(icon: Icon(Icons.account_balance_wallet), text: "Balances"),
                Tab(icon: Icon(Icons.group), text: "Members"),
              ],
            ),
            actions: [
            IconButton(
              icon: const Icon(Icons.settings),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GroupSettingsScreen(groupId: widget.groupId),
                  ),
                );
              },
              tooltip: "Settings",
            ),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: loadGroup,
                tooltip: "Refresh",
              ),
            ],
          ),

          floatingActionButton: TabBarViewFAB(
            onAddExpense: openAddExpenseSheet,
          ),

          body: TabBarView(
            children: [
              BudgetTab(groupId: widget.groupId),
              ExpensesTab(
                inviteCode: invite,
                budget: budget,
                spent: spent,
                remaining: remaining,
                expenses: expenses,
                onDeleteExpense: deleteExpense,
              ),
              BalancesTab(groupId: widget.groupId),
              MembersTab(
                groupId: widget.groupId,
                inviteCode: invite,
                members: members,
                onInvite: () => openInviteSheet(invite),
                onCopy: () => copyInvite(invite),
              ),
            ],
          ),
        ),
      );
    }
  }

