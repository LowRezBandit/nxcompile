import SwiftUI

struct GameContextMenu: View {
    let game: GameEntry
    let manager: BuildManager

    var body: some View {
        let highlighted = manager.highlightedGameIDs
        if highlighted.count > 1, highlighted.contains(game.id) {
            Button("Add Selected to Queue (\(highlighted.count))") {
                _ = manager.enqueueHighlighted(highlighted)
            }

            if !manager.isBuilding {
                Button("Stage Selected in Queue (\(highlighted.count))") {
                    _ = manager.enqueueHighlighted(highlighted, startIfIdle: false)
                }
            }

            Button("Check Selected (\(highlighted.count))") {
                manager.setChecked(true, for: highlighted)
            }

            Button("Uncheck Selected (\(highlighted.count))") {
                manager.setChecked(false, for: highlighted)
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
