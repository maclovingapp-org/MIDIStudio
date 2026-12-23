import AppKit
@testable import MIDI_Studio
import MIDIStudioCore
import Testing

/// Colors, comments, R and the zoom sliders. Mouse events go straight to the views; nothing is shown on screen.
@MainActor
struct AnnotationTests {
    private func roll(_ model: AppModel) throws -> PianoRollView {
        let roll = PianoRollView(frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        roll.model = model
        roll.layoutSubtreeIfNeeded()
        roll.apply(try #require(PianoRollHost.state(of: model)))
        return roll
    }

    private func event(_ type: NSEvent.EventType, _ point: NSPoint, in view: NSView, clicks: Int = 1) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                           eventNumber: 0, clickCount: clicks, pressure: 1)!
    }

    private func drag(_ view: NSView, from a: NSPoint, to b: NSPoint, model: AppModel, roll: PianoRollView) throws {
        view.mouseDown(with: event(.leftMouseDown, a, in: view))
        for point in [NSPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), b] where a != b {
            view.mouseDragged(with: event(.leftMouseDragged, point, in: view))
            roll.apply(try #require(PianoRollHost.state(of: model)))
        }
        view.mouseUp(with: event(.leftMouseUp, b, in: view))
        roll.apply(try #require(PianoRollHost.state(of: model)))
    }

    @Test func draggingTheRulerColorsTime() throws {
        let model = makeModel(demoSong())
        let roll = try roll(model)
        let bar = 1920, width = RollMetrics.x(bar, roll.state!)

        // A click still moves the playhead, and so does dragging the playhead.
        try drag(roll.ruler, from: NSPoint(x: 200, y: 10), to: NSPoint(x: 200, y: 10), model: model, roll: roll)
        #expect(model.playhead == 960 && model.editingRange == nil)
        try drag(roll.ruler, from: NSPoint(x: 194, y: 10), to: NSPoint(x: 96, y: 10), model: model, roll: roll)
        #expect(model.playhead == 480 && model.editingRange == nil)

        try drag(roll.ruler, from: NSPoint(x: width + 2, y: 10), to: NSPoint(x: width * 2 - 2, y: 10), model: model, roll: roll)
        #expect(model.playhead == 480)
        #expect(model.editingRange?.range == bar..<(bar * 2))
        #expect(model.song?.coloredRanges.isEmpty == true)      // nothing until a color is chosen
        model.setRangeColor(.teal)
        model.setRangeIsForTrack(true)
        model.finishColoring()
        let range = try #require(model.song?.coloredRanges.first)
        #expect(model.song?.coloredRanges.count == 1 && range.color == .teal && range.trackID == model.selectedTrackID)
        model.removeRange(range.id)
        #expect(model.song?.coloredRanges.isEmpty == true)
        model.undo()
        #expect(model.song?.coloredRanges == [range])
    }

    @Test func commentToolInThePianoRoll() throws {
        let model = makeModel(demoSong())
        let roll = try roll(model)
        let state = try #require(roll.state), note = model.selectedTrack!.notes[0]
        let rect = RollMetrics.rect(note, state), middle = NSPoint(x: rect.midX, y: rect.midY)

        // On a note.
        model.isPlacingComment = true
        roll.apply(PianoRollHost.state(of: model)!)
        try drag(roll.grid, from: middle, to: middle, model: model, roll: roll)
        #expect(!model.isPlacingComment && model.editingComment?.comment.noteIDs == [note.id])
        model.editingComment?.comment.text = "  Softer  "
        model.finishComment(saving: true)
        #expect(model.song?.comments.map(\.text) == ["Softer"])

        // On a box.
        model.isPlacingComment = true
        roll.apply(PianoRollHost.state(of: model)!)
        try drag(roll.grid, from: NSPoint(x: 400, y: RollMetrics.y(80, state) + 2), to: NSPoint(x: 500, y: RollMetrics.y(77, state) + 2), model: model, roll: roll)
        #expect(model.editingComment?.comment.area == NoteArea(start: 2000, end: 2500, low: 77, high: 80))
        model.finishComment(saving: true)       // no text, no comment
        #expect(model.song?.comments.count == 1)

        // Clicking the pin opens the comment and selects nothing else.
        roll.apply(PianoRollHost.state(of: model)!)
        let pin = try #require(NoteGridView.pins(roll.state!).first).rect
        roll.grid.mouseDown(with: event(.leftMouseDown, NSPoint(x: pin.midX, y: pin.midY), in: roll.grid))
        #expect(model.editingComment?.isNew == false && model.editingComment?.comment.text == "Softer")
        model.finishComment(saving: false)

        // The pin follows its note; a done comment has none.
        model.moveNotes([note.id], byTicks: 480, semitones: -2)
        #expect(NoteGridView.pins(PianoRollHost.state(of: model)!)[0].rect.minX == pin.minX + 96)
        model.deselectAll()
        model.setDone(true, for: model.song!.comments[0].id)
        #expect(NoteGridView.pins(PianoRollHost.state(of: model)!).isEmpty)
    }

    @Test func remindersAreNotMusic() throws {
        let model = makeModel(demoSong())
        model.selectedNotes = [model.selectedTrack!.notes[0].id]
        model.setNoteColor(.pink)
        #expect(model.selectedNoteColor == .pink && model.history.isEmpty)
        model.beginComment(onTrack: nil)
        model.editingComment?.comment.text = "Song"
        model.beginComment(onTrack: model.selectedTrackID)      // starting another one keeps the first
        #expect(model.song?.comments.count == 1 && model.history.isEmpty && model.isDirty)
        model.finishComment(saving: false)
        model.setNoteColor(nil)
        #expect(model.selectedNoteColor == nil)
    }

    @Test func jumpingToAComment() throws {
        let model = makeModel(demoSong())
        let roll = try roll(model)
        let other = model.song!.tracks[2]
        model.selectTrack(other.id)
        let last = other.notes.last!
        model.beginComment(onNotes: [last.id])
        model.editingComment?.comment.text = "Here"
        model.finishComment(saving: true)
        model.selectTrack(model.song!.tracks[0].id)
        roll.apply(PianoRollHost.state(of: model)!)
        model.show(model.song!.comments[0])
        roll.apply(PianoRollHost.state(of: model)!)
        #expect(model.selectedTrackID == other.id && model.selectedNotes == [last.id])
        #expect(roll.scrollView.contentView.bounds.contains(RollMetrics.rect(last, roll.state!)))
    }

    @Test func searchAndFilter() {
        var song = demoSong()
        let track = song.tracks[1].id
        song.comments = [SongComment(text: "Louder", trackID: track), SongComment(text: "Whole"), SongComment(text: "Louder too", isDone: true)]
        func found(_ filter: CommentsInspector.Filter = .all, _ search: String = "", done: Bool = false) -> [[String]] {
            CommentsInspector.groups(song, filter: filter, search: search, track: track, showsDone: done).map { $0.comments.map(\.text) }
        }
        #expect(found() == [["Whole"], ["Louder"]])
        #expect(found(.track) == [["Louder"]] && found(.song) == [["Whole"]])
        #expect(found(.all, "LOUD", done: true) == [["Louder too"], ["Louder"]])
    }

    @Test func rRecords() {
        let model = makeModel(demoSong())
        let keys = KeyboardInput(model: model)
        #expect(KeyboardLayout.action(forKeyCode: 15) == nil)       // R plays nothing
        #expect(!keys.handleKeyDown(15, isRepeat: false, modifiers: .command))      // ⌘R belongs to the menu
        for mode in [InputMode.regular, .computerKeyboard] {
            model.preferences.inputMode = mode
            #expect(keys.handleKeyDown(15, isRepeat: false, modifiers: []) && model.isRecording)
            #expect(keys.handleKeyDown(15, isRepeat: true, modifiers: []) && model.isRecording)
            #expect(keys.handleKeyDown(15, isRepeat: false, modifiers: []) && !model.isRecording)
        }
    }

    @Test func verticalZoomKeepsTheMiddle() throws {
        let model = makeModel(demoSong())
        let roll = try roll(model)
        let view = roll.scrollView.contentView
        let before = RollMetrics.pitch(view.bounds.midY, roll.state!)
        model.verticalZoom = 2
        roll.apply(PianoRollHost.state(of: model)!)
        #expect(roll.grid.frame.height == CGFloat(3584))
        #expect(abs(RollMetrics.pitch(view.bounds.midY, roll.state!) - before) <= 1)
        #expect(roll.keys.offsetY == view.bounds.minY)
        model.resetZoom()
        #expect(model.verticalZoom == 1 && model.zoom == 1)
    }

    @Test func rulerDragScrollsAtTheEdge() throws {
        let roll = try roll(makeModel(demoSong()))
        let clip = roll.scrollView.contentView
        roll.scrollToContent()
        roll.autoscrollHorizontally(by: -10)
        #expect(clip.bounds.minX == 0)          // Nothing before the start
        roll.autoscrollHorizontally(by: 100)
        #expect(clip.bounds.minX == 24 && roll.ruler.offsetX == 24)
        roll.autoscrollHorizontally(by: 0)
        #expect(clip.bounds.minX == 24)
    }

    @Test func rulerReadsItsColors() throws {
        let model = makeModel(demoSong())
        let roll = try roll(model)
        model.beginColoring(0..<(8 * 480))
        model.setRangeColor(.green)
        roll.apply(PianoRollHost.state(of: model)!)
        #expect(roll.ruler.accessibilityValue() as? String == "Bars 1–2 \(TrackColor.green.name)")
    }

    @Test func deletingACommentDeselectsIt() {
        let model = makeModel(demoSong())
        model.beginComment(onTrack: nil)
        model.editedCommentText = "Slower"
        model.finishComment(saving: true)
        #expect(model.song!.comments.map(\.text) == ["Slower"] && model.selectedCommentID != nil)
        model.deleteComment(model.selectedCommentID!)
        #expect(model.song!.comments.isEmpty && model.selectedCommentID == nil)
    }

    @Test func speedFromTheContextMenu() throws {
        let model = makeModel(demoSong())
        let roll = try roll(model)
        func menu(_ title: String) throws -> NSMenu {
            let menu = try #require(roll.grid.menu(for: event(.rightMouseDown, NSPoint(x: 5, y: 5), in: roll.grid)))
            return try #require(menu.item(withTitle: title)?.submenu)
        }
        func choose(_ title: String, in menu: NSMenu) throws {
            let item = try #require(menu.item(withTitle: title))
            _ = (item.target as? NSObject)?.perform(item.action, with: item)
        }
        let before = model.song!.tracks[0].notes
        let ids = Set(before[0...2].map(\.id)), end = model.song!.span(of: ids, in: model.song!.tracks[0].id)!.upperBound
        model.selectedNotes = ids
        roll.apply(PianoRollHost.state(of: model)!)
        #expect(try menu("Make Slower").items.map(\.title) == ["10%", "25%", "50%", "", "Custom…"])

        try choose("50%", in: menu("Make Slower"))
        let after = model.song!.tracks[0].notes
        #expect(model.selectedNotes == ids && model.undoName == "Make Slower")
        #expect(after[0].start == before[0].start && after[0].duration == before[0].duration * 3 / 2)
        #expect(after.last!.start == before.last!.start + (end - before[0].start) / 2)
        model.undo()
        #expect(model.song!.tracks[0].notes == before)

        try choose("Custom…", in: menu("Make Faster"))
        #expect(model.speedPrompt?.direction == .faster)
        #expect(try menu("Color").items.filter { $0.image != nil }.count == TrackColor.allCases.count)
    }

    @Test func customPercent() {
        #expect(SpeedSheet.change(.slower, from: " 15% ")?.percent == 15)
        for text in ["", "abc", "0", "-5", "401"] { #expect(SpeedSheet.change(.slower, from: text) == nil) }
        #expect(SpeedSheet.change(.faster, from: "90") != nil && SpeedSheet.change(.faster, from: "91") == nil)
    }

    @Test func penDrawsNotesAndChords() throws {
        let model = makeModel(Song(tracks: [Track(name: "Piano")]))
        model.togglePen()
        model.preferences.penShape = .chord
        model.preferences.grid = .quarter
        let roll = try roll(model)
        let state = try #require(roll.state)
        func point(_ pitch: Int, _ tick: Int) -> NSPoint {
            NSPoint(x: RollMetrics.x(tick, state) + 2, y: RollMetrics.y(pitch, state) + state.rowHeight / 2)
        }
        var notes: [[Int]] { model.song!.tracks[0].notes.map { [$0.pitch, $0.start, $0.end] } }

        try drag(roll.grid, from: point(60, 480), to: point(60, 480), model: model, roll: roll)
        #expect(notes == [[60, 480, 960], [64, 480, 960], [67, 480, 960]])
        #expect(model.selectedNotes.count == 3 && model.undoName == "Add Chord")

        // A quick second click on a new note doesn't delete it; a later double-click does.
        roll.grid.mouseDown(with: event(.leftMouseDown, point(60, 480), in: roll.grid, clicks: 2))
        roll.grid.mouseUp(with: event(.leftMouseUp, point(60, 480), in: roll.grid, clicks: 2))
        #expect(notes.count == 3)
        try drag(roll.grid, from: point(60, 480), to: point(60, 480), model: model, roll: roll)
        roll.grid.mouseDown(with: event(.leftMouseDown, point(60, 480), in: roll.grid, clicks: 2))
        roll.grid.mouseUp(with: event(.leftMouseUp, point(60, 480), in: roll.grid, clicks: 2))
        #expect(notes.count == 2)

        // Dragging sets the length, in one undo step.
        model.preferences.penShape = .note
        roll.apply(try #require(PianoRollHost.state(of: model)))
        try drag(roll.grid, from: point(72, 0), to: point(72, 1440), model: model, roll: roll)
        #expect(notes.first == [72, 0, 1920])
        model.undo()
        #expect(notes.count == 2)

        // Existing notes still move, and nothing is drawn once the pen is off.
        roll.apply(try #require(PianoRollHost.state(of: model)))
        try drag(roll.grid, from: point(64, 480), to: point(65, 960), model: model, roll: roll)
        #expect(notes.contains([65, 960, 1440]) && notes.count == 2)
        model.togglePen()
        roll.apply(try #require(PianoRollHost.state(of: model)))
        try drag(roll.grid, from: point(80, 0), to: point(80, 0), model: model, roll: roll)
        #expect(notes.count == 2)
    }

    @Test func penAndCommentToolTakeTurns() {
        let model = makeModel(demoSong())
        model.togglePen()
        model.isPlacingComment = true
        model.togglePen()
        #expect(model.isPenOn && !model.isPlacingComment)
        model.togglePen()
        #expect(!model.isPenOn)
    }

    @Test func addingTime() {
        let model = makeModel(demoSong())       // 100 BPM: 60 seconds are 25 bars
        let before = model.song!, bar = before.ticksPerBar
        model.addTime(seconds: 60, .before)
        #expect(model.song!.tracks[0].notes.map(\.start) == before.tracks[0].notes.map { $0.start + 25 * bar })
        #expect(model.song!.tracks[1] == before.tracks[1] && model.undoName == "Add Time Before")
        model.undo()
        #expect(model.song! == before)
        model.addTime(seconds: 120, .after)
        #expect(model.song!.end == before.end + 50 * bar && model.editorLength >= model.song!.end)
        for text in ["", "x", "0", "3601"] { #expect(TimeSheet.seconds(from: text) == nil) }
        #expect(TimeSheet.seconds(from: " 45 ") == 45)
    }

    @Test func deletingSelectedTime() throws {
        let model = makeModel(demoSong())
        let before = model.song!, bar = before.ticksPerBar
        let roll = try roll(model), state = try #require(roll.state)
        try drag(roll.ruler, from: NSPoint(x: RollMetrics.x(bar, state) + 1, y: 10), to: NSPoint(x: RollMetrics.x(2 * bar, state) - 1, y: 10),
                 model: model, roll: roll)
        #expect(model.editingRange?.range == bar..<(2 * bar))
        let key = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                                                characters: "\u{7F}", charactersIgnoringModifiers: "\u{7F}", isARepeat: false, keyCode: 51))
        roll.grid.keyDown(with: key)
        var expected = before
        expected.deleteTime(bar..<(2 * bar), in: before.tracks[0].id)
        #expect(model.song!.tracks[0].notes == expected.tracks[0].notes && model.song!.tracks[0].end == before.tracks[0].end - bar)
        #expect(model.song!.tracks[1] == before.tracks[1] && model.editingRange == nil && model.undoName == "Delete Time")
        #expect(!model.canDeleteTime((90 * bar)..<(91 * bar)))
    }
}
