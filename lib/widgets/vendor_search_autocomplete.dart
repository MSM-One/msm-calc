import 'package:flutter/material.dart';

/// Clean and normalize vendor names: strip leading/trailing quotes/whitespace
/// and collapse multiple spaces.
String cleanVendorName(String raw) {
  return raw
      .replaceAll(RegExp(r"^['\x22\s]+|['\x22\s]+$"), '') // strip quotes/spaces
      .replaceAll(RegExp(r'\s+'), ' ') // normalize multi-spaces like 'N  R' to single
      .trim();
}

/// Reusable Real-time Vendor Search & Autocomplete Dropdown component.
/// Displays existing vendor matches with case-insensitive fuzzy substring search,
/// or an option to create a new vendor when no exact match exists.
class VendorSearchAutocomplete extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final List<dynamic> existingVendors;
  final ValueChanged<String>? onVendorSelected;
  final String labelText;
  final String? Function(String?)? validator;

  const VendorSearchAutocomplete({
    super.key,
    required this.controller,
    this.focusNode,
    required this.existingVendors,
    this.onVendorSelected,
    this.labelText = "Vendor Name",
    this.validator,
  });

  @override
  State<VendorSearchAutocomplete> createState() =>
      _VendorSearchAutocompleteState();
}

class _VendorSearchAutocompleteState extends State<VendorSearchAutocomplete> {
  FocusNode? _internalFocusNode;
  FocusNode get _effectiveFocusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  @override
  void dispose() {
    _internalFocusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const Color primaryRed = Color(0xFFD71920);

    // Extract non-empty vendor names, sanitize, & sort alphabetically
    final Set<String> seen = {};
    final List<String> vendorsList = [];
    for (final v in widget.existingVendors) {
      String name = '';
      if (v is Map) {
        name = (v['name'] ??
                v['vendor_name'] ??
                v['party_name'] ??
                v['party'] ??
                '')
            .toString();
      } else if (v != null) {
        name = v.toString();
      }
      final cleaned = cleanVendorName(name);
      if (cleaned.isNotEmpty && seen.add(cleaned.toUpperCase())) {
        vendorsList.add(cleaned.toUpperCase());
      }
    }
    vendorsList.sort();

    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _effectiveFocusNode,
      optionsBuilder: (TextEditingValue textEditingValue) {
        final query = textEditingValue.text;
        final q = cleanVendorName(query).toLowerCase();
        if (q.isEmpty) {
          return vendorsList;
        }

        // Case-Insensitive Substring Match against all vendor records
        final matches = vendorsList.where((v) {
          return cleanVendorName(v).toLowerCase().contains(q);
        }).toList();

        final hasExactMatch = vendorsList.any(
          (v) => cleanVendorName(v).toLowerCase() == q,
        );

        if (!hasExactMatch && query.trim().isNotEmpty) {
          matches.add("+ Add new vendor '${query.trim()}'");
        }

        return matches;
      },
      onSelected: (String selection) {
        String chosen = selection;
        if (chosen.startsWith("+ Add new vendor '") &&
            chosen.endsWith("'")) {
          chosen = chosen.substring(
              "+ Add new vendor '".length, chosen.length - 1);
        }
        final norm = cleanVendorName(chosen).toUpperCase();
        widget.controller.text = norm;
        widget.controller.selection =
            TextSelection.collapsed(offset: norm.length);
        widget.onVendorSelected?.call(norm);
      },
      fieldViewBuilder:
          (context, textEditingController, focusNode, onFieldSubmitted) {
        return TextFormField(
          controller: textEditingController,
          focusNode: focusNode,
          validator: widget.validator,
          decoration: InputDecoration(
            labelText: widget.labelText,
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.business_rounded, size: 20),
            suffixIcon: ValueListenableBuilder<TextEditingValue>(
              valueListenable: textEditingController,
              builder: (context, val, _) {
                return val.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          textEditingController.clear();
                          widget.onVendorSelected?.call('');
                        },
                      )
                    : const SizedBox.shrink();
              },
            ),
          ),
          onChanged: (val) {
            // Keep cursor at end if it ever gets misplaced, without resetting or calling setState
            if (textEditingController.selection.baseOffset < 0) {
              textEditingController.selection =
                  TextSelection.collapsed(offset: val.length);
            }
          },
          onFieldSubmitted: (val) {
            onFieldSubmitted();
            final cleaned = cleanVendorName(val).toUpperCase();
            widget.onVendorSelected?.call(cleaned);
          },
        );
      },
      optionsViewBuilder: (context, onSelected, options) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(10),
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            shadowColor: Colors.black.withValues(alpha: 0.2),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240, maxWidth: 360),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 4),
                shrinkWrap: true,
                itemCount: options.length,
                separatorBuilder: (_, __) => Divider(
                  height: 1,
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0),
                ),
                itemBuilder: (BuildContext context, int index) {
                  final option = options.elementAt(index);
                  final isNewOption = option.startsWith("+ Add new vendor '");

                  return ListTile(
                    dense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                    title: Text(
                      option,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            isNewOption ? FontWeight.bold : FontWeight.w500,
                        color: isNewOption
                            ? primaryRed
                            : (isDark ? Colors.white : const Color(0xFF0F172A)),
                      ),
                    ),
                    leading: Icon(
                      isNewOption
                          ? Icons.add_circle_outline_rounded
                          : Icons.business_rounded,
                      size: 18,
                      color: isNewOption
                          ? primaryRed
                          : (isDark
                              ? const Color(0xFF94A3B8)
                              : Colors.grey.shade600),
                    ),
                    onTap: () => onSelected(option),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
