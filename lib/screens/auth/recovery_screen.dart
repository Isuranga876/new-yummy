import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/password_recovery.dart';
import '../../widgets/app_button.dart';

class RecoveryScreen extends StatefulWidget {
  const RecoveryScreen(this.recovery, {super.key});
  final PasswordRecovery recovery;
  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  final form = GlobalKey<FormState>();
  final input = TextEditingController();
  bool busy = false;
  String? message;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> submit(bool reset) async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      if (reset) {
        await widget.recovery.update(input.text);
      } else {
        await widget.recovery.request(input.text.trim());
        message =
            'If the account exists, open the newest link on this phone. Check your spam folder too.';
      }
    } on AuthException catch (e) {
      message = switch (e.code) {
        'same_password' => 'Choose a different password.',
        'weak_password' =>
          'Choose a stronger password with letters, numbers and symbols.',
        'over_email_send_rate_limit' ||
        'over_request_rate_limit' => 'Please wait before trying again.',
        _ =>
          reset
              ? 'Unable to reset. Request a fresh link and try again.'
              : 'Unable to send email. Please try again later.',
      };
    } catch (_) {
      message = 'Check your connection and try again.';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final recovery = widget.recovery;
    final step = recovery.value;
    final reset = step == RecoveryStep.reset;
    final verifying = step == RecoveryStep.verifying;
    final done = step == RecoveryStep.complete;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !busy && !verifying) recovery.close();
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Icon(
                          Icons.lock_reset,
                          size: 48,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        Text(
                          done
                              ? 'Password updated'
                              : verifying
                              ? 'Checking link…'
                              : reset
                              ? 'Reset Password'
                              : 'Forgot Password',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 20),
                        if (verifying)
                          const Center(child: CircularProgressIndicator())
                        else if (done)
                          const Text(
                            'Your password has been changed. Sign in with your new password.',
                          )
                        else ...[
                          if (step == RecoveryStep.expired)
                            const Text(
                              'This link is invalid, expired or already used. Request a new link on this phone.',
                            ),
                          TextFormField(
                            controller: input,
                            enabled: !busy,
                            obscureText: reset,
                            autocorrect: false,
                            enableSuggestions: false,
                            keyboardType: reset
                                ? TextInputType.visiblePassword
                                : TextInputType.emailAddress,
                            decoration: InputDecoration(
                              labelText: reset ? 'New password' : 'Email',
                            ),
                            validator: (v) => reset
                                ? ((v ?? '').trim().length < 8
                                      ? 'Use at least 8 characters.'
                                      : null)
                                : RegExp(
                                    r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                                  ).hasMatch((v ?? '').trim())
                                ? null
                                : 'Enter a valid email.',
                          ),
                          if (reset)
                            TextFormField(
                              enabled: !busy,
                              obscureText: true,
                              autocorrect: false,
                              enableSuggestions: false,
                              decoration: const InputDecoration(
                                labelText: 'Confirm password',
                              ),
                              validator: (v) => v != input.text
                                  ? 'Passwords do not match.'
                                  : null,
                            ),
                          if (message != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: Text(message!),
                            ),
                          const SizedBox(height: 20),
                          AppButton(
                            text: reset ? 'Save password' : 'Send reset link',
                            isLoading: busy,
                            onPressed: busy ? null : () => submit(reset),
                          ),
                        ],
                        if (!verifying)
                          TextButton(
                            onPressed: busy ? null : recovery.close,
                            child: const Text('Back'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
