import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'balances_screen.dart';
import 'group_settings_screen.dart';
import 'budget_tab.dart';

class GroupDashboardScreen extends StatefulWidget {
  final String groupId;

  const GroupDashboardScreen({super.key, required this.groupId});

  @override
  State<GroupDashboardScreen> createState() => _GroupDashboardScreenState();
}

// ✅ FAB shown only on Expenses tab (index 1)
class TabBarViewFAB extends StatelessWidget {
  const TabBarViewFAB({
    super.key,
    required this.onAddExpense,
    required this.onAddContribution,
    required this.canAddContribution,
  });

  final VoidCallback onAddExpense;
  final VoidCallback onAddContribution;
  final bool canAddContribution;

  @override
  Widget build(BuildContext context) {
    final tabController = DefaultTabController.of(context);

    // ✅ Rebuild when tab changes
    return AnimatedBuilder(
      animation: tabController,
      builder: (context, child) {
        final tabIndex = tabController.index;

        // ✅ Budget Tab (index 0) -> Contribution FAB
        if (tabIndex == 0) {
          if (!canAddContribution) return const SizedBox.shrink();
          return FloatingActionButton.extended(
            onPressed: onAddContribution,
            icon: const Icon(Icons.add),
            label: const Text("Contribution"),
          );
        }

        // ✅ Expenses Tab (index 1) -> Expense FAB
        if (tabIndex == 1) {
          return FloatingActionButton(
            onPressed: onAddExpense,
            child: const Icon(Icons.add),
          );
        }

        // ✅ No FAB for other tabs
        return const SizedBox.shrink();
      },
    );
  }
}


// -------------------- EXPENSES TAB --------------------

class ExpensesTab extends StatelessWidget {
  final String inviteCode;
  final int? targetBudget;
  final int spent;
  final int? remaining;
  final List<Map<String, dynamic>> expenses;

  final Future<void> Function(String expenseId) onDeleteExpense;

  const ExpensesTab({
    super.key,
    required this.inviteCode,
    required this.targetBudget,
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
                if (targetBudget != null) ...[
                  Text("Target Budget: ₹$targetBudget"),
                  const SizedBox(height: 6),
                  Text(
                    "Remaining: ₹$remaining",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ] else
                  const Text("No target budget set for this group"),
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
            final expenseId = ex["id"] as String;
            final amount = ex["amount"] ?? 0;
            final reason = (ex["title"] ?? "").toString();

            final paidBy = (ex["paid_by_name_cache"] ?? "Someone").toString();
            final type = (ex["expense_type"] ?? "SPLIT").toString();

            return Card(
              child: ListTile(
                title: Text("$paidBy paid ₹$amount"),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (reason.isNotEmpty) Text(reason),
                    const SizedBox(height: 4),
                    Text(
                      type == "POOL" ? "Type: Pool (uses budget)" : "Type: Split (members owe)",
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await onDeleteExpense(expenseId);
                  },
                ),
              ),
            );
          }),
      ],
    );
  }
}

// -------------------- BALANCES TAB --------------------

class BalancesTab extends StatelessWidget {
  final String groupId;
  const BalancesTab({super.key, required this.groupId});

  @override
  Widget build(BuildContext context) {
    return BalancesScreen(groupId: groupId);
  }
}

// -------------------- MEMBERS TAB --------------------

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

  String badge(String role) {
    if (role == "OWNER") return "🥇 Owner";
    if (role == "ADMIN") return "🥈 Admin";
    return "👤 Member";
  }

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
            ),
          ),
        ),
        const SizedBox(height: 12),

        ElevatedButton.icon(
          icon: const Icon(Icons.share),
          label: const Text("Invite via WhatsApp / Gmail"),
          onPressed: onInvite,
        ),

        const SizedBox(height: 20),
        Text(
          "Members (${members.length})",
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),

        ...members.map((m) {
          final name = (m["member_name"] ?? "Member").toString();
          final role = (m["role"] ?? "MEMBER").toString();

          return Card(
            child: ListTile(
              leading: const Icon(Icons.person),
              title: Text(name),
              subtitle: Text(badge(role)),
            ),
          );
        }),
      ],
    );
  }
}

// -------------------- MAIN SCREEN --------------------

class _GroupDashboardScreenState extends State<GroupDashboardScreen> {
  bool loading = true;

  Map<String, dynamic>? group;
  List<Map<String, dynamic>> members = [];
  List<Map<String, dynamic>> expenses = [];

  String myRole = "MEMBER";

  @override
  void initState() {
    super.initState();
    loadGroup();
  }

  bool isOwnerOrAdmin() => myRole == "OWNER" || myRole == "ADMIN";

  Future<void> openAddContributionDialog() async {
    if (!isOwnerOrAdmin()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Only Owner/Admin can add contributions")),
      );
      return;
    }

    if (members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("No members found in group")),
      );
      return;
    }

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
              items: members.map((m) {
                return DropdownMenuItem<String>(
                  value: m["id"],
                  child: Text(m["member_name"]),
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
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Enter valid amount")),
      );
      return;
    }

    try {
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser!.id;

      // ✅ fetch profile name for created_by_name_cache
      final profile = await client
          .from("profiles")
          .select("full_name")
          .eq("user_id", userId)
          .maybeSingle();

      final fullName = (profile?["full_name"] ?? "User").toString();

      await client.from("budget_contributions").insert({
        "group_id": widget.groupId,
        "member_id": selectedMemberId,
        "amount": amount,
        "created_by_user_id": userId,
        "created_by_name_cache": fullName,
      });

      await loadGroup();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Contribution added ✅")),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Contribution failed: $e")),
      );
    }
  }


  Future<void> loadGroup() async {
    setState(() => loading = true);

    try {
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser!.id;

      final g = await client.from("groups").select().eq("id", widget.groupId).single();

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

      final membersList = List<Map<String, dynamic>>.from(m);

      final me = membersList.firstWhere(
        (x) => x["user_id"] == userId,
        orElse: () => {},
      );

      setState(() {
        group = g;
        members = membersList;
        expenses = List<Map<String, dynamic>>.from(e);
        myRole = (me["role"] ?? "MEMBER").toString();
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
      await Supabase.instance.client.from("expenses").delete().eq("id", expenseId);
      await loadGroup();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Expense deleted ✅")),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Delete failed: $e")),
      );
    }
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

  Future<String> chooseExpenseType() async {
    // default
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
          if (isOwnerOrAdmin())
            ElevatedButton(
              onPressed: () => Navigator.pop(context, "POOL"),
              child: const Text("Use Budget Pool"),
            ),
        ],
      ),
    );

    return chosen ?? type;
  }

  Future<void> openAddExpenseSheet() async {
    if (members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("No members found in group")),
      );
      return;
    }

    final expenseType = await chooseExpenseType();

    // ✅ enforce privileges
    if (expenseType == "POOL" && !isOwnerOrAdmin()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Only Owner/Admin can use Pool budget")),
      );
      return;
    }

    final amountCtrl = TextEditingController();
    final titleCtrl = TextEditingController();

    String selectedPaidById = members.first["id"];

    final Map<String, bool> selectedSplitMembers = {
      for (final m in members) m["id"]: true,
    };

    final List<Map<String, dynamic>> paidByCandidates =
        expenseType == "POOL"
            ? members.where((m) {
                final role = (m["role"] ?? "MEMBER").toString();
                return role == "OWNER" || role == "ADMIN";
              }).toList()
            : members;
    selectedPaidById = paidByCandidates.first["id"];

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
                bottom: MediaQuery.of(context).viewInsets.bottom + 16,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      expenseType == "POOL" ? "Add Pool Expense" : "Add Split Expense",
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),

                    TextField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: "Amount (₹)",
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: "Reason (optional)",
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),

                    const Text("Paid by",
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),

                    DropdownButtonFormField<String>(
                      value: selectedPaidById,
                      decoration: const InputDecoration(border: OutlineInputBorder()),
                      items: members.map((m) {
                        return DropdownMenuItem<String>(
                          value: m["id"],
                          child: Text(m["member_name"]),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        setModalState(() => selectedPaidById = value);
                      },
                    ),

                    const SizedBox(height: 16),

                    const Text("Split between",
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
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
                          final amount = int.tryParse(amountCtrl.text.trim()) ?? 0;
                          final title = titleCtrl.text.trim();

                          final selectedIds = selectedSplitMembers.entries
                              .where((e) => e.value == true)
                              .map((e) => e.key)
                              .toList();

                          if (amount <= 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Enter valid amount")),
                            );
                            return;
                          }

                          if (selectedIds.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Select at least 1 member")),
                            );
                            return;
                          }

                          // ✅ Equal split
                          final perHead = (amount / selectedIds.length).floor();
                          int remainder = amount - (perHead * selectedIds.length);

                          try {
                            final client = Supabase.instance.client;
                            final userId = client.auth.currentUser!.id;

                            final paidByName = members
                                .firstWhere((m) => m["id"] == selectedPaidById)["member_name"]
                                .toString();

                            // 1) Insert expense
                            final expense = await client
                                .from("expenses")
                                .insert({
                                  "group_id": widget.groupId,
                                  "title": title.isEmpty ? null : title,
                                  "amount": amount,
                                  "paid_by_member_id": selectedPaidById,
                                  "expense_type": expenseType,
                                  "created_by_user_id": userId,
                                  "paid_by_name_cache": paidByName,
                                })
                                .select()
                                .single();

                            final expenseId = expense["id"] as String;

                            // 2) Insert splits
                            final splits = <Map<String, dynamic>>[];

                            for (final memberId in selectedIds) {
                              int share = perHead;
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
                            Navigator.pop(context);

                            await loadGroup();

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
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final groupName = group?["name"] ?? "Group";
    final targetBudget = group?["target_budget"] as int?;
    final invite = group?["invite_code"] ?? "N/A";

    final spent = totalSpent();
    final remaining = targetBudget == null ? null : (targetBudget - spent);

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text("$groupName ($myRole)"),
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
              tooltip: "Settings",
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GroupSettingsScreen(groupId: widget.groupId),
                  ),
                );
              },
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: "Refresh",
              onPressed: loadGroup,
            ),
          ],
        ),

        floatingActionButton: TabBarViewFAB(
          onAddExpense: openAddExpenseSheet,
          onAddContribution: openAddContributionDialog,
          canAddContribution: isOwnerOrAdmin(),
        ),

        body: TabBarView(
          children: [
            BudgetTab(groupId: widget.groupId),
            ExpensesTab(
              inviteCode: invite,
              targetBudget: targetBudget,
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
