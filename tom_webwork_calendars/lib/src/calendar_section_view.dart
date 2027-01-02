/// The calendar section's editor (D9 §7): `tom_calendar_ui`'s
/// [TomCalendarView] over a calendar section.
///
/// The view — the grid, the day list, creating on an empty day, the D9 §4.4
/// occurrence actions, the D9 §4.3 custom-recurrence badge — is the module's
/// and shows a host's occurrences. What is Webwork's stays here: the index the
/// occurrences come from (this section's strategy section 5.3 body plus the
/// folder's strategy section 6.1 sidecar, followed rather than rebuilt), which
/// of them this section can write (only its own; a sidecar appointment lives in
/// the annotation store, which D11 owns writing to), every write through the
/// D2 §2.3 mutation API, the overlay that opens the section an event belongs
/// to, the D2 §4.1 block anchor and the D12 §3.3 action focus.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_calendar_ui/tom_calendar_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_query/tom_query.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// The row key of this event's own occurrence in the day list
/// ([tomCalendarEventKey]).
extension WebworkCalendarEventKey on TomIndexEntry<CalendarAppointment> {
  ValueKey<String> get key => tomCalendarEventKey(payload.id, payload.start);
}

/// A calendar section's editor.
class WebworkCalendarSectionView extends StatefulWidget {
  const WebworkCalendarSectionView({
    super.key,
    required this.section,
    required this.scope,
    this.annotations,
    this.onBlockSelected,
    this.readOnly = false,
    this.onChanged,
    this.newAppointmentId,
    this.onOpenSection,
    this.clock = CalendarClock.system,
    this.onActionFocus,
  });

  /// The calendar section this view shows and, unless [readOnly], writes to.
  ///
  /// The view's index is this section's own strategy section 5.3 body plus the
  /// folder's strategy section 6.1 sidecar ([annotations]) — the D9 §5
  /// *section* scope. The workspace scope is the shell's held index and is not
  /// this one.
  final WebworkSection section;

  /// The folder's D11 store, whose appointments (strategy section 6.1) join the
  /// section's own. Null where there is no folder store — a section rendered on
  /// its own.
  final TomAnnotationStore? annotations;

  /// Resolves the section an event belongs to, for *opening* an event.
  final WebworkRenderScope scope;

  /// Suppresses every editing affordance — what the D5 §5 merge view's
  /// base/ours/theirs panes hand in.
  final bool readOnly;

  /// Fired after a write, so the host can mark the document dirty.
  final VoidCallback? onChanged;

  /// Mints the UUID for a created or detached appointment; production leaves
  /// it null and gets a v4.
  final String Function()? newAppointmentId;

  /// Reports the tapped appointment as a D2 §4.1 block anchor, or clears it —
  /// the **appointment's** id, which `webworkSectionPlainText` resolves
  /// against `content.appointments`.
  final ValueChanged<String?>? onBlockSelected;

  /// Invoked when an event's section is opened (in addition to the overlay).
  final void Function(
    WebworkSection section,
    TomIndexEntry<CalendarAppointment> event,
  )?
  onOpenSection;

  /// What "today" is and whose days the grid, the day list and the editor
  /// read (D9 §3 rule 3). The app passes the device's; a test passes a fixed
  /// one.
  final CalendarClock clock;

  /// Hands the D12 §3.3 action table the `webwork.calendar.addAppointment`
  /// this view performs — on the day it has selected — or withdraws it with
  /// null. `WebworkContentViewContext.onActionFocus`.
  final ValueChanged<WebworkBodyFocus?>? onActionFocus;

  @override
  State<WebworkCalendarSectionView> createState() =>
      WebworkCalendarSectionViewState();
}

class WebworkCalendarSectionViewState
    extends State<WebworkCalendarSectionView> {
  static const _codec = WebworkCalendarCodec();

  /// The calendar's own actions, for the D12 focus.
  final TomCalendarController _calendar = TomCalendarController();

  /// This view's index, **owned and followed** rather than rebuilt: built once
  /// per (section, store) and converged from the document's D2 §8.2 stream and
  /// the store's change stream, so an edit — from this view, an undo, a merge,
  /// a script — reaches the day list with no rebuild.
  late WebworkEventIndex _index;
  StreamSubscription<WebworkChangeEvent>? _documentFeed;
  StreamSubscription<TomAnnotationChange>? _storeFeed;

  /// Test hooks: the index this view follows, and whether it still follows
  /// anything.
  WebworkEventIndex get index => _index;
  @visibleForTesting
  bool get isFollowing => _documentFeed != null || _storeFeed != null;

  /// The id last reported, so re-opening the same event does not re-report it.
  String? _reported;

  /// Builds [_index] for the current widget and follows its two sources. Only
  /// events naming **this** section are folded in: `applyEvent` appends any
  /// section an event names, which would widen this index to every calendar
  /// section of the document.
  void _follow() {
    unawaited(_documentFeed?.cancel());
    unawaited(_storeFeed?.cancel());
    final section = widget.section;
    _index = WebworkEventIndex.build(
      sections: [section],
      annotations: widget.annotations,
    );
    final document = section.document;
    _documentFeed = document?.changes.listen((event) {
      if (event.sectionId != section.id) return;
      if (_index.applyEvent(event, document) && mounted) setState(() {});
    });
    _storeFeed = widget.annotations?.changes.listen((_) {
      if (_index.refreshAnnotations() && mounted) setState(() {});
    });
  }

  @override
  void initState() {
    super.initState();
    _follow();
    _reportActionFocus();
  }

  /// The calendar is a section focus: the action it performs is a new
  /// appointment on the selected day, read when the action runs.
  void _reportActionFocus() {
    final report = widget.onActionFocus;
    if (report == null) return;
    report(
      widget.readOnly
          ? null
          : WebworkBodyFocus(
              kind: WebworkFocusKind.section,
              perform: {
                webworkCalendarAddAppointmentId: _calendar.addAppointment,
              },
            ),
    );
  }

  @override
  void didUpdateWidget(WebworkCalendarSectionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only a different section object or store needs a new index: a parent
    // rebuild hands down the same two, and a merge replaces the document
    // model, so the section object changes and the new one is followed.
    if (!identical(widget.section, oldWidget.section) ||
        !identical(widget.annotations, oldWidget.annotations)) {
      _follow();
    }
    // Re-reported only when read-only changes: the action reads the selected
    // day when it runs, not when it was reported.
    if (widget.readOnly != oldWidget.readOnly) _reportActionFocus();
  }

  @override
  void dispose() {
    unawaited(_documentFeed?.cancel());
    unawaited(_storeFeed?.cancel());
    _documentFeed = null;
    _storeFeed = null;
    widget.onBlockSelected?.call(null);
    widget.onActionFocus?.call(null);
    super.dispose();
  }

  /// The occurrences of a day, in the clock's frame: this section's own,
  /// which it writes, and the strategy section 6.1 sidecar's, which it only
  /// opens.
  List<TomCalendarOccurrence> _occurrencesOn(DateTime day) {
    final section = widget.section;
    return [
      for (final event in _index.eventsOnDayIn(day, widget.clock.frame))
        TomCalendarOccurrence(
          appointment: event.payload,
          series: _index.seriesOf(event.payload.id),
          // A collaboration event's `ownerId` names the section it is
          // *anchored on*, not where the appointment lives.
          editable:
              !widget.readOnly &&
              event.origin == WebworkIndexSource.section &&
              event.ownerId == section.id,
          shared: event.origin == WebworkIndexSource.collaboration,
          data: event,
        ),
    ];
  }

  /// Applies [transform] to the section's appointment list as one D2 §2.3
  /// write: the inverse and the `updated` stamp come from the mutation the
  /// codec performs, and the followed index folds the emitted change in.
  void _edit(
    String label,
    List<CalendarAppointment> Function(List<CalendarAppointment> current)
    transform,
  ) {
    if (widget.readOnly) return;
    final section = widget.section;
    final next = transform(_codec.appointmentsFromSection(section));
    final undo = _codec.storeAppointmentsInSection(
      section,
      next,
      label: ForgeText.literal(label),
    );
    // Null means the transform produced the list that was already stored.
    if (undo == null) return;
    widget.onChanged?.call();
  }

  /// Reports the tapped event's appointment as this section's block anchor —
  /// **when it is one**: the index also carries the folder's sidecar
  /// appointments, anchored on other sections and in no `content.appointments`
  /// at all, so the event must come from this section and its id must
  /// resolve in its body.
  void _report(TomCalendarOccurrence occurrence) {
    final event = occurrence.data! as TomIndexEntry<CalendarAppointment>;
    final section = widget.section;
    final id = event.payload.id;
    final anchored =
        event.ownerId == section.id && webworkSectionHasBlock(section, id);
    final next = anchored ? id : null;
    if (next == _reported) return;
    _reported = next;
    widget.onBlockSelected?.call(next);
  }

  /// Opens the section an event belongs to: fires
  /// [WebworkCalendarSectionView.onOpenSection] and shows it in an overlay
  /// over the calendar; closing returns to the calendar unchanged.
  void _open(TomCalendarOccurrence occurrence) {
    final event = occurrence.data! as TomIndexEntry<CalendarAppointment>;
    final section = widget.scope.resolver(WebworkRef.section(event.ownerId));
    if (section == null) return;
    widget.onOpenSection?.call(section, event);
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          key: ValueKey('overlay-${event.payload.id}'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // A finite height, stated here: a dialog shrink-wraps, and an
                // event on a calendar section opens that same section, whose
                // body fills the space it is given.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.7,
                  ),
                  child: SingleChildScrollView(
                    child: WebworkSectionView(
                      section: section,
                      depth: 1,
                      scope: widget.scope,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: const ValueKey('overlay-close'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => TomScope.withScope(
    // Constructed under its package name, where the roots mount its texts.
    'tom_calendar_ui',
    () => TomCalendarView(
      key: ValueKey('webwork-calendar-${widget.section.id}'),
      occurrencesOn: _occurrencesOn,
      onEdit: widget.readOnly ? null : _edit,
      onOpen: _open,
      onSelect: _report,
      readOnly: widget.readOnly,
      clock: widget.clock,
      newAppointmentId: widget.newAppointmentId,
      controller: _calendar,
    ),
  );
}
