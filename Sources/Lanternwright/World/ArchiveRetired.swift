/// P03 section 3, "retired from the path" (A1): the old Archive's devices are not drawn and block nothing once `live` is on. Their code and item names stay until the user has played the water columns.
///
/// `live` is OFF until builder B's column puzzle (B6) replaces the old one: the old rules, interaction boxes and bots still work the old devices, so hiding them sooner would leave a world that cannot be played.
/// B6 turns it on (this one line). Frames and tests of the new Archive call `applyRetirement()` themselves.
enum ArchiveRetired {
    static let live = false
}

extension Scene {
    /// Run `add` and record what it made (every item and collider) as retired.
    func retired(_ add: () -> Void) {
        let items = self.items.count, colliders = self.colliders.cylinders.count
        add()
        archive.retiredNames += self.items[items...].map(\.name)
        archive.retiredColliders += self.colliders.cylinders[colliders...]
    }
    /// Hide everything recorded as retired and take its colliders out.
    func applyRetirement() {
        for name in archive.retiredNames { update(name) { $0.hidden = true } }
        for c in archive.retiredColliders { colliders.cylinders.removeAll { $0.center == c.center && $0.radius == c.radius } }
    }
}
