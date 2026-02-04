import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final phoneCtrl = TextEditingController();
  final otpCtrl = TextEditingController();

  bool sendingOtp = false;
  bool verifyingOtp = false;
  bool otpSent = false;

  String? error;

  @override
  void dispose() {
    phoneCtrl.dispose();
    otpCtrl.dispose();
    super.dispose();
  }

  String normalizePhone(String input) {
    // ✅ For India:
    // Accepts: 9876543210 OR +919876543210
    final trimmed = input.trim();

    if (trimmed.startsWith("+")) return trimmed;

    // if user typed 10-digit Indian number, auto prefix +91
    if (RegExp(r"^\d{10}$").hasMatch(trimmed)) {
      return "+91$trimmed";
    }

    return trimmed; // fallback
  }

  Future<void> sendOtp() async {
    setState(() {
      sendingOtp = true;
      error = null;
    });

    final phone = normalizePhone(phoneCtrl.text);

    if (phone.isEmpty || !phone.startsWith("+")) {
      setState(() {
        sendingOtp = false;
        error = "Enter a valid phone number (ex: +919876543210)";
      });
      return;
    }

    try {
      await Supabase.instance.client.auth.signInWithOtp(
        phone: phone,
      );

      setState(() {
        otpSent = true;
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("OTP sent ✅ Check SMS")),
      );
    } catch (e) {
      setState(() {
        error = "Failed to send OTP: $e";
      });
    } finally {
      setState(() {
        sendingOtp = false;
      });
    }
  }

  Future<void> verifyOtp() async {
    setState(() {
      verifyingOtp = true;
      error = null;
    });

    final phone = normalizePhone(phoneCtrl.text);
    final otp = otpCtrl.text.trim();

    if (otp.isEmpty || otp.length < 4) {
      setState(() {
        verifyingOtp = false;
        error = "Enter OTP";
      });
      return;
    }

    try {
      await Supabase.instance.client.auth.verifyOTP(
        phone: phone,
        token: otp,
        type: OtpType.sms,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Login successful ✅")),
      );

      // ✅ AuthGate will redirect automatically
    } catch (e) {
      setState(() {
        error = "OTP verification failed: $e";
      });
    } finally {
      setState(() {
        verifyingOtp = false;
      });
    }
  }

  Future<void> resendOtp() async {
    otpCtrl.clear();
    await sendOtp();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      "Kaatha",
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      "Login with Phone OTP",
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),

                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: "Phone Number",
                        hintText: "+919876543210 or 9876543210",
                        border: OutlineInputBorder(),
                      ),
                      enabled: !otpSent, // lock phone once otp sent
                    ),
                    const SizedBox(height: 12),

                    SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: sendingOtp ? null : sendOtp,
                        child: sendingOtp
                            ? const CircularProgressIndicator()
                            : const Text("Send OTP"),
                      ),
                    ),

                    if (otpSent) ...[
                      const SizedBox(height: 12),

                      TextField(
                        controller: otpCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: "OTP",
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),

                      SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: verifyingOtp ? null : verifyOtp,
                          child: verifyingOtp
                              ? const CircularProgressIndicator()
                              : const Text("Verify OTP"),
                        ),
                      ),

                      const SizedBox(height: 10),

                      TextButton(
                        onPressed: sendingOtp ? null : resendOtp,
                        child: const Text("Resend OTP"),
                      ),

                      TextButton(
                        onPressed: () {
                          setState(() {
                            otpSent = false;
                            otpCtrl.clear();
                            error = null;
                          });
                        },
                        child: const Text("Change Number"),
                      ),
                    ],

                    if (error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        error!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
