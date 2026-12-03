import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/case_state.dart';
import '../widgets/common.dart';

class SignIn extends ConsumerStatefulWidget {
  const SignIn({super.key});

  @override
  ConsumerState<SignIn> createState() => _SignInState();
}

class _SignInState extends ConsumerState<SignIn> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _signIn() {
    if (_form.currentState!.validate()) {
      FocusScope.of(context).unfocus();
      ref
          .read(sessionProvider.notifier)
          .signIn(_email.text.trim(), _password.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Lost property')),
      body: SafeArea(
        child: FormPane(
          child: Form(
            key: _form,
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Sign in',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    key: const Key('email'),
                    controller: _email,
                    decoration: formField('Email'),
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.username],
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    enabled: !session.isLoading,
                    validator: requiredField,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const Key('password'),
                    controller: _password,
                    decoration: formField('Password'),
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    enabled: !session.isLoading,
                    validator: requiredField,
                    onFieldSubmitted: (_) => _signIn(),
                  ),
                  if (session.hasError) ErrorPanel(session.error!),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: session.isLoading ? null : _signIn,
                    child: const Text('Sign in'),
                  ),
                  if (session.isLoading) const LinearProgressIndicator(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
