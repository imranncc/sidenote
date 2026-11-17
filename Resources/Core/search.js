// The app passes data as values to JavaScriptCore. No page content is evaluated.
window.courseSearch = function (query, limit) {
    const words = s => s.normalize("NFKC").toLowerCase().match(/[\\p{L}\\p{N}]+/gu) || []
    const terms = [...new Set(words(query).slice(0, 12))]
    const hits = []
    for (const [kind, title, url, sections] of window.courseDocs) {
        for (const [location, body] of sections) {
            const tokens = new Set(words(title + " " + body))
            const score = terms.filter(t => tokens.has(t)).length
            if (!score) continue
            const numbered = typeof location === "number"
            const href = url + (numbered ? "#page=" + location : "")
            const section = numbered ? (kind === "Lecture" ? "Slide " : "Page ") + location : location
            hits.push({href, section, excerpt: body.slice(0, 285), score})
        }
    }
    return hits.sort((a, b) => b.score - a.score).slice(0, Math.max(0, limit))
        .map(({href, section, excerpt}) => ({href, section, excerpt}))
}
