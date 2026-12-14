import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'vendor_search_autocomplete.dart';


/// Extract the first alphabetic letter so quotes or symbols never appear in avatar.
String getAvatarInitial(String name) {
  final cleaned = cleanVendorName(name);
  final match = RegExp(r'[A-Za-z]').firstMatch(cleaned);
  return match != null ? match.group(0)!.toUpperCase() : 'V';
}

/// Senior Lead Enterprise Searchable Vendor Selector Modal.
/// Provides a focused Dialog on Desktop and bottom sheet on Mobile with live real-time search,
/// pinned sticky search bar, "All Vendors" selection, smooth animations,
/// sanitized vendor names, avatar initials, and keyboard overlap protection.
class SearchableVendorModal extends StatefulWidget {
  final List<String> allVendors;
  final String? selectedVendor;
  final String title;
  final String allOptionLabel;
  final bool isDialog;

  const SearchableVendorModal({
    super.key,
    required this.allVendors,
    this.selectedVendor,
    this.title = "Select Vendor",
    this.allOptionLabel = "All Vendors",
    this.isDialog = false,
  });

  /// Static helper to display the modal bottom sheet on mobile or focused dialog on desktop
  static Future<String?> show(
    BuildContext context, {
    required List<String> allVendors,
    String? selectedVendor,
    String title = "Select Vendor",
    String allOptionLabel = "All Vendors",
  }) {
    final bool isDesktop = MediaQuery.of(context).size.width >= 1024;

    if (isDesktop) {
      return showDialog<String?>(
        context: context,
        barrierDismissible: true,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: 520, maxHeight: 620),
            child: SearchableVendorModal(
              allVendors: allVendors,
              selectedVendor: selectedVendor,
              title: title,
              allOptionLabel: allOptionLabel,
              isDialog: true,
            ),
          ),
        ),
      );
    }

    return showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SearchableVendorModal(
        allVendors: allVendors,
        selectedVendor: selectedVendor,
        title: title,
        allOptionLabel: allOptionLabel,
        isDialog: false,
      ),
    );
  }

  @override
  State<SearchableVendorModal> createState() => _SearchableVendorModalState();
}

class _SearchableVendorModalState extends State<SearchableVendorModal> {
  static const Color primaryRed = Color(0xFFD71920);

  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String _query = '';
  List<String> _uniqueVendors = [];

  @override
  void initState() {
    super.initState();
    final Set<String> seen = {};
    final List<String> uniqueVendors = [];
    for (final v in widget.allVendors) {
      final cleaned = cleanVendorName(v);
      if (cleaned.isNotEmpty && seen.add(cleaned.toUpperCase())) {
        uniqueVendors.add(cleaned.toUpperCase());
      }
    }
    uniqueVendors.sort();
    _uniqueVendors = uniqueVendors;

    _searchCtrl.addListener(() {
      if (mounted && _query != _searchCtrl.text) {
        setState(() {
          _query = _searchCtrl.text;
        });
      }
    });

    _loadSupabaseVendors();
  }

  Future<void> _loadSupabaseVendors() async {
    try {
      final response = await Supabase.instance.client
          .from('vendors')
          .select('id, vendor_name, phone, gstin, city, region, business_type, is_active')
          .eq('is_active', true)
          .order('vendor_name', ascending: true);

      final List<Map<String, dynamic>> vendorsList =
          List<Map<String, dynamic>>.from(response);

      // Strictly prioritize Supabase vendors if valid records exist, without merging fallback
      if (vendorsList.isNotEmpty && mounted) {
        final Set<String> seen = {};
        final List<String> cleanList = [];
        for (final v in vendorsList) {
          final raw = (v['vendor_name'] ?? v['name'] ?? '').toString();
          final cleaned = cleanVendorName(raw);
          if (cleaned.isNotEmpty && seen.add(cleaned.toUpperCase())) {
            cleanList.add(cleaned.toUpperCase());
          }
        }
        cleanList.sort();
        setState(() {
          _uniqueVendors = cleanList;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double screenHeight = MediaQuery.of(context).size.height;
    final double bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final query = cleanVendorName(_query).toLowerCase();

    final filteredVendors = query.isEmpty
        ? _uniqueVendors
        : _uniqueVendors
            .where((v) => cleanVendorName(v).toLowerCase().contains(query))
            .toList();

    final bool isAllSelected =
        widget.selectedVendor == null || widget.selectedVendor!.isEmpty;

    final modalContent = Container(
      constraints: BoxConstraints(
        maxHeight: widget.isDialog ? 620 : screenHeight * 0.85,
        minHeight: widget.isDialog ? 380 : screenHeight * 0.40,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: widget.isDialog
            ? BorderRadius.circular(24)
            : const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 20,
            offset: Offset(0, -4),
          )
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top drag pill (only for bottom sheet on mobile)
          if (!widget.isDialog)
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 4),
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

          // Header Row
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 12, 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: primaryRed.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.storefront_rounded,
                    color: primaryRed,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF111827),
                        ),
                      ),
                      Text(
                        "${filteredVendors.length} registered vendors",
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded,
                      color: Color(0xFF6B7280)),
                  onPressed: () => Navigator.of(context).pop(),
                  splashRadius: 20,
                ),
              ],
            ),
          ),

          // Pinned Search TextField
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: TextField(
                controller: _searchCtrl,
                focusNode: _focusNode,
                onChanged: (val) {
                  setState(() {
                    _query = val;
                  });
                },
                style: const TextStyle(
                    fontSize: 14, color: Color(0xFF111827)),
                decoration: InputDecoration(
                  hintText: "Search vendor name...",
                  hintStyle: TextStyle(
                      fontSize: 13, color: Colors.grey.shade500),
                  prefixIcon: const Icon(Icons.search_rounded,
                      color: primaryRed, size: 20),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded,
                              size: 18, color: Color(0xFF9CA3AF)),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {
                              _query = '';
                            });
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 12),
                ),
              ),
            ),
          ),

          const SizedBox(height: 4),

          // "All Vendors" option pinned at top when search is empty or matches
          if (_query.isEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 2),
              child: Material(
                color: isAllSelected
                    ? const Color(0xFFFEF2F2)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    Navigator.of(context).pop(''); // '' represents All
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: isAllSelected
                                ? primaryRed.withValues(alpha: 0.12)
                                : Colors.grey.shade100,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.groups_outlined,
                            size: 18,
                            color: isAllSelected
                                ? primaryRed
                                : Colors.grey.shade700,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            "${widget.allOptionLabel} (Show All)",
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: isAllSelected
                                  ? FontWeight.bold
                                  : FontWeight.w600,
                              color: isAllSelected
                                  ? primaryRed
                                  : const Color(0xFF1F2937),
                            ),
                          ),
                        ),
                        if (isAllSelected)
                          const Icon(
                            Icons.check_circle_rounded,
                            color: primaryRed,
                            size: 20,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const Divider(height: 8, indent: 16, endIndent: 16),
          ],

          // Live filtered list of vendors
          Expanded(
            child: filteredVendors.isEmpty
                ? _buildEmptyState()
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: filteredVendors.length,
                    separatorBuilder: (_, __) => const Divider(
                        height: 1, color: Color(0xFFF3F4F6)),
                    itemBuilder: (context, index) {
                      final vendor = filteredVendors[index];
                      final isSelected = widget.selectedVendor != null &&
                          cleanVendorName(widget.selectedVendor!)
                                  .toUpperCase() ==
                              cleanVendorName(vendor).toUpperCase();

                      return Material(
                        color: isSelected
                            ? const Color(0xFFFEF2F2)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            Navigator.of(context).pop(vendor);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 11),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 15,
                                  backgroundColor: isSelected
                                      ? primaryRed
                                          .withValues(alpha: 0.15)
                                      : Colors.grey.shade100,
                                  child: Text(
                                    getAvatarInitial(vendor),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: isSelected
                                          ? primaryRed
                                          : Colors.grey.shade700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    vendor,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? primaryRed
                                          : const Color(0xFF111827),
                                    ),
                                  ),
                                ),
                                if (isSelected)
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: primaryRed,
                                    size: 20,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );

    if (widget.isDialog) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: modalContent,
        ),
      );
    }

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: modalContent,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off_rounded,
                size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(
              "No vendors found matching '$_query'",
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Color(0xFF374151),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              "Check for spelling or try a different keyword.",
              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              icon: const Icon(Icons.clear_rounded, size: 16),
              label: const Text("Clear Search"),
              style: TextButton.styleFrom(foregroundColor: primaryRed),
              onPressed: () {
                _searchCtrl.clear();
                setState(() {
                  _query = '';
                });
              },
            ),
          ],
        ),
      ),
    );
  }
}
