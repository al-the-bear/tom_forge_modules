/// D5 §7 seams S21 and S22: the published IR handed to a backend this build
/// does not have, and the programmatic report of which backends it does.
///
/// **S21.** The §8 page stream is a published intermediate: a backend nobody
/// anticipated — D23's office writers, D29's static-site generator — consumes
/// it without being able to start a walk (S10: nothing outside this directory
/// names the visitor). [webworkRenderBackendStream] is the entrance such a
/// backend is handed, beside `webworkRenderPrint` and the slide-list's
/// `webworkSlideList`; it returns the stream for its target and nothing
/// rendered from it, because the rendering is the backend's.
///
/// **S22.** A caller decides link-vs-warning from a report, not by probing.
/// [WebworkExportBackendAvailability] is that report — target → available, and
/// the reason when not. The §8 print flow reads it for its two destinations;
/// a D23/D29 backend reports into the same shape for its targets.
library;

import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'print_job.dart';
import 'serialize_visitor.dart';
import '../texts/export_text.dart';

/// The targets whose **IR** this build publishes and whose backend a later
/// wave supplies (S21).
///
/// A separate enum rather than [WebworkSerializeTarget], whose other members
/// already have their entrances (`webworkRenderPrint`, `webworkRenderClipboard`,
/// `webworkRenderContext`, `webworkSlideList`): a second way to reach the
/// print profile is the second profile S10 exists to prevent.
enum WebworkBackendTarget {
  /// DOCX/XLSX/ODT/ODS (D23).
  office,

  /// Static-site generation (D29).
  htmlSite;

  /// The visitor profile target this backend's stream is walked under.
  WebworkSerializeTarget get serializeTarget => switch (this) {
    WebworkBackendTarget.office => WebworkSerializeTarget.office,
    WebworkBackendTarget.htmlSite => WebworkSerializeTarget.htmlSite,
  };
}

/// The D5 §7 stream of [rootId] for [target] — the published IR (S21).
///
/// The same visitor, projections and S9 password exclusion as every other
/// entrance; only the profile's target differs. [today] anchors anything
/// relative in a projection (a board's `due` window). [embedHosts] is the
/// D3 §1.2 `publishing.embedHosts` a `web_embed` is sanitized against on
/// render.
/// [text] words the markers in the reader's language (D5 §7).
WebworkSerializedStream webworkRenderBackendStream({
  required WebworkDocument document,
  required String rootId,
  required WebworkBackendTarget target,
  WebworkSerializeScope scope = WebworkSerializeScope.subtree,
  WebworkDocumentResolver resolver = const WebworkNoExternalDocuments(),
  DateTime? today,
  List<String> embedHosts = webworkDefaultEmbedHosts,
  String Function(ForgeText text) text = webworkUnresolvedText,
}) => WebworkSerializeVisitor().serialize(
  document,
  rootId,
  profile: WebworkSerializeProfile(
    scope: scope,
    target: target.serializeTarget,
    today: today,
    embedHosts: embedHosts,
    text: text,
  ),
  resolver: resolver,
);

/// Why [section] may not be the root of a publish, or null when it may
/// (D29 §11).
///
/// A password section is never published. The visitor already keeps one out of
/// every stream it reaches by traversal, but a publish *rooted* at one would be
/// an explicit selection — the one case in which the D5 §8 print shows a
/// password's Title — and a site is public. So the wave-4 publish flow asks
/// this before it starts, and refuses at author time rather than emitting a
/// site whose only page is a marker.
ForgeText? webworkPublishRootRefusal(WebworkSection section) =>
    webworkWithholdsPasswordContent(section)
    ? const WebworkExportText('publish.passwordRootMessage.text')
    : null;

/// One target's line of a [WebworkExportBackendAvailability] report.
class WebworkExportAvailability {
  final bool available;

  /// Why the target is unavailable — for the warning a caller shows in place
  /// of a link (D29). Null when [available].
  final ForgeText? reason;

  const WebworkExportAvailability.available() : available = true, reason = null;

  const WebworkExportAvailability.unavailable(ForgeText this.reason)
    : available = false;

  @override
  String toString() => available ? 'available' : 'unavailable ($reason)';
}

/// Which export backends this build and host can reach, per target (S22).
///
/// Total over the target enum: every member has a line, so "not in the report"
/// is never a third answer a caller has to interpret.
class WebworkExportBackendAvailability<T extends Enum> {
  final Map<T, WebworkExportAvailability> _targets;

  /// [targets] must name every member of [values].
  WebworkExportBackendAvailability(
    List<T> values,
    Map<T, WebworkExportAvailability> targets,
  ) : _targets = Map.unmodifiable({
        for (final target in values)
          target:
              targets[target] ??
              (throw ArgumentError.value(
                targets,
                'targets',
                'has no line for ${target.name}',
              )),
      });

  /// The D5 §8 destinations, from what the host can do: a printer path, a way
  /// to write a file.
  static WebworkExportBackendAvailability<WebworkPrintTarget> forPrint({
    required bool canPrint,
    required bool canWriteFiles,
  }) => WebworkExportBackendAvailability(WebworkPrintTarget.values, {
    WebworkPrintTarget.printer: canPrint
        ? const WebworkExportAvailability.available()
        : const WebworkExportAvailability.unavailable(
            WebworkExportText('export.noPrintPathMessage.text'),
          ),
    WebworkPrintTarget.htmlFile: canWriteFiles
        ? const WebworkExportAvailability.available()
        : const WebworkExportAvailability.unavailable(
            WebworkExportText('export.noFileWriteMessage.text'),
          ),
  });

  /// The later-wave backends: their IR is published, their writers are not
  /// in this build.
  static WebworkExportBackendAvailability<WebworkBackendTarget> forBackends() =>
      WebworkExportBackendAvailability(WebworkBackendTarget.values, {
        WebworkBackendTarget.office:
            const WebworkExportAvailability.unavailable(
              WebworkExportText('export.officeMissingMessage.text'),
            ),
        WebworkBackendTarget.htmlSite:
            const WebworkExportAvailability.unavailable(
              WebworkExportText('export.siteMissingMessage.text'),
            ),
      });

  /// Every target and its line, in enum order.
  Map<T, WebworkExportAvailability> get targets => _targets;

  /// [target]'s line.
  WebworkExportAvailability of(T target) => _targets[target]!;

  bool isAvailable(T target) => of(target).available;

  /// The available targets, in enum order.
  Set<T> get available => {
    for (final entry in _targets.entries)
      if (entry.value.available) entry.key,
  };

  bool get anyAvailable => _targets.values.any((line) => line.available);
}
