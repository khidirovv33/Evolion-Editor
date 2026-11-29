import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Text input: raised fill, strong outline on focus, error message below.
class EvoTextField extends StatelessWidget {
  const EvoTextField({
    super.key,
    this.controller,
    this.hint,
    this.label,
    this.error,
    this.onChanged,
    this.autofocus = false,
    this.maxLines = 1,
  });

  final TextEditingController? controller;
  final String? hint, label, error;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(EvoRadius.s),
      borderSide: BorderSide(color: c, width: w),
    );
    return TextField(
      controller: controller,
      autofocus: autofocus,
      maxLines: maxLines,
      onChanged: onChanged,
      style: EvoType.body,
      cursorColor: EvoColors.accentActive,
      decoration: InputDecoration(
        filled: true,
        fillColor: EvoColors.surfaceRaised,
        hintText: hint,
        hintStyle: EvoType.body.copyWith(color: EvoColors.textTertiary),
        labelText: label,
        labelStyle: EvoType.label.copyWith(color: EvoColors.textSecondary),
        floatingLabelStyle: EvoType.label.copyWith(
          color: EvoColors.accentActive,
        ),
        errorText: error,
        errorStyle: EvoType.caption.copyWith(color: EvoColors.danger),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: EvoSpace.m + 2,
          vertical: EvoSpace.m,
        ),
        enabledBorder: border(EvoColors.borderStrong),
        focusedBorder: border(EvoColors.accentActive, 2),
        errorBorder: border(EvoColors.danger),
        focusedErrorBorder: border(EvoColors.danger, 2),
        disabledBorder: border(EvoColors.borderSubtle),
      ),
    );
  }
}

/// Settings / AI Enhance style toggle row.
class EvoSwitchRow extends StatelessWidget {
  const EvoSwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.description,
  });
  final String label;
  final String? description;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        borderRadius: BorderRadius.circular(EvoRadius.s),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: EvoSpace.xs),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: EvoType.body),
                    if (description != null)
                      Text(description!, style: EvoType.caption),
                  ],
                ),
              ),
              Switch(
                value: value,
                onChanged: onChanged,
                activeThumbColor: EvoColors.onAccent,
                activeTrackColor: EvoColors.accentActive,
                inactiveThumbColor: EvoColors.textSecondary,
                inactiveTrackColor: EvoColors.surfaceRaised,
                trackOutlineColor: WidgetStateProperty.resolveWith(
                  (s) => s.contains(WidgetState.selected)
                      ? Colors.transparent
                      : EvoColors.borderStrong,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
