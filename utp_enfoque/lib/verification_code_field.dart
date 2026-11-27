import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';

/// One native input keeps paste, autofill and screen readers working as a unit.
/// The six visual cells follow its value and cursor position.
class VerificationCodeField extends StatefulWidget {
  const VerificationCodeField({
    required this.controller,
    required this.onSubmitted,
    this.minimumHeight = 56,
    super.key,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSubmitted;
  final double minimumHeight;

  @override
  State<VerificationCodeField> createState() => _VerificationCodeFieldState();
}

class _VerificationCodeFieldState extends State<VerificationCodeField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([widget.controller, _focus]),
    builder: (context, _) {
      final code = widget.controller.text;
      final cursor = widget.controller.selection.extentOffset.clamp(0, 5);
      final height =
          widget.minimumHeight +
          MediaQuery.textScalerOf(context).scale(24) -
          24;
      return SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              label: 'Código de verificación de seis dígitos',
              child: TextField(
                key: const ValueKey('verificationCode'),
                controller: widget.controller,
                focusNode: _focus,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.oneTimeCode],
                autocorrect: false,
                enableSuggestions: false,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                onSubmitted: widget.onSubmitted,
                showCursor: false,
                style: const TextStyle(color: Colors.transparent),
                decoration: const InputDecoration(
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
            IgnorePointer(
              child: ExcludeSemantics(
                child: Row(
                  children: List.generate(6, (index) {
                    final active = _focus.hasFocus && index == cursor;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: index == 5 ? 0 : 8),
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: active
                                  ? brand
                                  : Theme.of(context).colorScheme.outline,
                              width: active ? 2 : 1,
                            ),
                          ),
                          child: Text(
                            index < code.length ? code[index] : '–',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w600,
                              color: index < code.length ? ink : secondary,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
