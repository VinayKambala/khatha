import 'package:flutter/material.dart';

String friendlyError(Object e) {
  final msg = e.toString();

  if (msg.contains("row-level security")) {
    return "You don’t have permission to do this.";
  }

  if (msg.contains("duplicate key") || msg.contains("23505")) {
    return "Already exists.";
  }

  if (msg.contains("permission denied")) {
    return "Permission denied.";
  }

  return "Something went wrong. Please try again.";
}

Future<void> showNoPermissionDialog(BuildContext context) async {
  await showDialog(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text("Not allowed"),
      content: const Text("Only Owner/Admin can perform this action."),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text("OK"),
        ),
      ],
    ),
  );
}

bool isOwnerOrAdmin(String? role) => role == "OWNER" || role == "ADMIN";
