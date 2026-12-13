import 'package:flutter/material.dart';

import '../tokens.dart';

/// A labelled text input. The label sits above the field and is always
/// visible; an [error] replaces the [helper] and is shown with an icon so
/// it does not rely on colour. With [obscure] the field gets a show/hide
/// toggle.
class VtTextField extends StatefulWidget {
  const VtTextField({
    super.key,
    required this.label,
    this.controller,
    this.helper,
    this.error,
    this.obscure = false,
    this.keyboardType,
    this.autofillHints,
    this.onChanged,
    this.textInputAction,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController? controller;
  final String? helper;
  final String? error;
  final bool obscure;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;

  /// Called when the keyboard's action key is pressed.
  final ValueChanged<String>? onSubmitted;

  @override
  State<VtTextField> createState() => _VtTextFieldState();
}

class _VtTextFieldState extends State<VtTextField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final error = widget.error;
    final hasError = error != null && error.isNotEmpty;
    final helper = widget.helper;

    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(VtRadius.m),
      borderSide: BorderSide(color: color, width: width),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Text(widget.label, style: VtText.label.copyWith(color: c.ink)),
        ),
        const SizedBox(height: 6),
        Semantics(
          label: widget.label,
          child: TextField(
            controller: widget.controller,
            obscureText: widget.obscure && _hidden,
            keyboardType: widget.keyboardType,
            autofillHints: widget.autofillHints,
            onChanged: widget.onChanged,
            textInputAction: widget.textInputAction,
            onSubmitted: widget.onSubmitted,
            autocorrect: !widget.obscure,
            enableSuggestions: !widget.obscure,
            style: VtText.body.copyWith(color: c.ink),
            cursorColor: c.brand,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: c.surface,
              constraints: const BoxConstraints(minHeight: 52),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              enabledBorder: hasError
                  ? border(c.error, 2)
                  : border(c.lineStrong, 1),
              focusedBorder: border(hasError ? c.error : c.brand, 2),
              suffixIcon: widget.obscure
                  ? IconButton(
                      onPressed: () => setState(() => _hidden = !_hidden),
                      tooltip: _hidden ? 'Show password' : 'Hide password',
                      color: c.ink,
                      constraints: const BoxConstraints(
                        minWidth: kVtMinTap,
                        minHeight: kVtMinTap,
                      ),
                      icon: Icon(
                        _hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    )
                  : null,
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(Icons.error_outline, size: 18, color: c.error),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    error,
                    style: VtText.caption.copyWith(color: c.error),
                  ),
                ),
              ],
            ),
          ),
        ] else if (helper != null && helper.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(helper, style: VtText.caption.copyWith(color: c.muted)),
        ],
      ],
    );
  }
}
