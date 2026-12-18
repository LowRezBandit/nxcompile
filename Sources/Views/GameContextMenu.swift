import SwiftUI

struct GameContextMenu: View {
    let game: GameEntry
    let manager: BuildManager

    var body: some View {
        let highlighted = manager.highlightedGameIDs
        if highlighted.count > 1, highlighted.contains(game.id) {
            if manager.isBuilding {
                Button {
                    _ = manager.enqueueHighlighted(highlighted)
                } label: {
                    Label("Add Selected to Queue (\(highlighted.count))", systemImage: "plus.circle")
                }
            } else {
                Button {
                    _ = manager.enqueueHighlighted(highlighted)
                } label: {
                    Label("Build Selected (\(highlighted.count))", systemImage: "hammer")
                }

                Button {
                    _ = manager.enqueueHighlighted(highlighted, startIfIdle: false)
                } label: {
                    Label("Add Selected to Queue (\(highlighted.count))", systemImage: "tray.and.arrow.down")
                }
            }

            let checkedCount = manager.games.count { highlighted.contains($0.id) && $0.isSelected }
            if checkedCount < highlighted.count || checkedCount > 0 {
                Divider()
            }

            if checkedCount < highlighted.count {
                Button {
                    manager.setChecked(true, for: highlighted)
                } label: {
                    Label("Check Selected (\(highlighted.count))", systemImage: "checkmark.square")
                }
            }

            if checkedCount > 0 {
                Button {
                    manager.setChecked(false, for: highlighted)
                } label: {
                    Label("Uncheck Selected (\(highlighted.count))", systemImage: "square")
                }
            }
        } else {
            GameMenuActions(
                game: game,
                manager: manager,
                includeBuildAction: true
            )
        }
    }
}
