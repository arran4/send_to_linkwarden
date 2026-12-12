import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';
import 'dart:io';
import 'package:send_to_linkwarden/model/user_instance.dart';
import 'package:send_to_linkwarden/api/linkwarden.dart';
import 'package:send_to_linkwarden/state/user_instance_replayer.dart';

class AddEditUserInstanceViewArguments {
  final UserInstance? userInstance;

  const AddEditUserInstanceViewArguments({this.userInstance});
}

class AddEditUserInstanceView extends StatefulWidget {
  final AddEditUserInstanceViewArguments? arguments;

  const AddEditUserInstanceView({this.arguments, super.key});

  static const instanceUrlFieldKey = ValueKey('instance-url-field');
  static const apiTokenFieldKey = ValueKey('api-token-field');
  static const usernameFieldKey = ValueKey('username-field');
  static const passwordFieldKey = ValueKey('password-field');

  @override
  State<AddEditUserInstanceView> createState() =>
      _AddEditUserInstanceViewState();
}

class _AddEditUserInstanceViewState extends State<AddEditUserInstanceView> {
  GlobalKey<FormState> formState = GlobalKey<FormState>();
  late UserInstance userInstance;

  String _method = 'apiKey';
  final TextEditingController urlTextController = TextEditingController();
  final TextEditingController usernameTextController = TextEditingController();
  final TextEditingController passwordTextController = TextEditingController();
  final TextEditingController apiTokenTextController = TextEditingController();

  @override
  void dispose() {
    urlTextController.dispose();
    usernameTextController.dispose();
    passwordTextController.dispose();
    apiTokenTextController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    userInstance = widget.arguments?.userInstance ?? UserInstance();

    _loadValues();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text("Instance configuration - Send To Linkwarden"),
      ),
      body: Container(
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface),
        child: Center(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: StreamBuilder(
                      stream: userInstanceValueReplayer.subscribe(),
                      builder:
                          (
                            context,
                            AsyncSnapshot<List<UserInstance>> snapshot,
                          ) {
                            if (snapshot.hasError) {
                              return Center(
                                child: Text("Error: ${snapshot.error}"),
                              );
                            }
                            var instances = snapshot.data ?? [];
                            return Form(
                              key: formState,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  const Padding(
                                    padding: EdgeInsets.only(bottom: 16.0),
                                    child: Text(
                                      "A Linkwarden instance URL is the web address where your bookmarks are hosted. This is usually https://cloud.linkwarden.app or your own self-hosted server address. You can authenticate either by providing an API token or your username and password.",
                                      style: TextStyle(fontSize: 14),
                                    ),
                                  ),
                                  _instanceSelector(context, instances),
                                  _instanceUrlInput(context),
                                  _methodSelection(context),
                                  if (_method == 'apiKey')
                                    _apiTokenInput(context),
                                  if (_method == 'username')
                                    _usernameEmailInput(context),
                                  if (_method == 'username')
                                    _passwordInput(context),
                                  _actionButtons(context),
                                ],
                              ),
                            );
                          },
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

  String _normalizeUrl(String value) {
    String normalized = value.trim();
    if (!normalized.startsWith('http://') &&
        !normalized.startsWith('https://')) {
      normalized = 'https://$normalized';
    }
    while (normalized.endsWith('/') &&
        normalized != 'http://' &&
        normalized != 'https://') {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }

  Widget _instanceUrlInput(BuildContext context) {
    return TextFormField(
      textInputAction: TextInputAction.next,
      key: AddEditUserInstanceView.instanceUrlFieldKey,
      controller: urlTextController,
      autofillHints: const [AutofillHints.url],
      onChanged: (value) {
        setState(() {});
      },
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return "Please enter a value";
        }
        String normalized = _normalizeUrl(value);
        Uri? url = Uri.tryParse(normalized);
        if (url == null || url.host.isEmpty) {
          return "Not a valid URL";
        }
        if (!url.isScheme("https") && !url.isScheme("http")) {
          return "Must be http or https";
        }
        return null;
      },
      decoration: InputDecoration(
        labelText: "URL",
        hintText: "https://cloud.linkwarden.app",
        helperText: "The address of your Linkwarden instance.",
        errorText: _showHttpWarning()
            ? "Warning: Credentials will be sent over insecure HTTP."
            : null,
      ),
    );
  }

  bool _showHttpWarning() {
    String value = urlTextController.text.trim();
    return value.startsWith('http://');
  }

  Widget _usernameEmailInput(BuildContext context) {
    return TextFormField(
      textInputAction: TextInputAction.next,
      key: AddEditUserInstanceView.usernameFieldKey,
      controller: usernameTextController,
      autofillHints: const [AutofillHints.username],
      validator: (value) {
        if (value == null || value == "") {
          return "Please enter a value";
        }
        return null;
      },
      decoration: const InputDecoration(
        labelText: "Username/Email",
        hintText: "Username...",
        helperText: "Username for your Linkwarden Account.",
      ),
    );
  }

  Widget _methodSelection(BuildContext context) {
    return DropdownButtonFormField(
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Authentication Method'),
      initialValue: _method,
      items: const [
        DropdownMenuItem(value: 'apiKey', child: Text('API token')),
        DropdownMenuItem(value: 'username', child: Text('Username/Password')),
      ],
      onChanged: (value) {
        setState(() {
          _method = value ?? 'apiKey';
        });
      },
    );
  }

  bool _obscurePassword = true;
  Widget _passwordInput(BuildContext context) {
    return TextFormField(
      textInputAction: TextInputAction.done,
      onFieldSubmitted: (_) => _submitForm(),
      key: AddEditUserInstanceView.passwordFieldKey,
      controller: passwordTextController,
      autofillHints: const [AutofillHints.password],
      enableSuggestions: false,
      autocorrect: false,
      validator: (value) {
        if (value == null || value == "") {
          return "Please enter a value";
        }
        return null;
      },
      decoration: InputDecoration(
        labelText: "Password",
        helperText: "Password for your Linkwarden account.",
        hintText: "Password",
        suffixIcon: Tooltip(
          message: 'Show/Hide password',
          child: IconButton(
            icon: Icon(
              _obscurePassword ? Icons.visibility : Icons.visibility_off,
            ),
            onPressed: () {
              setState(() {
                _obscurePassword = !_obscurePassword;
              });
            },
          ),
        ),
      ),
      obscureText: _obscurePassword,
    );
  }

  bool _obscureApiToken = true;
  Widget _apiTokenInput(BuildContext context) {
    return TextFormField(
      textInputAction: TextInputAction.done,
      onFieldSubmitted: (_) => _submitForm(),
      key: AddEditUserInstanceView.apiTokenFieldKey,
      controller: apiTokenTextController,
      enableSuggestions: false,
      autocorrect: false,
      validator: (value) {
        if (value == null || value == "") {
          return "Please enter a value";
        }
        return null;
      },
      decoration: InputDecoration(
        labelText: "API token",
        helperText: "API token for your Linkwarden account.",
        hintText: "API token",
        suffixIcon: Tooltip(
          message: 'Show/Hide API token',
          child: IconButton(
            icon: Icon(
              _obscureApiToken ? Icons.visibility : Icons.visibility_off,
            ),
            onPressed: () {
              setState(() {
                _obscureApiToken = !_obscureApiToken;
              });
            },
          ),
        ),
      ),
      obscureText: _obscureApiToken,
    );
  }

  Widget _actionButtons(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        TextButton(
          onPressed: () {
            setState(_loadValues);
          },
          child: const Text("Reset"),
        ),
        TextButton(onPressed: _submitForm, child: const Text("Save")),
      ],
    );
  }

  Future<void> _submitForm() async {
    if (formState.currentState!.validate()) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Verifying connection...')));
      String? token = apiTokenTextController.text;

      String rawUrl = _normalizeUrl(urlTextController.text);

      if (_method == 'username') {
        try {
          token = await createSession(
            rawUrl,
            usernameTextController.text,
            passwordTextController.text,
          );
        } on HttpException catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(e.message)));
          return;
        } catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Connection failed. Please check the server address and try again.',
              ),
            ),
          );
          return;
        }
      } else {
        try {
          await verifyConnection(token, rawUrl);
        } on HttpException catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(e.message)));
          return;
        } catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Connection failed. Please check the server address and try again.',
              ),
            ),
          );
          return;
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      Navigator.pop(
        context,
        userInstance
          ..user = usernameTextController.text
          ..server = rawUrl
          ..password = null
          ..apiToken = token,
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please correct the validation errors before saving.'),
        ),
      );
    }
  }

  Widget _instanceSelector(BuildContext context, List<UserInstance> instances) {
    bool editing = instances.any((e) => e.id == userInstance.id);
    return Row(
      children: [
        Expanded(
          child: DropdownButton<UserInstance?>(
            isExpanded: true,
            value: editing ? userInstance : null,
            hint: const Text('Select Instance'),
            items: [
              for (var inst in instances)
                DropdownMenuItem(
                  value: inst,
                  child: Text(
                    inst.user != null && inst.user!.isNotEmpty
                        ? '${inst.user} @ ${inst.server ?? 'Unknown URL'}'
                        : inst.server ?? 'Unknown URL',
                  ),
                ),
              const DropdownMenuItem(value: null, child: Text('New Instance')),
            ],
            onChanged: (value) {
              setState(() {
                userInstance = value ?? UserInstance();

                _loadValues();
              });
            },
          ),
        ),
        if (editing)
          Tooltip(
            message: 'Delete instance',
            child: IconButton(
              icon: const Icon(Icons.delete),
              onPressed: () async {
                bool? confirm = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Delete Instance'),
                    content: const Text(
                      'Are you sure you want to delete this instance?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );
                if (confirm == true) {
                  await deleteUserInstance(userInstance);
                  setState(() {
                    userInstance = UserInstance();

                    _loadValues();
                  });
                }
              },
            ),
          ),
      ],
    );
  }

  void _loadValues() {
    usernameTextController.text = userInstance.user ?? "";
    urlTextController.text = userInstance.server ?? "";
    passwordTextController.text = userInstance.password ?? "";
    apiTokenTextController.text = userInstance.apiToken ?? "";
    if (userInstance.apiToken != null && userInstance.apiToken!.isNotEmpty) {
      _method = 'apiKey';
    } else {
      _method = 'username';
    }
    // Determine if we are editing an existing instance based on stored list
    unawaited(
      userInstanceValueReplayer.subscribe().first.then((list) {
        if (!mounted) {
          return;
        }
        setState(() {});
      }),
    );
  }
}
