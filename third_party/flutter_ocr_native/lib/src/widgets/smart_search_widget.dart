import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/smart_document_search.dart';

/// A user-friendly smart search widget that understands natural language queries.
///
/// Instead of raw text search, users can ask questions like:
/// - "What is the name?"
/// - "Show aadhaar number"
/// - "EMI amount"
/// - "Phone number"
///
/// And get direct answers from the extracted document data.
class SmartSearchWidget extends StatefulWidget {
  /// The smart search service.
  final SmartDocumentSearch searchService;

  /// Optional title for the search.
  final String? title;

  /// Callback when a result is found.
  final void Function(SmartSearchResult result)? onResult;

  const SmartSearchWidget({
    super.key,
    required this.searchService,
    this.title,
    this.onResult,
  });

  @override
  State<SmartSearchWidget> createState() => _SmartSearchWidgetState();
}

class _SmartSearchWidgetState extends State<SmartSearchWidget> {
  final _searchController = TextEditingController();
  final _focusNode = FocusNode();

  SmartSearchResult? _result;
  List<String> _suggestions = [];
  bool _showSuggestions = false;

  @override
  void initState() {
    super.initState();
    _suggestions = widget.searchService.getSuggestions();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _performSearch(String query) {
    if (query.trim().isEmpty) {
      setState(() {
        _result = null;
        _showSuggestions = true;
      });
      return;
    }

    final result = widget.searchService.query(query);
    setState(() {
      _result = result;
      _showSuggestions = false;
    });
    widget.onResult?.call(result);
  }

  void _onSuggestionTap(String suggestion) {
    _searchController.text = suggestion;
    _performSearch(suggestion);
    _focusNode.unfocus();
  }

  void _copyResult() {
    if (_result?.value != null) {
      Clipboard.setData(ClipboardData(text: _result!.value!));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${_result!.fieldName ?? 'Value'} copied!'),
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quickSummary = widget.searchService.getQuickSummary();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Search bar
        Card(
          elevation: 2,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.title != null) ...[
                  Text(
                    widget.title!,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _searchController,
                  focusNode: _focusNode,
                  decoration: InputDecoration(
                    hintText:
                        'Ask anything... e.g., "name", "phone", "loan amount"',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {
                                _result = null;
                                _showSuggestions = true;
                              });
                            },
                          )
                        : null,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: Colors.grey.shade50,
                  ),
                  onChanged: (value) {
                    if (value.isEmpty) {
                      setState(() => _showSuggestions = true);
                    }
                  },
                  onSubmitted: _performSearch,
                  textInputAction: TextInputAction.search,
                ),
                const SizedBox(height: 8),
                // Quick action buttons
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _quickSearchChip('Name', Icons.person),
                    _quickSearchChip('Phone', Icons.phone),
                    _quickSearchChip('Address', Icons.location_on),
                    _quickSearchChip('Account/Loan No', Icons.tag),
                    _quickSearchChip('Amount', Icons.currency_rupee),
                  ],
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Result display
        if (_result != null) _buildResultCard(theme),

        // Suggestions
        if (_showSuggestions && _result == null) ...[
          _buildSuggestionsCard(theme),
        ],

        // Quick summary (when no search)
        if (_result == null &&
            !_showSuggestions &&
            quickSummary.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildQuickSummaryCard(theme, quickSummary),
        ],
      ],
    );
  }

  Widget _quickSearchChip(String label, IconData icon) {
    return ActionChip(
      avatar: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: () => _onSuggestionTap(label.toLowerCase()),
    );
  }

  Widget _buildResultCard(ThemeData theme) {
    final result = _result!;

    if (!result.found) {
      return Card(
        color: Colors.orange.shade50,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.search_off, color: Colors.orange.shade700),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'No result found',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.orange.shade800,
                      ),
                    ),
                    Text(
                      'Try different keywords like "name", "phone", "amount"',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.orange.shade700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    Color cardColor;
    IconData resultIcon;

    switch (result.resultType) {
      case SearchResultType.exactMatch:
        cardColor = Colors.green.shade50;
        resultIcon = Icons.check_circle;
        break;
      case SearchResultType.fuzzyMatch:
        cardColor = Colors.blue.shade50;
        resultIcon = Icons.info;
        break;
      case SearchResultType.extracted:
        cardColor = Colors.teal.shade50;
        resultIcon = Icons.auto_awesome;
        break;
      case SearchResultType.textMatch:
        cardColor = Colors.grey.shade100;
        resultIcon = Icons.text_fields;
        break;
      case SearchResultType.notFound:
        cardColor = Colors.orange.shade50;
        resultIcon = Icons.search_off;
        break;
    }

    return Card(
      color: cardColor,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(resultIcon, color: theme.primaryColor, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    result.fieldName ?? 'Result',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (result.confidence < 1.0)
                  Chip(
                    label: Text(
                      '${(result.confidence * 100).toInt()}% match',
                      style: const TextStyle(fontSize: 10),
                    ),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
                IconButton(
                  icon: const Icon(Icons.copy, size: 20),
                  onPressed: _copyResult,
                  tooltip: 'Copy',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: SelectableText(
                result.value!,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (result.additionalMatches != null &&
                result.additionalMatches!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                '${result.additionalMatches!.length} more matches:',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 4),
              ...result.additionalMatches!.take(3).map((match) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '• $match',
                      style: const TextStyle(fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  )),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestionsCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.lightbulb_outline,
                    color: Colors.amber.shade700, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Try searching for:',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _suggestions.take(10).map((suggestion) {
                return InkWell(
                  onTap: () => _onSuggestionTap(suggestion),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: theme.primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: theme.primaryColor.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      suggestion,
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.primaryColor,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickSummaryCard(ThemeData theme, Map<String, String> summary) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.summarize, color: theme.primaryColor, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Quick Summary',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const Divider(),
            ...summary.entries.map((entry) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 120,
                        child: Text(
                          entry.key,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ),
                      const Text(': '),
                      Expanded(
                        child: Text(
                          entry.value,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: entry.value));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('${entry.key} copied'),
                              duration: const Duration(seconds: 1),
                            ),
                          );
                        },
                        child: Icon(Icons.copy,
                            size: 14, color: Colors.grey.shade400),
                      ),
                    ],
                  ),
                )),
          ],
        ),
      ),
    );
  }
}

/// A full-page smart search screen.
class SmartSearchPage extends StatelessWidget {
  final SmartDocumentSearch searchService;
  final String? documentType;

  const SmartSearchPage({
    super.key,
    required this.searchService,
    this.documentType,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Search ${documentType ?? 'Document'}'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SmartSearchWidget(
          searchService: searchService,
          title: 'What would you like to find?',
        ),
      ),
    );
  }
}
