import 'package:supabase_flutter/supabase_flutter.dart';

Future<String> getMyRole(String groupId) async {
  final userId = Supabase.instance.client.auth.currentUser!.id;

  final row = await Supabase.instance.client
      .from("group_members")
      .select("role")
      .eq("group_id", groupId)
      .eq("user_id", userId)
      .single();

  return (row["role"] as String?) ?? "MEMBER";
}

bool canManageBudget(String role) => role == "OWNER" || role == "ADMIN";
bool canAddContribution(String role) => role == "OWNER" || role == "ADMIN";
