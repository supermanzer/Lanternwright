import Foundation

/// F11 B5 (P03 rule 2: never offer what cannot happen; #127, #134, #136, #138): a thing is offered (the crosshair finds it, shows its words and clicks it) only while acting on it does something that can be seen or
/// heard. Its words then name only what the player holds or can see, and the other sibling's machines carry none at all. One rule, read by the crosshair, the arrow keys and the bot that plays by sight.
extension Game {
    func offers(_ id: String) -> Bool {
        if TonePlates.names.contains(id) { return !platesSealed }
        if id.hasPrefix("gw_mirror_") || id.hasPrefix("gw_pane_") { return !state.has("gw_mirrors") }
        switch id {
        case "lens": return state.has("causewayUp")
        case "lens_ring": return !lensPortal.isOpen && !portalSealed
        case Game.portalStepName: return lensPortal.isOpen && (chosenPath == nil ? gate.ready : chosenPath == .oren && tideArchive != nil)
        case Game.lampLensName:
            guard let route = chosenPath else { return gate.ready || gate.cue != nil }
            return route == .ilse && tideArchive != nil
        case QuayMarker.interactableName, QuayMarker.postInteractableName: return !puzzle.isSolved && !state.has(Game.quaySeenFlag)          // F12.7: once the stones are awake the lamps have nothing more to do
        default: break
        }
        if id == Game.newLensName { return newLensLit && interiorApplied }
        if let l = lamps, l.handles(id) || id == "page_19" { return l.offers(id) }
        if let s = shelves, s.handles(id) { return s.offers(id) }
        guard let t = tideArchive else { return true }
        if TideArchivePuzzle.sluiceNames.contains(id) { return !(t.hasFork && !t.touchHolds()) }          // with the fork on Ilse's route the wheel is not her way (the pipes are)
        if id == TideArchivePuzzle.ringName { return t.hasLens && t.ringWorks() && !t.isSolved && (0..<3).contains { t.componentLit($0) } }
        if id == TideArchivePuzzle.findForkName { return !t.hasFork }
        if id == TideArchivePuzzle.findLensName { return !t.hasLens }
        if IlseRoute.bayNames.contains(id) { return ilseRoute?.isActive == true && t.hasFork }
        if IlseRoute.pipeNames.contains(id) { return ilseRoute.map { $0.isActive && $0.hasRod } == true && t.hasFork && !t.isSolved }
        if id == IlseRoute.keyName { return ilseRoute.map { $0.isActive && $0.catalogueDone && !$0.hasRod } == true }
        if id == OrenRoute.collarName { return orenRoute?.isActive == true }
        return true
    }
}
