import AppKit
import MIDIStudioCore
import QuartzCore

/// Everything the piano roll draws, taken from the model in one go.
struct RollState {
    var song: Song
    var revision: Int
    var selectedTrackIndex: Int?
    var selectedNotes: Set<Note.ID>
    var grid: GridValue
    var zoom: Double
    var playhead: Int
    var isPlaying: Bool
    var followPlayhead: Bool
    var showsOtherTracks: Bool
    var recordedNotes: [Note]
    var heldPitches: Set<Int>
    var length: Int
    var rowHeight: CGFloat = RollMetrics.rowHeight
    var selectedCommentID: SongComment.ID?
    /// The comment whose popover is open.
    var draft: CommentDraft?
    var isPlacingComment = false
    var isPenOn = false
    var penShape = PenShape.note
    var showsDoneComments = false
    var timeSelection: Range<Int>?
    var editingRange: RangeDraft?
    var reveal: RevealRequest?

    var selectedTrack: Track? { selectedTrackIndex.map { song.tracks[$0] } }
}

/// One time-to-position and pitch-to-position mapping for the ruler, grid, keys and velocity lane.
enum RollMetrics {
    static let keysWidth: CGFloat = 56
    static let rulerHeight: CGFloat = 26
    static let velocityHeight: CGFloat = 76
    /// The height of a row at 100%.
    static let rowHeight: CGFloat = 14
    static let pointsPerQuarter: CGFloat = 96
    static let resizeHandle: CGFloat = 6
    static func gridHeight(_ state: RollState) -> CGFloat { state.rowHeight * 128 }

    static func pointsPerTick(_ state: RollState) -> CGFloat {
        pointsPerQuarter * CGFloat(state.zoom) / CGFloat(state.song.ticksPerQuarter)
    }
    static func x(_ tick: Int, _ state: RollState) -> CGFloat { CGFloat(tick) * pointsPerTick(state) }
    static func tick(_ x: CGFloat, _ state: RollState) -> Int { Int((x / pointsPerTick(state)).rounded()) }
    static func y(_ pitch: Int, _ state: RollState) -> CGFloat { CGFloat(127 - pitch) * state.rowHeight }
    static func pitch(_ y: CGFloat, _ state: RollState) -> Int { (127 - Int(floor(y / state.rowHeight))).clamped(to: 0...127) }

    static func rect(_ note: Note, _ state: RollState) -> NSRect {
        NSRect(x: x(note.start, state), y: y(note.pitch, state) + 1,
               width: max(3, x(note.end, state) - x(note.start, state) - 1), height: state.rowHeight - 2)
    }

    static func rect(_ area: NoteArea, _ state: RollState) -> NSRect {
        NSRect(x: x(area.start, state), y: y(area.high, state), width: x(area.end, state) - x(area.start, state),
               height: CGFloat(area.high - area.low + 1) * state.rowHeight)
    }

    /// The finest grid step worth drawing at this zoom: at least 10 pt apart.
    static func drawnStep(_ state: RollState) -> Int {
        let song = state.song
        var step = state.grid.ticks(in: song) ?? song.ticksPerBeat
        while x(step, state) < 10, step < song.ticksPerBar { step *= 2 }
        return max(step, 1)
    }
}

/// Finds the notes in a stretch of time without looking at all of them. Notes are in order of their start.
struct NoteFinder {
    private var revision: Int?
    private var trackID: Track.ID?
    private var count = 0
    private var longest = 0
    private var isSorted = false

    /// The positions of the notes that may touch `ticks`: none that do are left out.
    mutating func positions(in ticks: ClosedRange<Int>, of track: Track, revision: Int) -> Range<Int> {
        let notes = track.notes
        if self.revision != revision || trackID != track.id || count != notes.count {
            (self.revision, trackID, count, longest, isSorted) = (revision, track.id, notes.count, 0, true)
            var last = 0
            for note in notes {
                longest = max(longest, note.duration)
                if note.start < last { isSorted = false }
                last = note.start
            }
        }
        guard isSorted else { return notes.indices }
        let first = Self.position(ofStart: ticks.lowerBound - longest, in: notes)
        return first..<max(first, Self.position(ofStart: ticks.upperBound + 1, in: notes))
    }

    /// The first note that starts at `tick` or later.
    private static func position(ofStart tick: Int, in notes: [Note]) -> Int {
        var low = 0, high = notes.count
        while low < high {
            let middle = (low + high) / 2
            if notes[middle].start < tick { low = middle + 1 } else { high = middle }
        }
        return low
    }
}

// MARK: - Container

/// The piano roll: ruler on top, keys on the left, the scrolling note grid, and the velocity lane below.
final class PianoRollView: NSView {
    weak var model: AppModel? { didSet { grid.model = model; keys.model = model; velocityLane.model = model; ruler.model = model; popover.model = model } }

    let ruler = RulerView()
    let keys = KeysView()
    let grid = NoteGridView()
    let velocityLane = VelocityLaneView()
    let scrollView = NSScrollView()
    let playhead = PlayheadView()
    let popover = RollPopover()
    private(set) var state: RollState?
    private var lastSongIdentity: [Track.ID] = []
    private var finders: [Track.ID: NoteFinder] = [:]
    /// The song came before the view had a size, so scrolling to its notes waits for the layout.
    private var scrollsAfterLayout = false

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        scrollView.documentView = grid
        scrollView.hasHorizontalScroller = true
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.horizontalScrollElasticity = .allowed
        scrollView.verticalScrollElasticity = .allowed
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification,
                                               object: scrollView.contentView)
        for view in [ruler, keys, scrollView, velocityLane] as [NSView] {
            // Views don't clip by default any more; each region draws only inside itself.
            view.clipsToBounds = true
            addSubview(view)
        }
        addSubview(playhead)
        clipsToBounds = true
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Piano roll")
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let w = bounds.width, h = bounds.height
        let gridHeight = max(0, h - RollMetrics.rulerHeight - RollMetrics.velocityHeight)
        ruler.frame = NSRect(x: RollMetrics.keysWidth, y: 0, width: w - RollMetrics.keysWidth, height: RollMetrics.rulerHeight)
        keys.frame = NSRect(x: 0, y: RollMetrics.rulerHeight, width: RollMetrics.keysWidth, height: gridHeight)
        scrollView.frame = NSRect(x: RollMetrics.keysWidth, y: RollMetrics.rulerHeight, width: w - RollMetrics.keysWidth, height: gridHeight)
        velocityLane.frame = NSRect(x: RollMetrics.keysWidth, y: h - RollMetrics.velocityHeight, width: w - RollMetrics.keysWidth,
                                    height: RollMetrics.velocityHeight)
        resizeDocument()
        scrolled()
        if scrollsAfterLayout, scrollView.contentSize.height > 0 {
            scrollsAfterLayout = false
            scrollToContent()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        Palette.gridRow.setFill()
        bounds.fill()
        // The corners left of the ruler and of the velocity lane belong to the frame around the keys.
        let corner = NSRect(x: 0, y: 0, width: RollMetrics.keysWidth, height: RollMetrics.rulerHeight)
        Palette.ruler.setFill()
        corner.fill()
        let label = NSRect(x: 0, y: bounds.height - RollMetrics.velocityHeight, width: RollMetrics.keysWidth, height: RollMetrics.velocityHeight)
        Palette.ruler.setFill()
        label.fill()
        Palette.edge.setFill()
        NSRect(x: 0, y: RollMetrics.rulerHeight - 1, width: bounds.width, height: 1).fill()
        NSRect(x: 0, y: label.minY, width: bounds.width, height: 1).fill()
        NSRect(x: RollMetrics.keysWidth - 1, y: 0, width: 1, height: bounds.height).fill()
        drawVelocityLabel()
    }

    private func drawVelocityLabel() {
        // The velocity lane's label sits in the keys column.
        let label = NSAttributedString(string: "Velocity", attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium), .foregroundColor: NSColor.secondaryLabelColor])
        let size = label.size()
        label.draw(at: NSPoint(x: (RollMetrics.keysWidth - size.width) / 2,
                               y: bounds.height - RollMetrics.velocityHeight / 2 - size.height / 2))
    }

    func apply(_ newState: RollState) {
        let old = state
        state = newState
        for view in [ruler, keys, grid, velocityLane] as [RollPart] { view.state = newState }

        let identity = newState.song.tracks.map(\.id)
        let isNewSong = old == nil || (old!.revision != newState.revision && Set(identity).isDisjoint(with: lastSongIdentity))
        lastSongIdentity = identity
        if old?.revision != newState.revision { finders = finders.filter { identity.contains($0.key) } }

        if old?.zoom != newState.zoom || old?.length != newState.length || old?.song.ticksPerQuarter != newState.song.ticksPerQuarter {
            let anchor = old.map { visibleCenterTick($0) }
            resizeDocument()
            if let anchor, old?.zoom != newState.zoom { center(onTick: anchor) }
        }
        if let old, old.rowHeight != newState.rowHeight {
            // The pitch in the middle stays in the middle.
            let visible = scrollView.contentView.bounds
            let middle = visible.midY / old.rowHeight
            resizeDocument()
            scroll(to: NSPoint(x: scrollView.contentView.bounds.origin.x, y: middle * newState.rowHeight - visible.height / 2))
            keys.needsDisplay = true
        }
        if isNewSong {
            scrollsAfterLayout = scrollView.contentSize.height <= 0
            scrollToContent()
        } else if old?.selectedTrackIndex != newState.selectedTrackIndex {
            revealSelectedTrack()
        }

        let drawingChanged = old == nil || old!.revision != newState.revision || old!.selectedNotes != newState.selectedNotes
            || old!.selectedTrackIndex != newState.selectedTrackIndex || old!.grid != newState.grid
            || old!.zoom != newState.zoom || old!.recordedNotes != newState.recordedNotes
            || old!.showsOtherTracks != newState.showsOtherTracks || old!.rowHeight != newState.rowHeight
            || old!.selectedCommentID != newState.selectedCommentID || old!.draft?.id != newState.draft?.id
            || old!.showsDoneComments != newState.showsDoneComments || old!.timeSelection != newState.timeSelection
            || old!.editingRange != newState.editingRange
        if drawingChanged {
            grid.needsDisplay = true
            velocityLane.needsDisplay = true
            ruler.needsDisplay = true
        }
        if let old, let reveal = newState.reveal, old.reveal != reveal { show(reveal.area) }
        if old?.isPenOn != newState.isPenOn || old?.penShape != newState.penShape || old?.isPlacingComment != newState.isPlacingComment
            || old?.revision != newState.revision || old?.selectedTrackIndex != newState.selectedTrackIndex { grid.clearPenPreview() }
        if old?.isPlacingComment != newState.isPlacingComment { window?.invalidateCursorRects(for: grid) }
        popover.update(newState, in: self)
        if old?.heldPitches != newState.heldPitches { keys.needsDisplay = true }
        keys.playing = newState.isPlaying
            ? newState.song.soundingPitches(at: newState.playhead, preferring: newState.selectedTrackIndex) { track in
                finders[track.id, default: NoteFinder()]
                    .positions(in: newState.playhead...newState.playhead, of: track, revision: newState.revision)
            }
                .mapValues { Palette.color(of: newState.song.tracks[$0], at: $0) }
            : [:]
        if old?.playhead != newState.playhead || drawingChanged {
            updatePlayhead()
            if newState.isPlaying && newState.followPlayhead { follow(newState.playhead) }
        }
    }

    private func resizeDocument() {
        guard let state else { return }
        let width = max(RollMetrics.x(state.length, state), scrollView.contentSize.width)
        grid.setFrameSize(NSSize(width: width, height: RollMetrics.gridHeight(state)))
    }

    @objc private func scrolled() {
        let origin = scrollView.contentView.bounds.origin
        ruler.offsetX = origin.x
        velocityLane.offsetX = origin.x
        keys.offsetY = origin.y
        updatePlayhead()
    }

    /// Puts the playhead at its time, or hides it when that's scrolled out of view.
    private func updatePlayhead() {
        guard let state else { playhead.isHidden = true; return }
        let x = RollMetrics.x(state.playhead, state) - scrollView.contentView.bounds.origin.x
        playhead.isHidden = x < 0 || x > scrollView.frame.width
        playhead.frame = NSRect(x: RollMetrics.keysWidth + x - PlayheadView.width / 2, y: 0, width: PlayheadView.width, height: bounds.height)
    }

    private func visibleCenterTick(_ state: RollState) -> Int {
        let visible = scrollView.contentView.bounds
        return RollMetrics.tick(visible.midX, state)
    }

    private func center(onTick tick: Int) {
        guard let state else { return }
        let visible = scrollView.contentView.bounds
        let x = max(0, RollMetrics.x(tick, state) - visible.width / 2)
        scroll(to: NSPoint(x: x, y: visible.origin.y))
    }

    private func follow(_ tick: Int) {
        guard let state else { return }
        let visible = scrollView.contentView.bounds
        let x = RollMetrics.x(tick, state)
        if x > visible.maxX - 40 || x < visible.minX {
            scroll(to: NSPoint(x: max(0, x - visible.width * 0.1), y: visible.origin.y))
        }
    }

    /// Scrolls so the selected track's notes (or all notes, or middle C) are in view, from the start.
    func scrollToContent() {
        guard let state else { return }
        var pitches = (state.selectedTrack?.notes ?? []).map(\.pitch).sorted()
        if pitches.isEmpty { pitches = state.song.tracks.flatMap { $0.notes.map(\.pitch) }.sorted() }
        let middle = pitches.isEmpty ? 66 : pitches[pitches.count / 2]
        layoutSubtreeIfNeeded()
        let visible = scrollView.contentView.bounds
        let y = RollMetrics.y(middle, state) - visible.height / 2
        scroll(to: NSPoint(x: 0, y: y))
    }

    /// After choosing another track, scrolls up or down to its notes when none of them are in view.
    private func revealSelectedTrack() {
        guard let state, let track = state.selectedTrack, !track.notes.isEmpty else { return }
        let visible = scrollView.contentView.bounds
        guard !track.notes.contains(where: { RollMetrics.rect($0, state).intersects(visible) }) else { return }
        let pitches = track.notes.map(\.pitch).sorted()
        scroll(to: NSPoint(x: visible.origin.x, y: RollMetrics.y(pitches[pitches.count / 2], state) - visible.height / 2))
    }

    /// Scrolls an area to the middle unless it's in view already.
    private func show(_ area: NoteArea) {
        guard let state else { return }
        let rect = RollMetrics.rect(area, state), visible = scrollView.contentView.bounds
        guard !visible.insetBy(dx: 24, dy: 24).contains(rect) else { return }
        let x = rect.width > visible.width - 48 ? rect.minX - 24 : rect.midX - visible.width / 2
        scroll(to: NSPoint(x: x, y: rect.midY - visible.height / 2))
    }

    /// While dragging on the ruler, scrolls toward the side the pointer went past.
    func autoscrollHorizontally(by distance: CGFloat) {
        guard distance != 0 else { return }
        let origin = scrollView.contentView.bounds.origin
        scroll(to: NSPoint(x: origin.x + distance.clamped(to: -24...24), y: origin.y))
    }

    private func scroll(to point: NSPoint) {
        let maxY = max(0, grid.frame.height - scrollView.contentView.bounds.height)
        let maxX = max(0, grid.frame.width - scrollView.contentView.bounds.width)
        scrollView.contentView.scroll(to: NSPoint(x: point.x.clamped(to: 0...maxX), y: point.y.clamped(to: 0...maxY)))
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    override func magnify(with event: NSEvent) {
        guard let model else { return }
        model.zoom = (model.zoom * (1 + event.magnification)).clamped(to: AppModel.zoomRange)
    }
}

/// A region of the piano roll that draws from the shared state.
@MainActor
protocol RollPart: AnyObject {
    var state: RollState? { get set }
}

// MARK: - Note grid

final class NoteGridView: NSView, RollPart {
    weak var model: AppModel?
    var state: RollState?

    private var finder = NoteFinder()

    /// The track's notes that may be seen in `rect`, or all of them while a drag shows notes away from their place.
    private func notes(of track: Track, in rect: NSRect, state: RollState) -> ArraySlice<Note> {
        switch drag {
        case .move, .resize: return track.notes[...]
        default: break
        }
        // Short notes are drawn a little wider than they last, and outlined.
        let first = RollMetrics.tick(rect.minX - 6, state), last = RollMetrics.tick(rect.maxX + 6, state)
        return track.notes[finder.positions(in: first...max(first, last), of: track, revision: state.revision)]
    }

    private enum Drag {
        case move(anchor: Note, origin: NSPoint, copy: Bool, dt: Int, dp: Int)
        case resize(anchor: Note, origin: NSPoint, dt: Int)
        case marquee(origin: NSPoint, current: NSPoint, base: Set<Note.ID>)
        case comment(origin: NSPoint, current: NSPoint)
        case pen(pitch: Int, tick: Int, notes: [Note])
    }

    /// What a click would draw, faint under the pen.
    private var penPreview: [Note] = [] {
        didSet {
            guard let state, oldValue.map({ [$0.pitch, $0.start, $0.end] }) != penPreview.map({ [$0.pitch, $0.start, $0.end] }) else { return }
            for note in oldValue + penPreview { setNeedsDisplay(RollMetrics.rect(note, state).insetBy(dx: -2, dy: -2)) }
        }
    }
    /// Notes drawn by the last click, so a quick second click doesn't delete them.
    private var justDrawn: Set<Note.ID> = []

    func clearPenPreview() { penPreview = [] }
    private var drag: Drag?
    private var lastAuditioned: Int?
    private var hoveredComment: SongComment.ID? {
        didSet {
            guard hoveredComment != oldValue else { return }
            needsDisplay = true
            toolTip = state?.song.comments.first { $0.id == hoveredComment }?.text
        }
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        clipsToBounds = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        updateTrackingAreas()
        setAccessibilityElement(true)
        setAccessibilityRole(.layoutArea)
        setAccessibilityLabel("Notes")
        setAccessibilityHelp("Double-click to add a note. Drag notes to move them, drag their right edge to change length.")
    }

    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect, .cursorUpdate],
                                       owner: self))
        super.updateTrackingAreas()
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let state else { return }
        Palette.gridRow.setFill()
        dirtyRect.fill()

        // Rows: black-key rows a little darker, a line under every C and a fainter one under every F.
        let top = RollMetrics.pitch(dirtyRect.minY, state), bottom = RollMetrics.pitch(dirtyRect.maxY, state)
        for pitch in bottom...top {
            let y = RollMetrics.y(pitch, state)
            if NoteName.isBlack(pitch) {
                Palette.gridBlackRow.setFill()
                NSRect(x: dirtyRect.minX, y: y, width: dirtyRect.width, height: state.rowHeight).fill()
            }
            if pitch % 12 == 0 || pitch % 12 == 5 {
                (pitch % 12 == 0 ? Palette.gridOctave : Palette.gridStep).setFill()
                NSRect(x: dirtyRect.minX, y: y + state.rowHeight - 1, width: dirtyRect.width, height: 1).fill()
            }
        }

        let song = state.song
        // Stretches of time with a color, as a light tint.
        for range in song.coloredRanges(showing: state.selectedTrack?.id) {
            tint(range.start..<range.end, with: Palette.color(range.color).withAlphaComponent(0.14), in: dirtyRect, state: state)
        }
        if let selection = state.timeSelection {
            tint(selection, with: .controlAccentColor.withAlphaComponent(0.12), in: dirtyRect, state: state)
        }

        // Columns: bars, beats and grid steps.
        let step = RollMetrics.drawnStep(state)
        var tick = max(0, RollMetrics.tick(dirtyRect.minX, state) / step * step)
        let lastTick = RollMetrics.tick(dirtyRect.maxX, state) + step
        while tick <= lastTick {
            let x = RollMetrics.x(tick, state)
            (tick % song.ticksPerBar == 0 ? Palette.gridBar : tick % song.ticksPerBeat == 0 ? Palette.gridBeat : Palette.gridStep).setFill()
            NSRect(x: x.rounded(.down), y: dirtyRect.minY, width: 1, height: dirtyRect.height).fill()
            tick += step
        }

        // The other tracks you can hear, faint, under the selected one. Off unless chosen in the View menu.
        for (index, track) in song.tracks.enumerated()
        where state.showsOtherTracks && index != state.selectedTrackIndex && song.isAudible(track) {
            let color = Palette.color(of: track, at: index).withAlphaComponent(0.25)
            color.setFill()
            for note in track.notes {
                let rect = RollMetrics.rect(note, state)
                guard rect.intersects(dirtyRect) else { continue }
                NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2).fill()
            }
        }

        if let index = state.selectedTrackIndex {
            let track = song.tracks[index]
            let base = Palette.color(of: track, at: index)
            for note in notes(of: track, in: dirtyRect, state: state) {
                let isSelected = state.selectedNotes.contains(note.id)
                drawNote(previewed(note, selected: isSelected), color: note.color.map(Palette.color) ?? base, selected: isSelected, in: dirtyRect, state: state)
            }
            if case .move(_, _, true, let dt, let dp)? = drag, dt != 0 || dp != 0 {
                // Option-drag: the originals stay put.
                for note in track.notes where state.selectedNotes.contains(note.id) {
                    drawNote(note, color: note.color.map(Palette.color) ?? base, selected: false, in: dirtyRect, state: state)
                }
            }
            for note in penPreview { drawNote(note, color: base.withAlphaComponent(0.4), selected: false, in: dirtyRect, state: state) }
            if case .pen(_, _, let notes)? = drag {
                for note in notes { drawNote(note, color: base, selected: true, in: dirtyRect, state: state) }
            }
            for note in state.recordedNotes {
                drawNote(note, color: base, selected: false, recorded: true, in: dirtyRect, state: state)
            }
        }

        drawComments(in: dirtyRect, state: state)

        if let (origin, current) = box {
            let rect = NSRect(from: origin, to: current)
            NSColor.controlAccentColor.withAlphaComponent(0.12).setFill()
            rect.fill()
            NSColor.controlAccentColor.withAlphaComponent(0.7).setStroke()
            let path = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
            path.lineWidth = 1
            path.stroke()
        }
    }

    /// The box being dragged, to select notes or to place a comment.
    private var box: (NSPoint, NSPoint)? {
        switch drag {
        case .marquee(let origin, let current, _), .comment(let origin, let current): (origin, current)
        default: nil
        }
    }

    private func tint(_ range: Range<Int>, with color: NSColor, in dirtyRect: NSRect, state: RollState) {
        let x = RollMetrics.x(range.lowerBound, state)
        color.setFill()
        NSRect(x: x, y: 0, width: RollMetrics.x(range.upperBound, state) - x, height: bounds.height).intersection(dirtyRect).fill(using: .sourceOver)
    }

    // MARK: Comments

    private static let pinSize = NSSize(width: 20, height: 18)

    /// The comments on the selected track that have a place, each with its pin. Pins above the same spot sit side by side.
    static func pins(_ state: RollState) -> [(comment: SongComment, rect: NSRect)] {
        var pins: [(comment: SongComment, rect: NSRect)] = []
        for comment in state.song.comments where comment.trackID != nil && comment.trackID == state.selectedTrack?.id {
            guard let area = comment.area, !comment.isDone || state.showsDoneComments || comment.id == state.selectedCommentID else { continue }
            let box = RollMetrics.rect(area, state)
            var rect = NSRect(origin: NSPoint(x: box.minX, y: max(1, box.minY - pinSize.height - 3)), size: pinSize)
            while let other = pins.first(where: { $0.rect.intersects(rect) }) { rect.origin.x = other.rect.maxX + 2 }
            pins.append((comment, rect))
        }
        return pins
    }

    private func drawComments(in dirtyRect: NSRect, state: RollState) {
        let active = [hoveredComment, state.selectedCommentID, state.draft?.id]
        var areas = state.song.comments.filter { active.contains($0.id) && $0.trackID == state.selectedTrack?.id }.compactMap(\.area)
        if let draft = state.draft, draft.isNew, let area = draft.comment.area { areas.append(area) }
        for area in areas {
            let path = NSBezierPath(roundedRect: RollMetrics.rect(area, state).insetBy(dx: -2.5, dy: -1.5), xRadius: 5, yRadius: 5)
            NSColor.controlAccentColor.withAlphaComponent(0.08).setFill()
            path.fill()
            NSColor.controlAccentColor.setStroke()
            path.lineWidth = 1.5
            path.stroke()
        }
        for (comment, rect) in Self.pins(state) where rect.insetBy(dx: -3, dy: -3).intersects(dirtyRect) {
            drawPin(in: rect, isActive: active.contains(comment.id), isDone: comment.isDone)
        }
    }

    /// A small speech bubble. Done ones are gray.
    private func drawPin(in rect: NSRect, isActive: Bool, isDone: Bool) {
        let body = NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height - 4)
        let path = NSBezierPath(roundedRect: body, xRadius: 5, yRadius: 5)
        let tail = NSBezierPath()
        tail.move(to: NSPoint(x: body.minX + 4, y: body.maxY - 1))
        tail.line(to: NSPoint(x: body.minX + 4, y: rect.maxY))
        tail.line(to: NSPoint(x: body.minX + 10, y: body.maxY - 1))
        tail.close()
        path.append(tail)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(white: 0, alpha: 0.3)
        shadow.shadowBlurRadius = 2
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.set()
        (isDone ? NSColor.systemGray : .controlAccentColor).setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
        if isActive {
            NSColor.labelColor.setStroke()
            path.lineWidth = 1
            NSBezierPath(roundedRect: body.insetBy(dx: 0.5, dy: 0.5), xRadius: 4.5, yRadius: 4.5).stroke()
        }
        // White, or dark on a light accent color such as yellow.
        (isDone ? NSColor.white : .alternateSelectedControlTextColor).setFill()
        for (line, width) in [CGFloat(11), 7].enumerated() {
            NSBezierPath(roundedRect: NSRect(x: body.minX + 4.5, y: body.minY + 4 + CGFloat(line) * 3.5, width: width, height: 1.5),
                         xRadius: 0.75, yRadius: 0.75).fill()
        }
    }

    private func comment(at point: NSPoint) -> SongComment? {
        state.flatMap { Self.pins($0).last { $0.rect.insetBy(dx: -2, dy: -2).contains(point) }?.comment }
    }

    /// The box as times and pitches. A click without a drag makes one the size of a beat.
    private func area(from a: NSPoint, to b: NSPoint, state: RollState) -> NoteArea {
        let rect = NSRect(from: a, to: b)
        let start = RollMetrics.tick(max(0, rect.minX), state)
        return NoteArea(start: start, end: rect.width < 4 ? start + state.song.ticksPerBeat : RollMetrics.tick(rect.maxX, state),
                        low: RollMetrics.pitch(rect.maxY, state), high: RollMetrics.pitch(rect.minY, state))
    }

    // MARK: Notes

    private func drawNote(_ note: Note, color: NSColor, selected: Bool, recorded: Bool = false, in dirtyRect: NSRect,
                          state: RollState) {
        let rect = RollMetrics.rect(note, state)
        guard rect.intersects(dirtyRect) else { return }
        // A little shorter than its time, so repeated notes don't run together.
        let block = NSRect(x: rect.minX, y: rect.minY, width: max(2, rect.width - 1), height: rect.height)
        let fill = selected ? color.blended(withFraction: 0.12, of: .white) ?? color : color
        fill.setFill()
        NSBezierPath(roundedRect: block, xRadius: 2, yRadius: 2).fill()
        // Short rows only have room for the color.
        let isShort = rect.height < 8
        if selected || recorded {
            let inset: CGFloat = isShort ? -0.5 : 0.5
            let outline = NSBezierPath(roundedRect: block.insetBy(dx: inset, dy: inset), xRadius: 1.5, yRadius: 1.5)
            (selected ? NSColor.white : .systemRed).setStroke()
            outline.lineWidth = isShort ? 1 : 1.5
            outline.stroke()
        }
        guard !isShort else { return }
        let textEnd = drawName(of: note, in: rect, state: state)
        drawVelocityLine(note.velocity, color: fill, from: textEnd, in: rect)
    }

    /// The note's name at its left end, where there's room. Returns where it ends.
    private func drawName(of note: Note, in rect: NSRect, state: RollState) -> CGFloat {
        // Short rows have no room for the name.
        guard rect.width > 30, rect.height >= 11 else { return rect.minX }
        let label = NSAttributedString(string: NoteName.name(for: note.pitch, preferFlats: state.song.key.prefersFlats),
                                       attributes: [.font: NSFont.systemFont(ofSize: 9, weight: .bold), .foregroundColor: Palette.noteLabel])
        let size = label.size()
        label.draw(at: NSPoint(x: rect.minX + 4, y: rect.midY - size.height / 2))
        return rect.minX + 4 + size.width
    }

    /// How hard the note is played: the line fills the room in the note at full velocity.
    private func drawVelocityLine(_ velocity: Int, color: NSColor, from start: CGFloat, in rect: NSRect) {
        let room = rect.maxX - 4 - (start + 4)
        guard room > 3, rect.height >= 5 else { return }
        let line = NSRect(x: start + 4, y: rect.midY - 0.75, width: max(2, room * CGFloat(velocity) / 127), height: 1.5)
        Palette.light(color).setFill()
        line.fill()
    }

    /// A selected note as it would be after the drag in progress.
    private func previewed(_ note: Note, selected: Bool) -> Note {
        guard selected, let drag else { return note }
        var note = note
        switch drag {
        case .move(_, _, false, let dt, let dp):
            note.start = max(0, note.start + dt)
            note.pitch = (note.pitch + dp).clamped(to: 0...127)
        case .resize(_, _, let dt):
            note.duration = max(1, note.duration + dt)
        case .move(_, _, true, let dt, let dp):
            note.start = max(0, note.start + dt)
            note.pitch = (note.pitch + dp).clamped(to: 0...127)
        case .marquee, .comment, .pen:
            break
        }
        return note
    }

    // MARK: Hit testing

    private func note(at point: NSPoint) -> Note? {
        guard let state, let track = state.selectedTrack else { return nil }
        let near = notes(of: track, in: NSRect(x: point.x, y: point.y, width: 0, height: 0), state: state)
        return near.last { RollMetrics.rect($0, state).insetBy(dx: 0, dy: -1).contains(point) }
    }

    private func isOnResizeHandle(_ note: Note, _ point: NSPoint) -> Bool {
        guard let state else { return false }
        let rect = RollMetrics.rect(note, state)
        return rect.width > RollMetrics.resizeHandle * 2 && point.x >= rect.maxX - RollMetrics.resizeHandle
    }

    override func cursorUpdate(with event: NSEvent) { updateCursor(event) }
    override func mouseMoved(with event: NSEvent) { updateCursor(event) }
    override func mouseExited(with event: NSEvent) {
        hoveredComment = nil
        penPreview = []
    }

    private func updateCursor(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let pin = comment(at: point)
        hoveredComment = pin?.id
        defer { updatePenPreview(at: point, isOverPin: pin != nil, shift: event.modifierFlags.contains(.shift)) }
        if state?.isPlacingComment == true {
            NSCursor.crosshair.set()
        } else if pin != nil {
            NSCursor.pointingHand.set()
        } else if let note = note(at: point) {
            (isOnResizeHandle(note, point) ? NSCursor.columnResize : NSCursor.openHand).set()
        } else if state?.isPenOn == true, state?.selectedTrack != nil, !event.modifierFlags.contains(.shift) {
            NSCursor.pencil.set()
        } else {
            NSCursor.arrow.set()
        }
    }

    private func updatePenPreview(at point: NSPoint, isOverPin: Bool, shift: Bool) {
        guard let model, let state, state.isPenOn, !state.isPlacingComment, !isOverPin, !shift, note(at: point) == nil else {
            penPreview = []
            return
        }
        penPreview = model.penNotes(pitch: RollMetrics.pitch(point.y, state), at: RollMetrics.tick(point.x, state))
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        guard let model, let state, state.selectedTrack != nil else { return }
        let point = convert(event.locationInWindow, from: nil)
        let shift = event.modifierFlags.contains(.shift)

        if state.isPlacingComment {
            drag = .comment(origin: point, current: point)
            return
        }
        if let comment = comment(at: point) {
            model.edit(comment)
            return
        }
        if event.clickCount == 1 { justDrawn = [] }
        if let note = note(at: point) {
            if event.clickCount == 2, !justDrawn.contains(note.id) {
                model.deleteNotes([note.id])
                return
            }
            if shift {
                if state.selectedNotes.contains(note.id) { model.selectedNotes.remove(note.id) } else { model.selectedNotes.insert(note.id) }
                return
            }
            if !state.selectedNotes.contains(note.id) { model.selectedNotes = [note.id] }
            model.audition(note.pitch)
            lastAuditioned = note.pitch
            if isOnResizeHandle(note, point) {
                drag = .resize(anchor: note, origin: point, dt: 0)
            } else {
                drag = .move(anchor: note, origin: point, copy: event.modifierFlags.contains(.option), dt: 0, dp: 0)
                NSCursor.closedHand.set()
            }
            return
        }

        if state.isPenOn, !shift {
            let pitch = RollMetrics.pitch(point.y, state), tick = RollMetrics.tick(point.x, state)
            let notes = model.penNotes(pitch: pitch, at: tick)
            penPreview = []
            model.deselectAll()
            for note in notes { model.audition(note.pitch) }
            drag = .pen(pitch: pitch, tick: tick, notes: notes)
            needsDisplay = true
            return
        }
        if event.clickCount == 2 {
            model.addNote(pitch: RollMetrics.pitch(point.y, state), at: RollMetrics.tick(point.x, state))
            return
        }
        let base = shift ? state.selectedNotes : []
        if !shift { model.deselectAll() }
        drag = .marquee(origin: point, current: point, base: base)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let state, let drag, let model else { return }
        let point = convert(event.locationInWindow, from: nil)
        autoscroll(with: event)
        let song = state.song
        switch drag {
        case .move(let anchor, let origin, let copy, _, _):
            let rawStart = anchor.start + RollMetrics.tick(point.x - origin.x, state)
            let dt = song.snap(rawStart, to: state.grid) - anchor.start
            let dp = Int(((origin.y - point.y) / state.rowHeight).rounded())
            self.drag = .move(anchor: anchor, origin: origin, copy: copy, dt: dt, dp: dp)
            let pitch = (anchor.pitch + dp).clamped(to: 0...127)
            if pitch != lastAuditioned { lastAuditioned = pitch; model.audition(pitch) }
        case .resize(let anchor, let origin, _):
            let rawEnd = anchor.end + RollMetrics.tick(point.x - origin.x, state)
            let minimum = state.grid.ticks(in: song) ?? max(1, song.ticksPerQuarter / 16)
            let end = max(song.snap(rawEnd, to: state.grid), anchor.start + minimum)
            self.drag = .resize(anchor: anchor, origin: origin, dt: end - anchor.end)
        case .marquee(let origin, _, let base):
            self.drag = .marquee(origin: origin, current: point, base: base)
            let rect = NSRect(from: origin, to: point)
            let hits = Set(state.selectedTrack?.notes.filter { RollMetrics.rect($0, state).intersects(rect) }.map(\.id) ?? [])
            model.selectedNotes = base.union(hits)
        case .pen(let pitch, let tick, _):
            self.drag = .pen(pitch: pitch, tick: tick, notes: model.penNotes(pitch: pitch, at: tick, draggedTo: RollMetrics.tick(point.x, state)))
        case .comment(let origin, _):
            self.drag = .comment(origin: origin, current: point)
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer { drag = nil; needsDisplay = true; lastAuditioned = nil }
        guard let model, let drag else { return }
        switch drag {
        case .move(_, _, let copy, let dt, let dp):
            model.moveNotes(model.selectedNotes, byTicks: dt, semitones: dp, copying: copy && (dt != 0 || dp != 0))
        case .resize(_, _, let dt):
            model.resizeNotes(model.selectedNotes, byTicks: dt)
        case .marquee:
            break
        case .pen(_, _, let notes):
            model.addPenNotes(notes)
            justDrawn = Set(notes.map(\.id))
        case .comment(let origin, let current):
            guard let state else { break }
            let isClick = hypot(current.x - origin.x, current.y - origin.y) < 4
            if isClick, let note = note(at: origin) {
                model.beginComment(onNotes: state.selectedNotes.contains(note.id) ? state.selectedNotes : [note.id])
            } else {
                model.beginComment(on: area(from: origin, to: current, state: state))
            }
        }
        updateCursor(event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let model, let state, state.selectedTrack != nil else { return nil }
        let point = convert(event.locationInWindow, from: nil)
        if let note = note(at: point), !state.selectedNotes.contains(note.id) { model.selectedNotes = [note.id] }
        let menu = NSMenu()
        let hasSelection = !model.selectedNotes.isEmpty
        menu.addItem(item("Cut", #selector(cut(_:)), enabled: hasSelection))
        menu.addItem(item("Copy", #selector(copy(_:)), enabled: hasSelection))
        menu.addItem(item("Paste at Playhead", #selector(paste(_:)), enabled: model.hasClipboard))
        menu.addItem(item("Duplicate", #selector(duplicate(_:)), enabled: hasSelection))
        menu.addItem(item("Delete", #selector(delete(_:)), enabled: hasSelection))
        menu.addItem(.separator())
        menu.addItem(item("Transpose Up an Octave", #selector(octaveUp(_:)), enabled: hasSelection))
        menu.addItem(item("Transpose Down an Octave", #selector(octaveDown(_:)), enabled: hasSelection))
        menu.addItem(item("Quantize", #selector(quantize(_:)), enabled: true))
        for direction in [SpeedChange.Direction.slower, .faster] {
            let speed = NSMenuItem(title: direction.title, action: nil, keyEquivalent: "")
            speed.submenu = speedMenu(direction)
            speed.isEnabled = hasSelection
            menu.addItem(speed)
        }
        menu.addItem(.separator())
        let colors = NSMenuItem(title: "Color", action: nil, keyEquivalent: "")
        colors.submenu = colorMenu()
        colors.isEnabled = hasSelection
        menu.addItem(colors)
        menu.addItem(item("Add Comment…", #selector(addComment(_:)), enabled: true))
        menu.addItem(.separator())
        menu.addItem(item("Select All", #selector(selectAll(_:)), enabled: true))
        return menu
    }

    private func item(_ title: String, _ action: Selector, enabled: Bool) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: enabled ? action : nil, keyEquivalent: "")
        item.target = self
        item.isEnabled = enabled
        return item
    }

    private func speedMenu(_ direction: SpeedChange.Direction) -> NSMenu {
        let menu = NSMenu()
        for percent in SpeedChange.presets {
            let item = item("\(percent.formatted())%", #selector(chooseSpeed(_:)), enabled: true)
            item.representedObject = SpeedChange(direction, percent: percent)
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let custom = item("Custom…", #selector(chooseCustomSpeed(_:)), enabled: true)
        custom.representedObject = direction
        menu.addItem(custom)
        return menu
    }

    @objc private func chooseSpeed(_ sender: NSMenuItem) { (sender.representedObject as? SpeedChange).map { model?.changeSpeed($0) } }
    @objc private func chooseCustomSpeed(_ sender: NSMenuItem) {
        model?.speedPrompt = (sender.representedObject as? SpeedChange.Direction).map(SpeedPrompt.init)
    }

    private func colorMenu() -> NSMenu {
        let menu = NSMenu()
        let own = item("Track Color", #selector(chooseColor(_:)), enabled: true)
        own.state = model?.selectedNoteColor == nil ? .on : .off
        menu.addItem(own)
        menu.addItem(.separator())
        for color in TrackColor.allCases {
            let item = item(color.name, #selector(chooseColor(_:)), enabled: true)
            item.image = Palette.swatch(color)
            if #available(macOS 27, *) { item.preferredImageVisibility = .visible }     // Menus leave icons out by default
            item.representedObject = color.rawValue
            item.state = model?.selectedNoteColor == color ? .on : .off
            menu.addItem(item)
        }
        return menu
    }

    @objc private func chooseColor(_ sender: NSMenuItem) {
        model?.setNoteColor((sender.representedObject as? String).flatMap(TrackColor.init))
    }
    @objc private func addComment(_ sender: Any?) { model?.addCommentAtSelection() }
    @objc func cut(_ sender: Any?) { model?.cutSelection() }
    @objc func copy(_ sender: Any?) { model?.copySelection() }
    @objc func paste(_ sender: Any?) { model?.paste() }
    @objc func duplicate(_ sender: Any?) { model?.duplicateSelection() }
    @objc func delete(_ sender: Any?) { model?.deleteSelectedNotes() }
    @objc override func selectAll(_ sender: Any?) { model?.selectAll() }
    @objc private func octaveUp(_ sender: Any?) { model?.transposeSelection(12) }
    @objc private func octaveDown(_ sender: Any?) { model?.transposeSelection(-12) }
    @objc private func quantize(_ sender: Any?) { model?.quantizeSelection() }

    // MARK: Keyboard

    override func keyDown(with event: NSEvent) {
        guard let model else { return super.keyDown(with: event) }
        let shift = event.modifierFlags.contains(.shift)
        switch event.keyCode {
        case 51, 117:                                                    // Delete, Forward Delete
            if let range = model.editingRange?.range { model.deleteTime(range) } else { model.deleteSelectedNotes() }
        case 126: model.transposeSelectionIfAny(shift ? 12 : 1)         // Up
        case 125: model.transposeSelectionIfAny(shift ? -12 : -1)       // Down
        case 123: model.nudgeSelection(steps: -1)                       // Left
        case 124: model.nudgeSelection(steps: 1)                        // Right
        case 53:                                                         // Escape
            if model.isPlacingComment { model.isPlacingComment = false } else { model.deselectAll() }
        default: super.keyDown(with: event)
        }
    }
}

extension AppModel {
    /// Arrow keys move only selected notes.
    func transposeSelectionIfAny(_ semitones: Int) {
        guard !selectedNotes.isEmpty else { return }
        transposeSelection(semitones)
    }
}

// MARK: - Ruler

final class RulerView: NSView, RollPart {
    weak var model: AppModel?
    var state: RollState?
    var offsetX: CGFloat = 0 { didSet { if offsetX != oldValue { needsDisplay = true } } }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.ruler)
        setAccessibilityLabel("Bars. Click to move the playhead, drag to color a stretch of time.")
    }

    /// The colored stretches in words: "Bars 1–2 Green, Bar 4 Purple".
    override func accessibilityValue() -> Any? {
        guard let state else { return nil }
        return state.song.coloredRanges(showing: state.selectedTrack?.id).sorted { $0.start < $1.start }
            .map { "\(state.song.barsText($0.start..<$0.end)) \($0.color.name)" }.formatted(.list(type: .and, width: .narrow))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        guard let state else { return }
        Palette.ruler.setFill()
        bounds.fill()
        let song = state.song
        for range in song.coloredRanges(showing: state.selectedTrack?.id) {
            drawStrip(range.start..<range.end, color: Palette.color(range.color), state: state)
        }
        if let selection = state.timeSelection { drawStrip(selection, color: .controlAccentColor, state: state) }
        // Label every bar, or every 2nd/4th… when bars are narrow.
        var barStep = 1
        while RollMetrics.x(song.ticksPerBar * barStep, state) < 36 { barStep *= 2 }
        let firstBar = max(0, RollMetrics.tick(offsetX, state) / song.ticksPerBar)
        let lastBar = RollMetrics.tick(offsetX + bounds.width, state) / song.ticksPerBar + 1
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold),
                                                         .foregroundColor: Palette.rulerText]
        for bar in firstBar...max(firstBar, lastBar) {
            let x = RollMetrics.x(bar * song.ticksPerBar, state) - offsetX
            let isLabelled = bar % barStep == 0
            NSColor(white: 1, alpha: isLabelled ? 0.5 : 0.25).setFill()
            NSRect(x: x.rounded(.down), y: isLabelled ? 3 : 16, width: 1, height: bounds.height).fill()
            if isLabelled {
                NSAttributedString(string: "\(bar + 1)", attributes: attributes).draw(at: NSPoint(x: x + 9, y: 4))
            }
            // Beat ticks.
            if RollMetrics.x(song.ticksPerBeat, state) >= 8 {
                for beat in 1..<song.timeSignature.beats {
                    let bx = RollMetrics.x(bar * song.ticksPerBar + beat * song.ticksPerBeat, state) - offsetX
                    NSColor(white: 1, alpha: 0.28).setFill()
                    NSRect(x: bx.rounded(.down), y: bounds.height - 7, width: 1, height: 6).fill()
                }
            }
        }
        Palette.edge.setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }

    private func drawStrip(_ range: Range<Int>, color: NSColor, state: RollState) {
        let x = RollMetrics.x(range.lowerBound, state) - offsetX
        let strip = NSRect(x: x, y: 0, width: RollMetrics.x(range.upperBound, state) - offsetX - x, height: bounds.height).intersection(bounds)
        // Deep enough that the bar numbers stay readable on every color.
        (color.blended(withFraction: 0.55, of: .black) ?? color).setFill()
        strip.fill()
        color.setFill()
        NSRect(x: strip.minX, y: 0, width: strip.width, height: 3).fill()
    }

    private enum Press { case playhead, range(origin: CGFloat, isDragging: Bool) }
    private var press: Press?

    private func tick(of event: NSEvent, in state: RollState) -> Int {
        RollMetrics.tick(max(0, convert(event.locationInWindow, from: nil).x + offsetX), state)
    }

    /// The times between two positions, out to whole grid steps (beats when the grid is off).
    static func range(from a: CGFloat, to b: CGFloat, state: RollState) -> Range<Int> {
        let step = state.grid.ticks(in: state.song) ?? state.song.ticksPerBeat
        let start = max(0, RollMetrics.tick(min(a, b), state)) / step * step
        let end = (max(0, RollMetrics.tick(max(a, b), state)) + step - 1) / step * step
        return start..<max(end, start + step)
    }

    /// Dragging the playhead moves it. Dragging elsewhere selects a stretch of time to color; a click moves the playhead.
    override func mouseDown(with event: NSEvent) {
        guard let state else { return }
        let x = convert(event.locationInWindow, from: nil).x + offsetX
        if abs(x - RollMetrics.x(state.playhead, state)) <= 8 {
            press = .playhead
        } else if event.clickCount == 2, let range = colored(at: tick(of: event, in: state)) {
            model?.edit(range)
        } else {
            press = .range(origin: x, isDragging: false)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let state else { return }
        let position = convert(event.locationInWindow, from: nil).x
        (superview as? PianoRollView)?.autoscrollHorizontally(by: position < 0 ? position : max(0, position - bounds.width))
        switch press {
        case .playhead: seek(event)
        case .range(let origin, let isDragging):
            let x = convert(event.locationInWindow, from: nil).x + offsetX
            guard isDragging || abs(x - origin) > 4 else { return }
            press = .range(origin: origin, isDragging: true)
            model?.timeSelection = Self.range(from: origin, to: x, state: state)
        case nil: break
        }
    }

    override func mouseUp(with event: NSEvent) {
        defer { press = nil }
        guard case .range(_, let isDragging) = press else { return }
        if isDragging, let selection = model?.timeSelection { model?.beginColoring(selection) } else { seek(event) }
    }

    private func colored(at tick: Int) -> ColoredRange? {
        state.flatMap { state in state.song.coloredRanges(showing: state.selectedTrack?.id).last { $0.start <= tick && tick < $0.end } }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let state else { return nil }
        let tick = tick(of: event, in: state)
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector, _ value: Any) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = value
            menu.addItem(item)
        }
        if let range = colored(at: tick) {
            add("Change Color…", #selector(editColor(_:)), range)
            add("Remove Color", #selector(removeColor(_:)), range)
        } else {
            let bar = tick / state.song.ticksPerBar
            add("Color Bar \(bar + 1)…", #selector(colorBar(_:)), bar)
        }
        let bar = tick / state.song.ticksPerBar, length = state.song.ticksPerBar
        let time = colored(at: tick).map { $0.start..<$0.end } ?? (bar * length)..<((bar + 1) * length)
        if model?.canDeleteTime(time) == true {
            menu.addItem(.separator())
            add("Delete \(state.song.barsText(time)) from “\(model?.selectedTrackName ?? "")”", #selector(deleteTime(_:)), time)
        }
        return menu
    }

    @objc private func editColor(_ sender: NSMenuItem) { (sender.representedObject as? ColoredRange).map { model?.edit($0) } }
    @objc private func removeColor(_ sender: NSMenuItem) { (sender.representedObject as? ColoredRange).map { model?.removeRange($0.id) } }
    @objc private func deleteTime(_ sender: NSMenuItem) { (sender.representedObject as? Range<Int>).map { model?.deleteTime($0) } }
    @objc private func colorBar(_ sender: NSMenuItem) {
        guard let state, let bar = sender.representedObject as? Int else { return }
        model?.beginColoring(bar * state.song.ticksPerBar..<(bar + 1) * state.song.ticksPerBar)
    }

    private func seek(_ event: NSEvent) {
        guard let state, let model else { return }
        let x = convert(event.locationInWindow, from: nil).x + offsetX
        let tick = state.song.snap(RollMetrics.tick(x, state), to: state.grid == .off ? .off : state.grid)
        model.seek(to: max(0, tick))
    }
}

// MARK: - Keys

final class KeysView: NSView, RollPart {
    weak var model: AppModel?
    var state: RollState?
    var offsetY: CGFloat = 0 { didSet { if offsetY != oldValue { needsDisplay = true } } }
    private var pressed: Int?
    /// The pitches the song is playing now, in the color of their track.
    var playing: [Int: NSColor] = [:] { didSet { if playing != oldValue { needsDisplay = true } } }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Piano keys. Click to hear a note.")
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        Palette.edge.setFill()
        bounds.fill()
        guard let state else { return }
        let top = min(127, RollMetrics.pitch(offsetY, state) + 1), bottom = max(0, RollMetrics.pitch(offsetY + bounds.height, state) - 1)
        for pitch in bottom...top where !NoteName.isBlack(pitch) { drawWhiteKey(pitch, color: color(of: pitch, state), state: state) }
        for pitch in bottom...top where NoteName.isBlack(pitch) { drawBlackKey(pitch, color: color(of: pitch, state), state: state) }
        for pitch in bottom...top where pitch % 12 == 0 { drawName(of: pitch, isLit: color(of: pitch, state) != nil, state: state) }
    }

    private var keyWidth: CGFloat { bounds.width - 2 }
    private var blackKeyWidth: CGFloat { (keyWidth * 0.6).rounded() }

    /// A key the person holds shows the accent color; one the song plays shows its track's color.
    private func color(of pitch: Int, _ state: RollState) -> NSColor? {
        state.heldPitches.contains(pitch) ? .controlAccentColor : playing[pitch]
    }

    /// A white key reaches to the middle of the black keys beside it.
    private func whiteKeyRect(_ pitch: Int, _ state: RollState) -> NSRect {
        let y = RollMetrics.y(pitch, state) - offsetY, half = state.rowHeight / 2
        let top = pitch < 127 && NoteName.isBlack(pitch + 1) ? y - half : y
        let bottom = y + state.rowHeight + (pitch > 0 && NoteName.isBlack(pitch - 1) ? half : 0)
        return NSRect(x: 0, y: top, width: keyWidth, height: bottom - top)
    }

    private func drawWhiteKey(_ pitch: Int, color: NSColor?, state: RollState) {
        let rect = whiteKeyRect(pitch, state)
        (color ?? Palette.pianoWhite).setFill()
        NSBezierPath(roundedRect: NSRect(x: -4, y: rect.minY, width: rect.width + 4, height: rect.height - 1), xRadius: 2, yRadius: 2).fill()
    }

    /// Drawn after all keys: at low zoom it's taller than its key.
    private func drawName(of pitch: Int, isLit: Bool, state: RollState) {
        let label = NSAttributedString(string: NoteName.name(for: pitch), attributes: [
            .font: NSFont.systemFont(ofSize: 9, weight: .bold), .foregroundColor: isLit ? Palette.noteLabel : Palette.pianoWhiteLabel])
        let size = label.size()
        let y = RollMetrics.y(pitch, state) - offsetY
        label.draw(at: NSPoint(x: keyWidth - size.width - 4, y: y + (state.rowHeight - size.height) / 2))
    }

    private func drawBlackKey(_ pitch: Int, color: NSColor?, state: RollState) {
        let y = RollMetrics.y(pitch, state) - offsetY
        let key = NSRect(x: -4, y: y + 0.5, width: blackKeyWidth + 4, height: state.rowHeight - 1)
        Palette.pianoBlackEdge.setFill()
        NSBezierPath(roundedRect: key, xRadius: 2, yRadius: 2).fill()
        // The top of the key, set back from its front.
        (color ?? Palette.pianoBlack).setFill()
        NSBezierPath(roundedRect: NSRect(x: key.minX, y: key.minY + 1, width: key.width - (color == nil ? 4 : 1), height: key.height - 2),
                     xRadius: 1.5, yRadius: 1.5).fill()
    }

    /// The key at a point, as drawn: right of the black keys there are only white ones.
    func pitch(at point: NSPoint) -> Int? {
        guard let state else { return nil }
        let y = point.y + offsetY
        let pitch = RollMetrics.pitch(y, state)
        guard NoteName.isBlack(pitch), point.x > blackKeyWidth else { return pitch }
        return y < RollMetrics.y(pitch, state) + state.rowHeight / 2 ? pitch + 1 : pitch - 1
    }

    override func mouseDown(with event: NSEvent) { press(event) }
    override func mouseDragged(with event: NSEvent) { press(event) }

    override func mouseUp(with event: NSEvent) {
        pressed = nil
        model?.noteOff(source: .screenPiano)
    }

    private func press(_ event: NSEvent) {
        guard let pitch = pitch(at: convert(event.locationInWindow, from: nil)), pitch != pressed else { return }
        pressed = pitch
        model?.noteOn([pitch], source: .screenPiano)
    }
}

// MARK: - Velocity lane

final class VelocityLaneView: NSView, RollPart {
    weak var model: AppModel?
    var state: RollState?
    var offsetX: CGFloat = 0 { didSet { if offsetX != oldValue { needsDisplay = true } } }
    private var editing: (ids: Set<Note.ID>, velocity: Int)?
    private var finder = NoteFinder()

    override var isFlipped: Bool { true }
    private let inset: CGFloat = 8

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Velocity. Drag a bar up or down to change how hard the note is played.")
    }

    required init?(coder: NSCoder) { fatalError() }

    private func height(for velocity: Int) -> CGFloat { (bounds.height - inset * 2) * CGFloat(velocity) / 127 }

    override func draw(_ dirtyRect: NSRect) {
        Palette.lane.setFill()
        bounds.fill()
        Palette.edge.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
        guard let state, let index = state.selectedTrackIndex else { return }
        let color = Palette.color(of: state.song.tracks[index], at: index)
        // Guide lines at 25%, 50%, 75%.
        Palette.gridBeat.setFill()
        for f in [0.25, 0.5, 0.75] {
            NSRect(x: 0, y: bounds.height - inset - (bounds.height - inset * 2) * f, width: bounds.width, height: 1).fill()
        }
        let track = state.song.tracks[index]
        let first = RollMetrics.tick(offsetX - 6, state), last = RollMetrics.tick(offsetX + bounds.width + 6, state)
        for note in track.notes[finder.positions(in: first...max(first, last), of: track, revision: state.revision)] {
            let x = RollMetrics.x(note.start, state) - offsetX
            guard x > -4, x < bounds.width + 4 else { continue }
            let velocity = editing.flatMap { $0.ids.contains(note.id) ? $0.velocity : nil } ?? note.velocity
            let selected = state.selectedNotes.contains(note.id)
            let h = height(for: velocity)
            let base = note.color.map(Palette.color) ?? color
            let bar = NSRect(x: x, y: bounds.height - inset - h, width: 4, height: h)
            (selected ? Palette.light(base) : base).setFill()
            bar.fill()
            // The cap you drag.
            let cap = NSRect(x: x - 2, y: bar.minY - 2.5, width: 8, height: 5)
            Palette.edge.setFill()
            NSBezierPath(roundedRect: cap.insetBy(dx: -1, dy: -1), xRadius: 2.5, yRadius: 2.5).fill()
            (selected ? NSColor.white : Palette.light(base)).setFill()
            NSBezierPath(roundedRect: cap, xRadius: 1.5, yRadius: 1.5).fill()
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard let state, let track = state.selectedTrack else { return }
        let point = convert(event.locationInWindow, from: nil)
        let candidates = track.notes.filter { abs(RollMetrics.x($0.start, state) - offsetX + 2 - point.x) <= 6 }
        guard let hit = candidates.first(where: { state.selectedNotes.contains($0.id) }) ?? candidates.last else { return }
        let ids = state.selectedNotes.contains(hit.id) ? state.selectedNotes : [hit.id]
        if !state.selectedNotes.contains(hit.id) { model?.selectedNotes = [hit.id] }
        editing = (ids, velocity(at: point))
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard editing != nil else { return }
        editing?.velocity = velocity(at: convert(event.locationInWindow, from: nil))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let editing else { return }
        self.editing = nil
        model?.setVelocity(editing.velocity, for: editing.ids)
        needsDisplay = true
    }

    private func velocity(at point: NSPoint) -> Int {
        let value = (bounds.height - inset - point.y) / (bounds.height - inset * 2) * 127
        return Int(value.rounded()).clamped(to: 1...127)
    }
}

extension NSRect {
    init(from a: NSPoint, to b: NSPoint) {
        self.init(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }
}
