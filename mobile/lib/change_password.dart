part of 'main.dart';

class _ChangePassword extends StatefulWidget {
  const _ChangePassword();
  @override
  State<_ChangePassword> createState() => _ChangePasswordState();
}

class _ChangePasswordState extends State<_ChangePassword> {
  final current = TextEditingController();
  final next = TextEditingController();
  final confirm = TextEditingController();
  final visible = <TextEditingController>{};
  bool busy = false;
  String? error;

  @override
  void dispose() {
    current.dispose();
    next.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final session = api.admin;
    if (session == null || busy) return;
    final password = next.text;
    if (current.text.trim().isEmpty) {
      setState(
        () =>
            error = t('Enter your current password.', 'वर्तमान पासवर्ड डालें।'),
      );
    } else if (password.runes.length < 15 ||
        password.runes.length > 128 ||
        password != password.trim()) {
      setState(
        () => error = t(
          'Use 15–128 characters. Remove spaces at the start or end.',
          '15 से 128 अक्षर रखें। शुरुआत और अंत में खाली जगह न छोड़ें।',
        ),
      );
    } else if (password == current.text.trim()) {
      setState(
        () => error = t('Choose a different password.', 'अलग पासवर्ड चुनें।'),
      );
    } else if (password != confirm.text) {
      setState(
        () => error = t(
          'New passwords do not match.',
          'दोनों नए पासवर्ड एक जैसे नहीं हैं।',
        ),
      );
    } else {
      setState(() {
        busy = true;
        error = null;
      });
      try {
        final result = await api.call('changePassword', {
          'currentPassword': current.text,
          'newPassword': password,
        });
        if (result['changed'] != true) throw StateError('Unconfirmed');
        if (mounted) {
          final messenger = ScaffoldMessenger.of(context);
          Navigator.pop(context);
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                t(
                  'Password changed. Sign in again.',
                  'पासवर्ड बदल गया। दोबारा लॉगिन करें।',
                ),
              ),
            ),
          );
        }
        api.endSession(session);
      } catch (e) {
        if (!mounted) return;
        setState(() {
          busy = false;
          error = e.toString().contains('Check current')
              ? t(
                  'Check your current password or choose another new password.',
                  'वर्तमान पासवर्ड जाँचें या दूसरा नया पासवर्ड चुनें।',
                )
              : e.toString().contains('later')
              ? t(
                  'Too many attempts. Try again in five minutes.',
                  'कई प्रयास हो चुके हैं। पाँच मिनट बाद फिर कोशिश करें।',
                )
              : t(
                  'Could not confirm the change. Check your connection.',
                  'बदलाव की पुष्टि नहीं हुई। इंटरनेट कनेक्शन जाँचें।',
                );
        });
      }
    }
  }

  Widget field(TextEditingController controller, String label) {
    final show = visible.contains(controller);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: TextField(
        controller: controller,
        obscureText: !show,
        autocorrect: false,
        enableSuggestions: false,
        enabled: !busy,
        autofillHints: [
          controller == current
              ? AutofillHints.password
              : AutofillHints.newPassword,
        ],
        textInputAction: controller == confirm
            ? TextInputAction.done
            : TextInputAction.next,
        onSubmitted: controller == confirm ? (_) => save() : null,
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: IconButton(
            tooltip: show
                ? t('Hide password', 'पासवर्ड छिपाएँ')
                : t('Show password', 'पासवर्ड दिखाएँ'),
            icon: Icon(
              show ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            ),
            onPressed: () => setState(() {
              if (show) {
                visible.remove(controller);
              } else {
                visible.add(controller);
              }
            }),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      scrollable: true,
      title: Text(t('Change password', 'पासवर्ड बदलें')),
      content: AutofillGroup(
        onDisposeAction: AutofillContextAction.cancel,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t(
                'Use 15–128 characters. You will be signed out on all devices.',
                '15 से 128 अक्षर रखें। सभी डिवाइस पर आपका खाता लॉग आउट हो जाएगा।',
              ),
            ),
            field(current, t('Current password', 'वर्तमान पासवर्ड')),
            field(next, t('New password', 'नया पासवर्ड')),
            field(
              confirm,
              t('Confirm new password', 'नया पासवर्ड फिर से डालें'),
            ),
            if (error != null)
              Semantics(
                liveRegion: true,
                child: Text(error!, style: const TextStyle(color: rust)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(t('Cancel', 'रद्द करें')),
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(
            busy
                ? t('Saving…', 'सहेज रहे हैं…')
                : t('Save password', 'पासवर्ड सहेजें'),
          ),
        ),
      ],
    ),
  );
}
