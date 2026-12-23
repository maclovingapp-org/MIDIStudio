import AppKit
import MIDIStudioCore
import SwiftUI

/// Shows the comment or color popover at its place in the piano roll. Clicking elsewhere closes it and keeps what was typed.
@MainActor
final class RollPopover: NSObject, NSPopoverDelegate {
    weak var model: AppModel?
    private var popover: NSPopover?
    private var shownID: UUID?

    func update(_ state: RollState, in roll: PianoRollView) {
        let id = state.draft?.id ?? state.editingRange?.id
        guard id != shownID else { return }
        // This runs during a SwiftUI update, so the popover follows right after it.
        shownID = id
        let old = popover
        popover = nil
        Task { @MainActor [weak self, weak roll] in
            old?.delegate = nil
            old?.close()
            guard let self, let roll, let id, shownID == id else { return }
            show(id, in: roll)
        }
    }

    private func show(_ id: UUID, in roll: PianoRollView) {
        guard let model, let state = roll.state, roll.window?.isVisible == true else { return }
        let popover = NSPopover()
        popover.behavior = .transient
        popover.delegate = self
        if let draft = state.draft {
            popover.contentViewController = NSHostingController(rootView: CommentEditor().padding(12).frame(width: 280).environment(model))
            self.popover = popover
            let pin = NoteGridView.pins(state).first { $0.comment.id == draft.id }?.rect
            let area = draft.comment.area.map { RollMetrics.rect($0, state) }
            guard let rect = pin ?? area else { return }
            let visible = roll.grid.visibleRect
            let shown = rect.intersection(visible)
            popover.show(relativeTo: shown.isEmpty ? NSRect(x: visible.midX, y: visible.midY, width: 1, height: 1) : shown, of: roll.grid, preferredEdge: .minY)
        } else if let draft = state.editingRange {
            popover.contentViewController = NSHostingController(rootView: RangeColorEditor().padding(12).frame(width: 290).environment(model))
            self.popover = popover
            let x = RollMetrics.x(draft.range.lowerBound, state) - roll.ruler.offsetX
            let width = RollMetrics.x(draft.range.upperBound, state) - roll.ruler.offsetX - x
            let shown = NSRect(x: x, y: 0, width: width, height: roll.ruler.bounds.height).intersection(roll.ruler.bounds)
            popover.show(relativeTo: shown.isEmpty ? NSRect(x: roll.ruler.bounds.midX, y: 0, width: 1, height: roll.ruler.bounds.height) : shown,
                         of: roll.ruler, preferredEdge: .maxY)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        guard let closed = notification.object as? NSPopover, closed === popover else { return }
        popover = nil
        let id = shownID
        shownID = nil
        guard let model else { return }
        if model.editingComment?.id == id { model.finishComment(saving: true) }
        if model.editingRange?.id == id { model.finishColoring() }
    }
}
