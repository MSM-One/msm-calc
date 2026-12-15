import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../models/delivery_order_model.dart';
import '../services/delivery_order_print_service.dart';
import 'motion_toast.dart';

class DeliveryOrderPrintDialog extends StatefulWidget {
  final DeliveryOrderDataModel initialModel;

  const DeliveryOrderPrintDialog({
    super.key,
    required this.initialModel,
  });

  static Future<void> show(
    BuildContext context, {
    required DeliveryOrderDataModel model,
  }) async {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => DeliveryOrderPrintDialog(initialModel: model),
    );
  }

  @override
  State<DeliveryOrderPrintDialog> createState() =>
      _DeliveryOrderPrintDialogState();
}

class _DeliveryOrderPrintDialogState extends State<DeliveryOrderPrintDialog> {
  late TextEditingController _orderDateCtrl;
  late TextEditingController _dealerNameCtrl;
  late TextEditingController _billingNameCtrl;
  late TextEditingController _billingAddressCtrl;
  late TextEditingController _consigneeNameCtrl;
  late TextEditingController _shippingAddressCtrl;
  late TextEditingController _lorryNoCtrl;
  late TextEditingController _freightChargeCtrl;
  late TextEditingController _noteCtrl;
  late TextEditingController _signedByCtrl;
  late TextEditingController _approvedByCtrl;
  late String _documentTitle;
  late String _billType;
  late String _freightType;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    final m = widget.initialModel;
    _documentTitle = m.documentTitle.isNotEmpty
        ? m.documentTitle
        : 'SAUDA BOOK / DELIVERY ORDER';
    _orderDateCtrl = TextEditingController(text: m.orderDate);
    _dealerNameCtrl = TextEditingController(
        text: m.dealerName.isNotEmpty ? m.dealerName : m.billingName);
    _billingNameCtrl = TextEditingController(
        text: m.billingName.isNotEmpty ? m.billingName : m.dealerName);
    _billingAddressCtrl = TextEditingController(text: m.billingAddress);
    _consigneeNameCtrl = TextEditingController(
        text: m.consigneeName.isNotEmpty
            ? m.consigneeName
            : (m.billingName.isNotEmpty ? m.billingName : m.dealerName));
    _shippingAddressCtrl = TextEditingController(
        text: m.shippingAddress.isNotEmpty
            ? m.shippingAddress
            : m.dispatchAddress);
    _lorryNoCtrl = TextEditingController(text: m.lorryNo);
    _freightChargeCtrl = TextEditingController(
        text: m.freightCharge > 0 ? m.freightCharge.toStringAsFixed(0) : '');
    _noteCtrl = TextEditingController(text: m.note);
    _signedByCtrl = TextEditingController(text: m.signedBy);
    _approvedByCtrl = TextEditingController(text: m.approvedBy);
    _billType = m.billType.isNotEmpty ? m.billType : 'BILL';
    _freightType = m.freightType.isNotEmpty ? m.freightType : 'PER_MT';
  }

  @override
  void dispose() {
    _orderDateCtrl.dispose();
    _dealerNameCtrl.dispose();
    _billingNameCtrl.dispose();
    _billingAddressCtrl.dispose();
    _consigneeNameCtrl.dispose();
    _shippingAddressCtrl.dispose();
    _lorryNoCtrl.dispose();
    _freightChargeCtrl.dispose();
    _noteCtrl.dispose();
    _signedByCtrl.dispose();
    _approvedByCtrl.dispose();
    super.dispose();
  }

  DeliveryOrderDataModel _buildCurrentModel() {
    final double fCharge =
        double.tryParse(_freightChargeCtrl.text.trim()) ?? 0.0;
    return widget.initialModel.copyWith(
      documentTitle: _documentTitle,
      orderDate: _orderDateCtrl.text.trim(),
      dealerName: _dealerNameCtrl.text.trim(),
      billingName: _billingNameCtrl.text.trim().isNotEmpty
          ? _billingNameCtrl.text.trim()
          : _dealerNameCtrl.text.trim(),
      billingAddress: _billingAddressCtrl.text.trim(),
      consigneeName: _consigneeNameCtrl.text.trim().isNotEmpty
          ? _consigneeNameCtrl.text.trim()
          : _dealerNameCtrl.text.trim(),
      shippingAddress: _shippingAddressCtrl.text.trim(),
      dispatchAddress: _shippingAddressCtrl.text.trim(),
      billType: _billType,
      freightCharge: fCharge,
      freightType: _freightType,
      freight: fCharge > 0
          ? (_freightType == 'PER_MT'
              ? "₹${fCharge.toStringAsFixed(0)}/MT"
              : "₹${fCharge.toStringAsFixed(0)} Fixed")
          : "To Pay",
      lorryNo: _lorryNoCtrl.text.trim(),
      note: _noteCtrl.text.trim(),
      signedBy: _signedByCtrl.text.trim(),
      approvedBy: _approvedByCtrl.text.trim(),
    );
  }

  Future<void> _handlePrint() async {
    setState(() => _isProcessing = true);
    try {
      final model = _buildCurrentModel();
      await DeliveryOrderPrintService.printOrder(context, model);
    } catch (e) {
      if (mounted) {
        MotionToast.show(context, "Error printing document: $e", isError: true);
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _handleShare() async {
    setState(() => _isProcessing = true);
    try {
      final model = _buildCurrentModel();
      await DeliveryOrderPrintService.shareOrderPdf(context, model);
    } catch (e) {
      if (mounted) {
        MotionToast.show(context, "Error sharing PDF: $e", isError: true);
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.initialModel;
    final isMobile = MediaQuery.of(context).size.width < 700;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        width: 750,
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Bar
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: msmRed.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child:
                      const Icon(Icons.print_rounded, color: msmRed, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Delivery Order Print Preview",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: textDark,
                        ),
                      ),
                      Text(
                        "${model.items.length} Item(s) • Total: ${model.totalEffectiveQty.toStringAsFixed(3)} MT",
                        style: const TextStyle(fontSize: 12, color: textGrey),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: textGrey),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const Divider(height: 24),

            // Scrollable Form Fields
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Section 1: Order & Vehicle Details
                    _buildSectionHeader("Order & Vehicle Info"),
                    const SizedBox(height: 12),
                    if (isMobile) ...[
                      _buildTextField(_dealerNameCtrl, "Dealer / Firm Name"),
                      const SizedBox(height: 10),
                      _buildTextField(_orderDateCtrl, "Date (YYYY-MM-DD)"),
                      const SizedBox(height: 10),
                      _buildTextField(_lorryNoCtrl, "Vehicle / Lorry No."),
                    ] else ...[
                      Row(
                        children: [
                          Expanded(
                              flex: 2,
                              child: _buildTextField(
                                  _dealerNameCtrl, "Dealer / Firm Name")),
                          const SizedBox(width: 12),
                          Expanded(
                              child: _buildTextField(_orderDateCtrl, "Date")),
                          const SizedBox(width: 12),
                          Expanded(
                              child: _buildTextField(
                                  _lorryNoCtrl, "Vehicle / Lorry No.")),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),

                    // Section 2: Party Details (Billing & Consignee)
                    _buildSectionHeader("Party & Address Details"),
                    const SizedBox(height: 12),
                    if (isMobile) ...[
                      _buildTextField(_billingNameCtrl, "Billing Name"),
                      const SizedBox(height: 10),
                      _buildTextField(
                          _billingAddressCtrl, "Billing Address (Optional)",
                          maxLines: 2),
                      const SizedBox(height: 10),
                      _buildTextField(_consigneeNameCtrl, "Consignee Name"),
                      const SizedBox(height: 10),
                      _buildTextField(_shippingAddressCtrl,
                          "Shipping / Delivery Address (Optional)",
                          maxLines: 2),
                    ] else ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                _buildTextField(
                                    _billingNameCtrl, "Billing Name"),
                                const SizedBox(height: 10),
                                _buildTextField(_billingAddressCtrl,
                                    "Billing Address (Optional)",
                                    maxLines: 2),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              children: [
                                _buildTextField(
                                    _consigneeNameCtrl, "Consignee Name"),
                                const SizedBox(height: 10),
                                _buildTextField(_shippingAddressCtrl,
                                    "Shipping / Delivery Address (Optional)",
                                    maxLines: 2),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),

                    // Document Title Selector
                    DropdownButtonFormField<String>(
                      initialValue: _documentTitle,
                      decoration: InputDecoration(
                        labelText: "Document Title",
                        labelStyle:
                            const TextStyle(color: textGrey, fontSize: 13),
                        filled: true,
                        fillColor: Colors.grey[50],
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: msmRed, width: 1.5),
                        ),
                      ),
                      dropdownColor: Colors.white,
                      items: const [
                        DropdownMenuItem(
                          value: 'SAUDA BOOK / DELIVERY ORDER',
                          child: Text(
                            'SAUDA BOOK / DELIVERY ORDER (Default)',
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'DELIVERY ORDER',
                          child: Text(
                            'DELIVERY ORDER',
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'SAUDA BOOK',
                          child: Text(
                            'SAUDA BOOK',
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _documentTitle = val);
                        }
                      },
                    ),
                    const SizedBox(height: 12),

                    // Bill Type Selector
                    Row(
                      children: [
                        const Text(
                          "Rate Type: ",
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: textDark,
                          ),
                        ),
                        const SizedBox(width: 12),
                        ChoiceChip(
                          label: const Text("BILL"),
                          selected: _billType == "BILL",
                          selectedColor: msmRed,
                          labelStyle: TextStyle(
                            color:
                                _billType == "BILL" ? Colors.white : textDark,
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (v) {
                            if (v) setState(() => _billType = "BILL");
                          },
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text("NC"),
                          selected: _billType == "NC",
                          selectedColor: msmRed,
                          labelStyle: TextStyle(
                            color: _billType == "NC" ? Colors.white : textDark,
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (v) {
                            if (v) setState(() => _billType = "NC");
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Section: Transportation & Logistics
                    _buildSectionHeader("Transportation & Freight (भाड़ा)"),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _freightChargeCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(
                              labelText: _freightType == 'PER_MT'
                                  ? "Freight Charge (₹ / MT)"
                                  : "Freight / Transport (₹)",
                              hintText: "e.g. 850 or 0",
                              prefixIcon: const Icon(
                                  Icons.local_shipping_outlined,
                                  color: msmRed),
                              filled: true,
                              fillColor: Colors.grey[50],
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    BorderSide(color: Colors.grey.shade300),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    BorderSide(color: Colors.grey.shade300),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    const BorderSide(color: msmRed, width: 1.5),
                              ),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String>(
                            initialValue: _freightType,
                            decoration: InputDecoration(
                              labelText: "Freight Type",
                              filled: true,
                              fillColor: Colors.grey[50],
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    BorderSide(color: Colors.grey.shade300),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    BorderSide(color: Colors.grey.shade300),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    const BorderSide(color: msmRed, width: 1.5),
                              ),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'PER_MT',
                                child: Text("Per MT (₹/MT)",
                                    style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600)),
                              ),
                              DropdownMenuItem(
                                value: 'FIXED',
                                child: Text("Lump Sum (₹)",
                                    style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600)),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _freightType = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Section 2: Notes & Signatures
                    _buildSectionHeader("Remarks & Signatures"),
                    const SizedBox(height: 12),
                    _buildTextField(_noteCtrl, "Remarks / Notes", maxLines: 2),
                    const SizedBox(height: 12),
                    if (isMobile) ...[
                      _buildTextField(_signedByCtrl, "Prepared & Signed By"),
                      const SizedBox(height: 10),
                      _buildTextField(_approvedByCtrl, "Authorized Signatory"),
                    ] else ...[
                      Row(
                        children: [
                          Expanded(
                              child: _buildTextField(
                                  _signedByCtrl, "Prepared & Signed By")),
                          const SizedBox(width: 12),
                          Expanded(
                              child: _buildTextField(
                                  _approvedByCtrl, "Authorized Signatory")),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 24),

            // Action Buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton.icon(
                  onPressed: _isProcessing ? null : _handleShare,
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: const Text("Share PDF"),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textDark,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  onPressed: _isProcessing ? null : _handlePrint,
                  icon: _isProcessing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.print_rounded, size: 18),
                  label: const Text(
                    "Print",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: msmRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 22, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Row(
      children: [
        Container(
          width: 3,
          height: 14,
          color: msmRed,
          margin: const EdgeInsets.only(right: 6),
        ),
        Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: textDark,
          ),
        ),
      ],
    );
  }

  Widget _buildTextField(
    TextEditingController ctrl,
    String label, {
    int maxLines = 1,
  }) {
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontSize: 12, color: textGrey),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: msmRed, width: 1.5),
        ),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
    );
  }
}
