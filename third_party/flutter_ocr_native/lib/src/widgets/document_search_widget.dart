import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/document_search_service.dart';

/// A widget that provides search functionality for OCR-extracted document text.
class DocumentSearchWidget extends StatefulWidget {
  /// The search service containing the document text.
  final DocumentSearchService searchService;

  /// Optional callback when a search is performed.
  final void Function(String query, List<SearchMatch> results)? onSearch;

  const DocumentSearchWidget({
    super.key,
    required this.searchService,
    this.onSearch,
  });

  @override
  State<DocumentSearchWidget> createState() => _DocumentSearchWidgetState();
}

class _DocumentSearchWidgetState extends State<DocumentSearchWidget> {
  final _searchController = TextEditingController();
  final _focusNode = FocusNode();

  List<SearchMatch> _results = [];
  int _currentMatchIndex = 0;
  bool _caseSensitive = false;
  bool _wholeWord = false;
  bool _useRegex = false;
  bool _showOptions = false;

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _performSearch() {
    final query = _searchController.text;
    if (query.isEmpty) {
      setState(() {
        _results = [];
        _currentMatchIndex = 0;
      });
      return;
    }

    final results = widget.searchService.search(
      query,
      caseSensitive: _caseSensitive,
      wholeWord: _wholeWord,
      useRegex: _useRegex,
    );

    setState(() {
      _results = results;
      _currentMatchIndex = results.isNotEmpty ? 0 : -1;
    });

    widget.onSearch?.call(query, results);
  }

  void _nextMatch() {
    if (_results.isEmpty) return;
    setState(() {
      _currentMatchIndex = (_currentMatchIndex + 1) % _results.length;
    });
  }

  void _previousMatch() {
    if (_results.isEmpty) return;
    setState(() {
      _currentMatchIndex =
          (_currentMatchIndex - 1 + _results.length) % _results.length;
    });
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _results = [];
      _currentMatchIndex = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasResults = _results.isNotEmpty;
    final currentMatch = hasResults ? _results[_currentMatchIndex] : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Search bar
        Card(
          elevation: 2,
          margin: EdgeInsets.zero,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        focusNode: _focusNode,
                        decoration: InputDecoration(
                          hintText: 'Search in document...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear),
                                  onPressed: _clearSearch,
                                )
                              : null,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          isDense: true,
                        ),
                        onChanged: (_) => _performSearch(),
                        onSubmitted: (_) => _nextMatch(),
                        textInputAction: TextInputAction.search,
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Navigation buttons
                    if (hasResults) ...[
                      IconButton(
                        icon: const Icon(Icons.keyboard_arrow_up),
                        onPressed: _previousMatch,
                        tooltip: 'Previous match',
                      ),
                      IconButton(
                        icon: const Icon(Icons.keyboard_arrow_down),
                        onPressed: _nextMatch,
                        tooltip: 'Next match',
                      ),
                    ],
                    // Options toggle
                    IconButton(
                      icon: Icon(
                        _showOptions ? Icons.tune : Icons.tune_outlined,
                        color: _showOptions ? theme.colorScheme.primary : null,
                      ),
                      onPressed: () =>
                          setState(() => _showOptions = !_showOptions),
                      tooltip: 'Search options',
                    ),
                  ],
                ),
              ),
              // Search options
              if (_showOptions)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      FilterChip(
                        label: const Text('Aa'),
                        tooltip: 'Case sensitive',
                        selected: _caseSensitive,
                        onSelected: (v) {
                          setState(() => _caseSensitive = v);
                          _performSearch();
                        },
                      ),
                      FilterChip(
                        label: const Text('W'),
                        tooltip: 'Whole word',
                        selected: _wholeWord,
                        onSelected: (v) {
                          setState(() => _wholeWord = v);
                          _performSearch();
                        },
                      ),
                      FilterChip(
                        label: const Text('.*'),
                        tooltip: 'Use regex',
                        selected: _useRegex,
                        onSelected: (v) {
                          setState(() => _useRegex = v);
                          _performSearch();
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        // Results count
        if (_searchController.text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              hasResults
                  ? '${_currentMatchIndex + 1} of ${_results.length} matches'
                  : 'No matches found',
              style: TextStyle(
                color: hasResults ? Colors.grey.shade600 : Colors.red.shade400,
                fontSize: 13,
              ),
            ),
          ),

        // Current match with context
        if (currentMatch != null)
          Card(
            elevation: 1,
            margin: const EdgeInsets.only(top: 8),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Line ${currentMatch.lineNumber}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: () {
                          Clipboard.setData(
                              ClipboardData(text: currentMatch.lineText));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Line copied'),
                              duration: Duration(seconds: 1),
                            ),
                          );
                        },
                        tooltip: 'Copy line',
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Context before
                  if (currentMatch.contextBefore != null)
                    Text(
                      currentMatch.contextBefore!,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                        fontStyle: FontStyle.italic,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  // Highlighted match
                  RichText(
                    text: TextSpan(
                      style: TextStyle(
                        fontSize: 14,
                        color: theme.textTheme.bodyMedium?.color,
                      ),
                      children: [
                        TextSpan(text: currentMatch.textBefore),
                        TextSpan(
                          text: currentMatch.matchedText,
                          style: TextStyle(
                            backgroundColor: Colors.yellow.shade200,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        TextSpan(text: currentMatch.textAfter),
                      ],
                    ),
                  ),
                  // Context after
                  if (currentMatch.contextAfter != null)
                    Text(
                      currentMatch.contextAfter!,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                        fontStyle: FontStyle.italic,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ),

        // All matches list
        if (hasResults && _results.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ExpansionTile(
              title: Text(
                'All Matches (${_results.length})',
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              tilePadding: EdgeInsets.zero,
              children: [
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _results.length,
                  itemBuilder: (context, index) {
                    final match = _results[index];
                    final isSelected = index == _currentMatchIndex;
                    return ListTile(
                      dense: true,
                      selected: isSelected,
                      selectedTileColor: theme.colorScheme.primaryContainer
                          .withValues(alpha: 0.3),
                      leading: CircleAvatar(
                        radius: 14,
                        backgroundColor: isSelected
                            ? theme.colorScheme.primary
                            : Colors.grey.shade300,
                        child: Text(
                          '${match.lineNumber}',
                          style: TextStyle(
                            fontSize: 11,
                            color: isSelected
                                ? Colors.white
                                : Colors.grey.shade700,
                          ),
                        ),
                      ),
                      title: RichText(
                        text: TextSpan(
                          style: TextStyle(
                            fontSize: 13,
                            color: theme.textTheme.bodyMedium?.color,
                          ),
                          children: [
                            TextSpan(
                              text: _truncate(match.textBefore, 20,
                                  fromEnd: true),
                            ),
                            TextSpan(
                              text: match.matchedText,
                              style: TextStyle(
                                backgroundColor: Colors.yellow.shade200,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            TextSpan(
                              text: _truncate(match.textAfter, 20),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => setState(() => _currentMatchIndex = index),
                    );
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }

  String _truncate(String text, int maxLength, {bool fromEnd = false}) {
    if (text.length <= maxLength) return text;
    if (fromEnd) {
      return '...${text.substring(text.length - maxLength)}';
    }
    return '${text.substring(0, maxLength)}...';
  }
}

/// A standalone search page that includes document upload and search.
class DocumentSearchPage extends StatefulWidget {
  /// Optional pre-loaded text (if document was already OCR'd).
  final String? initialText;

  /// Optional file name.
  final String? fileName;

  const DocumentSearchPage({
    super.key,
    this.initialText,
    this.fileName,
  });

  @override
  State<DocumentSearchPage> createState() => _DocumentSearchPageState();
}

class _DocumentSearchPageState extends State<DocumentSearchPage>
    with SingleTickerProviderStateMixin {
  DocumentSearchService? _searchService;
  late TabController _tabController;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    if (widget.initialText != null) {
      _searchService = DocumentSearchService(
        text: widget.initialText!,
        fileName: widget.fileName,
      );
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// Call this method to set the OCR text from external source.
  void setDocumentText(String text, {String? fileName, String? documentType}) {
    setState(() {
      _searchService = DocumentSearchService(
        text: text,
        fileName: fileName,
        documentType: documentType,
      );
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final service = _searchService;

    if (service == null) {
      return _buildEmptyState(theme);
    }

    return Column(
      children: [
        // Document info header
        Card(
          margin: const EdgeInsets.all(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.description,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        service.fileName ?? 'Document',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${service.lineCount} lines • ${service.wordCount} words • ${service.charCount} chars',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _searchService = null),
                  tooltip: 'Clear document',
                ),
              ],
            ),
          ),
        ),

        // Tab bar
        TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.search), text: 'Search'),
            Tab(icon: Icon(Icons.list_alt), text: 'Fields'),
            Tab(icon: Icon(Icons.numbers), text: 'Numbers'),
            Tab(icon: Icon(Icons.calendar_today), text: 'Dates'),
          ],
        ),

        // Tab content
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              // Search tab
              Padding(
                padding: const EdgeInsets.all(16),
                child: DocumentSearchWidget(searchService: service),
              ),

              // Fields tab
              _buildFieldsTab(service),

              // Numbers tab
              _buildNumbersTab(service),

              // Dates tab
              _buildDatesTab(service),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.upload_file,
              size: 72,
              color: theme.colorScheme.primary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            const Text(
              'No document loaded',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Upload a document to enable search functionality',
              style: TextStyle(color: Colors.grey.shade600),
              textAlign: TextAlign.center,
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(
                _error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFieldsTab(DocumentSearchService service) {
    final fields = service.extractLabelValues();
    if (fields.isEmpty) {
      return const Center(
        child: Text('No label-value fields found in document'),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: fields.length,
      itemBuilder: (context, index) {
        final entry = fields.entries.elementAt(index);
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            title: Text(
              entry.key,
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey.shade700,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: SelectableText(
              entry.value,
              style: const TextStyle(fontSize: 14),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.copy, size: 18),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: entry.value));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('${entry.key} copied'),
                    duration: const Duration(seconds: 1),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildNumbersTab(DocumentSearchService service) {
    final numbers = service.extractNumbers();
    if (numbers.isEmpty) {
      return const Center(child: Text('No numbers found in document'));
    }

    // Sort by value descending
    numbers.sort((a, b) => b.value.compareTo(a.value));

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: numbers.length,
      itemBuilder: (context, index) {
        final num = numbers[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              child: Text('${index + 1}', style: const TextStyle(fontSize: 12)),
            ),
            title: Text(
              num.originalText,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            subtitle: Text(
              'Line ${num.lineNumber}: ${_truncateMiddle(num.lineText, 50)}',
              style: const TextStyle(fontSize: 12),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.copy, size: 18),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: num.originalText));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Number copied'),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildDatesTab(DocumentSearchService service) {
    final dates = service.extractDates();
    if (dates.isEmpty) {
      return const Center(child: Text('No dates found in document'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: dates.length,
      itemBuilder: (context, index) {
        final date = dates[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: const CircleAvatar(
              child: Icon(Icons.calendar_today, size: 18),
            ),
            title: Text(
              date.originalText,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            subtitle: Text(
              'Line ${date.lineNumber}: ${_truncateMiddle(date.lineText, 50)}',
              style: const TextStyle(fontSize: 12),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.copy, size: 18),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: date.originalText));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Date copied'),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  String _truncateMiddle(String text, int maxLength) {
    if (text.length <= maxLength) return text;
    final half = (maxLength - 3) ~/ 2;
    return '${text.substring(0, half)}...${text.substring(text.length - half)}';
  }
}
