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
    final typography = Theme.of(context).textTheme;
    final credentials = Padding(
      padding: const EdgeInsets.all(28),
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Sign in', style: typography.headlineMedium),
              const SizedBox(height: 6),
              Text(
                'Report or manage a lost item.',
                style: typography.bodyLarge,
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
              const SizedBox(height: 20),
              Text('DIMA course prototype', style: typography.bodySmall),
            ],
          ),
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('DIMA Lost Property'),
        bottom: const RailBand(),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final showPhoto = constraints.maxWidth >= 800;
                return Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: showPhoto ? 900 : 460,
                    ),
                    child: Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: showPhoto
                          ? Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 446,
                                    child: Image.asset(
                                      'assets/demo-backpack.jpg',
                                      fit: BoxFit.cover,
                                      alignment: const Alignment(0, .35),
                                      excludeFromSemantics: true,
                                    ),
                                  ),
                                ),
                                Expanded(child: credentials),
                              ],
                            )
                          : credentials,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
