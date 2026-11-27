import 'package:flutter/material.dart';

import 'app_theme.dart';

const registrationSuccess = Color(0xFF087F5B);
const registrationSuccessTint = Color(0xFFECFDF5);

class RegistrationShell extends StatelessWidget {
  const RegistrationShell({
    required this.child,
    required this.action,
    this.onBack,
    this.hint,
    this.header,
    super.key,
  });
  final Widget child;
  final Widget action;
  final VoidCallback? onBack;
  final String? hint;
  final Widget? header;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 478),
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 8, 24, hint == null ? 6 : 0),
            child: Column(
              children: [
                header ??
                    SizedBox(
                      height: 52,
                      child: Row(
                        children: [
                          if (onBack != null) ...[
                            IconButton.outlined(
                              onPressed: onBack,
                              tooltip: 'Volver',
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.white,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                side: BorderSide(
                                  color: Theme.of(context).colorScheme.outline,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                minimumSize: const Size(44, 44),
                              ),
                              icon: const DesignIcon(
                                'registration_back',
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                          ],
                          const Text(
                            'UTP',
                            style: TextStyle(
                              fontSize: 24,
                              height: 1.33,
                              fontWeight: FontWeight.w800,
                              color: brand,
                            ),
                          ),
                          const SizedBox(width: 7),
                          const Flexible(
                            child: Text(
                              'Enfoque',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                const SizedBox(height: 16),
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: SizedBox(width: double.infinity, child: child),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(width: double.infinity, child: action),
                if (hint != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    hint!,
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: secondary),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class RegistrationProgress extends StatelessWidget {
  const RegistrationProgress(
    this.step, {
    super.key,
    this.completed = false,
    this.labels = const ['Tus datos', 'Seguridad', 'Verificación'],
  });
  final int step;
  final bool completed;
  final List<String> labels;

  @override
  Widget build(BuildContext context) => Semantics(
    label: completed
        ? 'Registro completado'
        : 'Paso $step de 3: ${labels[step - 1]}',
    child: ExcludeSemantics(
      child: Column(
        children: [
          if (completed)
            const Center(
              child: Text(
                'REGISTRO COMPLETADO',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: registrationSuccess,
                ),
              ),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    'PASO $step DE 3',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: brand,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    labels[step - 1],
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 12, color: secondary),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 10),
          Row(
            children: List.generate(
              3,
              (index) => Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(right: index == 2 ? 0 : 6),
                  decoration: BoxDecoration(
                    color: completed
                        ? registrationSuccess
                        : index < step
                        ? brand
                        : border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class RegistrationIntro extends StatelessWidget {
  const RegistrationIntro(
    this.title,
    this.description, {
    super.key,
    this.center = false,
    this.titleStyle,
  });
  final String title;
  final String description;
  final bool center;
  final TextStyle? titleStyle;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: center
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start,
    children: [
      Text(
        title,
        textAlign: center ? TextAlign.center : null,
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(height: 1.33).merge(titleStyle),
      ),
      const SizedBox(height: 6),
      Text(
        description,
        textAlign: center ? TextAlign.center : null,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: secondary),
      ),
    ],
  );
}

class RegistrationBadge extends StatelessWidget {
  const RegistrationBadge(
    this.asset, {
    super.key,
    this.success = false,
    this.iconSize,
    this.dimension,
  });
  final String asset;
  final bool success;
  final double? iconSize;
  final double? dimension;
  @override
  Widget build(BuildContext context) => Container(
    width: dimension ?? (success ? 104 : 64),
    height: dimension ?? (success ? 104 : 64),
    decoration: BoxDecoration(
      color: success ? registrationSuccessTint : tint,
      borderRadius: BorderRadius.circular(success ? 24 : 16),
    ),
    child: Center(
      child: DesignIcon(asset, size: iconSize ?? (success ? 56 : 32)),
    ),
  );
}

class RegistrationField extends StatelessWidget {
  const RegistrationField({
    required this.label,
    required this.hint,
    required this.controller,
    super.key,
    this.validator,
    this.keyboardType,
    this.obscureText = false,
    this.suffixIcon,
    this.readOnly = false,
    this.autofillHints,
    this.onChanged,
    this.prefixIcon,
  });
  final String label;
  final String hint;
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final bool obscureText;
  final bool readOnly;
  final Widget? suffixIcon;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged;
  final Widget? prefixIcon;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 14,
          height: 1.43,
          fontWeight: FontWeight.w600,
          color: secondary,
        ),
      ),
      const SizedBox(height: 6),
      TextFormField(
        key: ValueKey(label),
        controller: controller,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        validator: validator,
        keyboardType: keyboardType,
        obscureText: obscureText,
        readOnly: readOnly,
        onChanged: onChanged,
        autofillHints: autofillHints,
        autocorrect: !obscureText && keyboardType != TextInputType.emailAddress,
        enableSuggestions: !obscureText,
        textCapitalization: keyboardType == TextInputType.name
            ? TextCapitalization.words
            : TextCapitalization.none,
        style: const TextStyle(fontSize: 14, height: 1.5),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF64748B)),
          suffixIcon: suffixIcon,
          prefixIcon: prefixIcon,
          errorMaxLines: 3,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 13,
          ),
        ),
      ),
    ],
  );
}

class RegistrationNote extends StatelessWidget {
  const RegistrationNote(
    this.text, {
    super.key,
    this.asset = 'registration_info',
  });
  final String text;
  final String asset;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesignIcon(asset, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: secondary),
          ),
        ),
      ],
    ),
  );
}

class RegistrationMessage extends StatelessWidget {
  const RegistrationMessage(this.text, {super.key});
  final String? text;
  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Semantics(
            liveRegion: true,
            child: Text(
              text!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        );
}
