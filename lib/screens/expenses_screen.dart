import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/format.dart';
import '../widgets/filter_bar.dart';
import 'expense_form_screen.dart';

import '../core/app_theme.dart';
class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key, this.from, this.to});

  /// Starting expense-date range (yyyy-mm-dd), e.g. from the "Month Expenses"
  /// dashboard card. It stays on while searching until the user changes it.
  final String? from;
  final String? to;

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  final search = TextEditingController();
  Timer? debounce;
  bool loading = true;
  String? error;
  List<dynamic> rows = [];

  static const filters = [DateRangeFilter(id: 'date', label: 'Expense date')];

  /// The range a dashboard card opened this list with.
  late final DateTimeRange? startRange = _startingRange(widget.from, widget.to);

  late Map<String, Object?> values = {'date': startRange};

  /// A dashboard card's from/to, for display; a missing end shows as today.
  static DateTimeRange? _startingRange(String? from, String? to) {
    final start = DateTime.tryParse(from ?? '') ?? DateTime.tryParse(to ?? '');
    if (start == null) return null;
    final end = DateTime.tryParse(to ?? '') ?? DateTime.now();
    return dateOnlyRange(DateTimeRange(start: start, end: end.isBefore(start) ? start : end));
  }

  bool get hasFilters => search.text.trim().isNotEmpty || values['date'] != null;

  void clearFilters() {
    search.clear();
    setState(() => values = {'date': null});
    searchNow();
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  void searchNow() {
    debounce?.cancel();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });

    final range = values['date'] as DateTimeRange?;
    try {
      final response = await context.read<ApiClient>().get(
        '/expenses',
        query: {
          'q': search.text.trim(),
          // Until the dates are changed, send the card's own from/to unchanged.
          if (range != null) 'from': range == startRange ? widget.from : isoDate(range.start),
          if (range != null) 'to': range == startRange ? widget.to : isoDate(range.end),
        },
      );

      if (!mounted) return;
      setState(() => rows = List<dynamic>.from(response.data['data'] ?? []));
    } catch (e) {
      if (!mounted) return;
      setState(() => error = context.read<ApiClient>().messageFromError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Expenses', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                    Text('Track and scan expense receipts', style: TextStyle(color: context.muted)),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: () async {
                  final changed = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(builder: (_) => ExpenseFormScreen(onSaved: load)),
                  );
                  if (changed == true) load();
                },
                icon: const Icon(Icons.add),
                label: const Text('Add'),
              ),
            ],
          ),
          ),
        ),
        FilterBar(
          filters: filters,
          values: values,
          onChanged: (v) {
            setState(() => values = v);
            searchNow();
          },
          search: search,
          searchHint: 'Search expenses',
          onSearchChanged: (_) {
            debounce?.cancel();
            debounce = Timer(const Duration(milliseconds: 450), load);
          },
          onSearchSubmitted: (_) => searchNow(),
          onSearchCleared: searchNow,
        ),
        Expanded(child: _list()),
      ],
    );
  }

  Widget _list() {
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (loading)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (error != null)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton.icon(onPressed: load, icon: const Icon(Icons.refresh), label: const Text('Retry')),
                ],
              ),
            )
          else if (rows.isEmpty && hasFilters)
            FilteredEmptyState(
              message: 'No expenses match these filters',
              hint: 'Check the spelling, or try other words or dates.',
              clearLabel: 'Clear filters',
              onClear: clearFilters,
            )
          else if (rows.isEmpty)
            Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('No expenses found.', style: TextStyle(color: context.faint))),
            )
          else
            ...rows.map((raw) {
              final row = Map<String, dynamic>.from(raw as Map);
              final amount = double.tryParse('${row['amount'] ?? 0}') ?? 0;
              final payee = row['payee'] ?? row['vendor'] ?? row['description'] ?? 'Expense';
              final date = row['expense_date'] ?? row['created_at'] ?? '';

              return Card(
                elevation: 0,
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.receipt_long)),
                  title: Text('$payee', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('$date'),
                  trailing: Text(
                    'UGX ${amount.toStringAsFixed(0)}',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
