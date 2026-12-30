import 'package:classico_pro/core/database/app_database.dart';

class LoungeInvoiceVm {
  const LoungeInvoiceVm({
    required this.invoice,
    this.items = const <LoungeInvoiceItemRow>[],
  });

  final LoungeInvoiceRow invoice;
  final List<LoungeInvoiceItemRow> items;

  int get totalPiasters {
    int sum = 0;
    for (final LoungeInvoiceItemRow item in items) {
      sum += item.totalPiasters;
    }
    return sum;
  }
}

class LoungePosState {
  const LoungePosState({
    this.isLoading = false,
    this.invoices = const <LoungeInvoiceVm>[],
    this.selectedInvoiceId,
    this.menuItems = const <MenuItemRow>[],
    this.runningSessions = const <SessionRow>[],
    this.customers = const <CustomerRow>[],
    this.pastLabels = const <String>[],
    this.errorMessage,
  });

  final bool isLoading;
  final List<LoungeInvoiceVm> invoices;
  final String? selectedInvoiceId;
  final List<MenuItemRow> menuItems;
  final List<SessionRow> runningSessions;
  final List<CustomerRow> customers;
  final List<String> pastLabels;
  final String? errorMessage;

  LoungeInvoiceVm? get selectedInvoice {
    if (invoices.isEmpty) return null;
    if (selectedInvoiceId == null) return invoices.first;
    for (final LoungeInvoiceVm inv in invoices) {
      if (inv.invoice.id == selectedInvoiceId) return inv;
    }
    return invoices.first;
  }

  LoungePosState copyWith({
    bool? isLoading,
    List<LoungeInvoiceVm>? invoices,
    String? selectedInvoiceId,
    List<MenuItemRow>? menuItems,
    List<SessionRow>? runningSessions,
    List<CustomerRow>? customers,
    List<String>? pastLabels,
    String? errorMessage,
    bool clearError = false,
  }) {
    return LoungePosState(
      isLoading: isLoading ?? this.isLoading,
      invoices: invoices ?? this.invoices,
      selectedInvoiceId: selectedInvoiceId ?? this.selectedInvoiceId,
      menuItems: menuItems ?? this.menuItems,
      runningSessions: runningSessions ?? this.runningSessions,
      customers: customers ?? this.customers,
      pastLabels: pastLabels ?? this.pastLabels,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
