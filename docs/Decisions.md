# Decisions

1. **Hash the PDF separately from the guide.** A filename conflates two editions. Hashing the whole package would strand work after a hint edit. Byte identity means even a harmless PDF metadata change creates a fresh edition.
2. **Keep a single live PencilKit surface.** A canvas per preview consumes memory and makes focus ownership ambiguous. Moving one editor requires precise coordinate and gesture checks. The grid runs on the Mac. Zoom, latency and handoff still need an iPad.
3. **Retain a last good index during failed reads.** Clearing on every scan would lose access during temporary eviction. Stale results carry a recovery cost. Explicit unlink removes the cached database and keeps the independent workbook.
4. **Replace I/O at the provider boundary.** Keeping the request envelope and response parser lets reviewers test context, cancellation and size limits without credentials. The simulation cannot validate host authentication, transport latency or provider quality.
5. **Separate conversation delivery from drawing.** Dropping all late replies during a page turn wastes useful feedback. Drawing them unconditionally risks putting a mark over new work. Keep the original destination and compare the live pen revision.
6. **Retain the small renderer as a separate companion.** Pixel comparisons give a stable regression signal. They cover that renderer only. Inspect an actual device export before claiming native visual equivalence.
