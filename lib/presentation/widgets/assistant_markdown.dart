import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// An assistant reply: Markdown (lists, tables, bold, code) drawn with
/// minimal_ui's type and colours, money figures in tabular mono.
class AssistantMarkdown extends StatelessWidget {
  const AssistantMarkdown(this.data, {super.key});

  final String data;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final body = t.text.body.copyWith(color: t.colors.foreground);
    return MarkdownBody(
      data: data,
      styleSheet: MarkdownStyleSheet(
        p: body,
        a: body.copyWith(
          color: t.colors.primary,
          decoration: TextDecoration.underline,
        ),
        strong: body.copyWith(fontWeight: FontWeight.w600),
        em: body.copyWith(fontStyle: FontStyle.italic),
        h1: t.text.h2,
        h2: t.text.h3,
        h3: t.text.h3,
        h4: t.text.label,
        h5: t.text.label,
        h6: t.text.label,
        listBullet: body,
        code: t.text.mono.copyWith(backgroundColor: t.colors.muted),
        codeblockDecoration: BoxDecoration(
          color: t.colors.muted,
          borderRadius: BorderRadius.circular(MinimalCorners.r8),
        ),
        codeblockPadding: MinimalInsets.all12,
        blockquote: body.copyWith(color: t.colors.mutedForeground),
        blockquoteDecoration: const BoxDecoration(),
        blockquotePadding: MinimalInsets.horizontal12,
        tableHead: t.text.label,
        tableBody: t.text.mono.copyWith(color: t.colors.foreground),
        tableBorder: TableBorder.all(color: t.colors.border),
        tableCellsPadding: MinimalInsets.all8,
        tableHeadCellsPadding: MinimalInsets.all8,
        tableColumnWidth: const IntrinsicColumnWidth(),
        blockSpacing: MinimalSpacing.s12,
        horizontalRuleDecoration: BoxDecoration(
          border: Border(top: BorderSide(color: t.colors.border)),
        ),
      ),
      onTapLink: (text, href, title) {
        final uri = href == null ? null : Uri.tryParse(href);
        if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
          launchUrl(uri);
        }
      },
    );
  }
}
